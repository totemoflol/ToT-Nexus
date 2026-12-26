--[[
    Game/NavGrid.lua
    Plans walks over the map's real collision geometry. PathfindingService cannot be taught this game on the client:
    links and modifiers made by a client are ignored by its paths there (measured: a path across a window with a
    client link went 283 studs around instead of 14 through).

    A* over a grid of CELL studs, built while it searches. A node is a cell and a floor height. A cell can be stood
    in when a body-sized box above its floor touches nothing a player collides with (overlap with the collision
    group PLAYERS_BODIES, so VENT parts do not count). Neighbours: a rise up to STEP_UP is walked, up to JUMP_UP is
    jumped, a drop up to DROP_MAX is stepped off; diagonals need both sides free.
    Windows, vents and doors are edges of their own between the floor on either side (Game/NavLinks): Window =
    double jump through, Vent = crawl, Door = open with E if closed. The beast makes cells near it expensive and
    the ones right by it closed.

        NavGrid.plan(from, to, options) -> { { position, kind } ... }, nodes, cost or nil, why
            cost: the route in studs of walking, crossings counted as the time they take
            kind: nil (walk), "jump", "climb" (double jump), "Window", "Vent", "Door"
            options.beast   Vector3 or nil
            options.noVents true: no Vent links (the beast cannot crawl)
            options.group   collision group of the body ("PLAYERS_BODIES", or "BEAST_BODY": the beast's, which the
                            VENT blocks stop too; read live 2026-12-25)
            options.yield   function, called now and then (the work is spread over frames)
            options.maxNodes cells searched before "too far to plan" (default MAX_NODES)

    Measured 2026-12-24 ("Abandoned Facility Optimus", R6): gravity 196.2, JumpPower 36 -> 3.3 studs a jump;
    window sills 4 studs above the floor (the double jump is needed); vent openings about 3 studs high.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local NavLinks = require("Game/NavLinks")

local Players = game:GetService("Players")

local NavGrid = {}

local CELL = 2
local STEP_UP = 1.2
local JUMP_UP = 3.0 -- a single jump lifts the feet 3.3 studs
local CLIMB_UP = 6.2 -- the double jump (a second Space in the air) reaches about twice that
local DROP_MAX = 12
local BODY = Vector3.new(1.6, 3.9, 1.6) -- from 1 stud above the floor to 4.9 (R6 is 5 tall)
local BODY_LIFT = 1 + BODY.Y / 2
local MAX_NODES = 30000
local WEIGHT = 1.1 -- a little greedy: fast, routes close to the shortest
local LOOKAHEAD = 14 -- points a straight leg may skip at once
local BEAST_CLOSED = 10 -- studs
local BEAST_COST = 35 -- studs within which cells cost more
-- costs in cells (one cell = 2 studs, about 0.125 s of walking): what crossing takes in time
local LINK_COST = { Window = 8, Vent = 12, OpenDoor = 2, ClosedDoor = 12 }
local JUMP_COST, CLIMB_COST = 1.5, 6
local MEMO_SECONDS = 15 -- doors open and close
local SLICE = 0.004 -- s of work between yields
local GOAL_REACH = 2.9 -- studs from the goal a cell may be

local DIRECTIONS = {
    { 1, 0, 1 }, { -1, 0, 1 }, { 0, 1, 1 }, { 0, -1, 1 },
    { 1, 1, 1.4142 }, { 1, -1, 1.4142 }, { -1, 1, 1.4142 }, { -1, -1, 1.4142 },
}

local memos, memoAt = {}, 0

local function params(group)
    local skip = { workspace:FindFirstChild("ToTFleeNav") }
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(skip, player.Character)
        end
    end
    local ray = RaycastParams.new()
    ray.FilterType = Enum.RaycastFilterType.Exclude
    ray.FilterDescendantsInstances = skip
    ray.RespectCanCollide = true
    ray.CollisionGroup = group
    local overlap = OverlapParams.new()
    overlap.FilterType = Enum.RaycastFilterType.Exclude
    overlap.FilterDescendantsInstances = skip
    overlap.RespectCanCollide = true
    overlap.CollisionGroup = group
    return ray, overlap
end

local function key(ix, iz, floor)
    return ix .. "," .. iz .. "," .. math.floor(floor * 2 + 0.5)
end

-- The floor of a cell, looked for from just above `near` (so a floor under a bridge is not taken), or nil.
local function floorOf(ix, iz, near, ray)
    local hit = workspace:Raycast(Vector3.new(ix * CELL, near + CLIMB_UP + 1, iz * CELL), Vector3.new(0, -(CLIMB_UP + 1 + DROP_MAX), 0), ray)
    if hit and hit.Normal.Y > 0.6 then
        return hit.Position.Y
    end
    return nil
end

local function standable(memo, ix, iz, floor, overlap)
    local id = key(ix, iz, floor)
    local known = memo[id]
    if known ~= nil then
        return known
    end
    local parts = workspace:GetPartBoundsInBox(CFrame.new(ix * CELL, floor + BODY_LIFT, iz * CELL), BODY, overlap)
    local free = #parts == 0
    memo[id] = free
    return free
end

local function cellOf(position)
    return math.floor(position.X / CELL + 0.5), math.floor(position.Z / CELL + 0.5)
end

-- A small binary heap of { f, node }.
local function push(heap, f, node)
    table.insert(heap, { f, node })
    local index = #heap
    while index > 1 do
        local parent = index // 2
        if heap[parent][1] <= heap[index][1] then
            break
        end
        heap[parent], heap[index] = heap[index], heap[parent]
        index = parent
    end
end
local function pop(heap)
    local top = heap[1]
    local last = table.remove(heap)
    if #heap > 0 then
        heap[1] = last
        local index = 1
        while true do
            local left, right, small = index * 2, index * 2 + 1, index
            if heap[left] and heap[left][1] < heap[small][1] then
                small = left
            end
            if heap[right] and heap[right][1] < heap[small][1] then
                small = right
            end
            if small == index then
                break
            end
            heap[small], heap[index] = heap[index], heap[small]
            index = small
        end
    end
    return top and top[2]
end

-- Link edges that start in this cell: { ix, iz, floor, kind }.
local function linksByCell()
    local map = {}
    for _, item in ipairs(NavLinks.pairs()) do
        for side = 1, 2 do
            local from, to = item.ends[side], item.ends[3 - side]
            local ax, az = cellOf(from)
            local bx, bz = cellOf(to)
            local id = ax .. "," .. az
            map[id] = map[id] or {}
            local cost = LINK_COST[item.kind] or 6
            if item.kind == "Door" then
                local trigger = item.model:FindFirstChild("DoorTrigger", true)
                local sign = trigger and trigger:FindFirstChild("ActionSign")
                cost = (sign and sign.Value == 10) and LINK_COST.ClosedDoor or LINK_COST.OpenDoor
            end
            table.insert(map[id], { bx, bz, to.Y, item.kind, from, cost })
        end
    end
    return map
end

function NavGrid.plan(from, to, options)
    options = options or {}
    if os.clock() - memoAt > MEMO_SECONDS then
        table.clear(memos)
        memoAt = os.clock()
    end
    local group = options.group or "PLAYERS_BODIES"
    memos[group] = memos[group] or {}
    local memo = memos[group]
    local ray, overlap = params(group)
    local links = linksByCell()
    local sx, sz = cellOf(from)
    local gx, gz = cellOf(to)
    local startFloor = floorOf(sx, sz, from.Y - 3, ray) or from.Y - 3
    local goalY = to.Y
    local beast = options.beast
    local yield = options.yield or task.wait

    local function heuristic(ix, iz)
        local dx, dz = math.abs(ix - gx), math.abs(iz - gz)
        return (math.max(dx, dz) + 0.4142 * math.min(dx, dz)) * WEIGHT
    end
    local function beastCost(ix, iz, floor)
        if not beast then
            return 0
        end
        local distance = (Vector3.new(ix * CELL, floor + 3, iz * CELL) - beast).Magnitude
        if distance < BEAST_CLOSED then
            return math.huge
        end
        return distance < BEAST_COST and (BEAST_COST - distance) * 0.5 or 0
    end

    local startKey = key(sx, sz, startFloor)
    local nodes = { [startKey] = { ix = sx, iz = sz, floor = startFloor, g = 0 } }
    local closed = {}
    local heap = {}
    push(heap, heuristic(sx, sz), startKey)
    local count, sliceAt = 0, os.clock()
    local found

    while #heap > 0 do
        local id = pop(heap)
        if not closed[id] then
            closed[id] = true
            local node = nodes[id]
            -- any free cell by the goal: the goal's own cell can be blocked (a computer's PCBarrier, seen on "School")
            local gap = Vector3.new(node.ix * CELL - to.X, 0, node.iz * CELL - to.Z).Magnitude
            if gap <= GOAL_REACH and math.abs(node.floor + 3 - goalY) < 8 then
                found = node
                break
            end
            count += 1
            if count > (options.maxNodes or MAX_NODES) then
                return nil, "too far to plan"
            end
            if os.clock() - sliceAt > SLICE then
                yield()
                sliceAt = os.clock()
            end
            local function offer(ix, iz, floor, cost, kind, through)
                local extra = beastCost(ix, iz, floor)
                if extra == math.huge then
                    return
                end
                local nextKey = key(ix, iz, floor)
                if closed[nextKey] then
                    return
                end
                local g = node.g + cost + extra
                local known = nodes[nextKey]
                if not known or g < known.g then
                    nodes[nextKey] = { ix = ix, iz = iz, floor = floor, g = g, parent = id, kind = kind, through = through }
                    push(heap, g + heuristic(ix, iz), nextKey)
                end
            end
            for _, direction in ipairs(DIRECTIONS) do
                local nx, nz = node.ix + direction[1], node.iz + direction[2]
                local floor = floorOf(nx, nz, node.floor, ray)
                if floor then
                    local rise = floor - node.floor
                    if rise <= CLIMB_UP and rise >= -DROP_MAX and standable(memo, nx, nz, floor, overlap) then
                        local diagonalOk = direction[3] == 1
                            or (standable(memo, node.ix + direction[1], node.iz, node.floor, overlap) and standable(memo, node.ix, node.iz + direction[2], node.floor, overlap))
                        if diagonalOk then
                            if rise > JUMP_UP then
                                offer(nx, nz, floor, direction[3] + CLIMB_COST, "climb")
                            elseif rise > STEP_UP then
                                offer(nx, nz, floor, direction[3] + JUMP_COST, "jump")
                            else
                                offer(nx, nz, floor, direction[3], nil)
                            end
                        end
                    end
                end
            end
            for _, edge in ipairs(links[node.ix .. "," .. node.iz] or {}) do
                local floor = not (options.noVents and edge[4] == "Vent") and floorOf(edge[1], edge[2], edge[3], ray)
                if floor then
                    offer(edge[1], edge[2], floor, edge[6], edge[4], edge[5])
                end
            end
        end
    end
    if not found then
        return nil, "no way there"
    end

    -- back from the goal
    local list = {}
    local node = found
    while node and node.parent do
        table.insert(list, 1, node)
        node = nodes[node.parent]
    end
    local points = { { position = Vector3.new(from.X, startFloor, from.Z) } }
    for _, item in ipairs(list) do
        if item.kind and item.through then
            table.insert(points, { position = item.through }) -- the near side of the window / vent / door
        end
        table.insert(points, { position = Vector3.new(item.ix * CELL, item.floor, item.iz * CELL), kind = item.kind })
    end
    table.insert(points, { position = Vector3.new(to.X, found.floor, to.Z) })

    -- straight legs: from each point to the farthest plain one that can be walked in a line
    local function clearLine(a, b)
        if math.abs(a.Y - b.Y) > STEP_UP then
            return false
        end
        local offset = b - a
        local length = Vector3.new(offset.X, 0, offset.Z).Magnitude
        if length < 0.1 then
            return true
        end
        local lift = Vector3.new(0, BODY_LIFT, 0)
        if workspace:Blockcast(CFrame.lookAt(a + lift, b + lift), BODY, offset, ray) then
            return false
        end
        for along = 1.5, length, 1.5 do
            local point = a + offset * (along / length)
            local hit = workspace:Raycast(point + Vector3.new(0, 2.5, 0), Vector3.new(0, -5, 0), ray)
            if not hit or math.abs(hit.Position.Y - point.Y) > 1 then
                return false -- a hole or a step on the way
            end
        end
        return true
    end
    local steps = {}
    local index = 1
    while index < #points do
        local nextIndex = index + 1
        if not points[nextIndex].kind then
            for far = math.min(#points, index + LOOKAHEAD), index + 2, -1 do
                local plain = true
                for middle = index + 1, far do
                    if points[middle].kind then
                        plain = false
                        break
                    end
                end
                if plain and clearLine(points[index].position, points[far].position) then
                    nextIndex = far
                    break
                end
            end
        end
        table.insert(steps, points[nextIndex])
        index = nextIndex
        if os.clock() - sliceAt > SLICE then
            yield()
            sliceAt = os.clock()
        end
    end
    return steps, count, found.g * CELL
end

function NavGrid.clear()
    table.clear(memos)
end

return NavGrid
