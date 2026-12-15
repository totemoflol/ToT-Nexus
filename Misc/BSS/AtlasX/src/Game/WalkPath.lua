--[[
    Game/WalkPath.lua
    Ground path planner for Walk movement.

    Humanoid:MoveTo in a straight line walks into walls, fences, machines and
    cliffs. Roblox's PathfindingService does not help in this game (checked
    live: NoPath to almost every field, even from the hive area, and "too
    long" past a few hundred studs), so Atlas X plans over the real
    collision geometry itself.

    WalkPath.plan(from, to, options) returns a list of steps
        { position = Vector3, jump = boolean }
    (from excluded, to last) or nil and a reason.

    How it plans (a grid A* built lazily while it searches):
      * cells are CELL studs wide; a node is a cell plus a floor height, so
        bridges, platforms and multi-level areas work (the floor under a
        neighbour is found by a downward ray from just above the current
        floor, not from the sky);
      * a cell can be stood in when the floor is walkable (upward normal),
        within STEP_UP of the current floor (or a drop of up to DROP_MAX) and
        a body-sized box above the floor touches no collidable part;
      * a low obstacle (a fence, a kerb) that is thin enough and lower than
        the character can jump becomes a jump edge over it;
      * diagonal moves need both side cells free (no corner cutting);
      * the result is simplified: nodes in a line merge, and farther
        look-ahead legs replace a run of nodes when a swept box and floor
        samples show the straight leg is walkable.
    Work is time-sliced (SLICE_SECONDS per frame) through options.yield, and
    results are cached by rounded start and goal.

    Only parts that are collidable count; the character, other players' ghost
    parts and the game's effect folders are ignored.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua); this module needs none

local WalkPath = {}

local Players = game:GetService("Players")

-- Tunables ------------------------------------------------------------------
local CELL = 4 -- grid size in studs
local STEP_UP = 2.3 -- highest rise between neighbouring floors that is simply walked
local RAMP_RISE = 5.6 -- highest rise per cell on a continuous slope (a ramp, up to about 54 degrees)
local RAMP_TOLERANCE = 1.1 -- how far the floor halfway may be from the straight rise
local DROP_MAX = 220 -- longest drop that is accepted (the game has no fall damage: a cliff is a way down)
local SUPPORT = 1.7 -- the body needs floor this far to each side of its centre
local SUPPORT_TOLERANCE = 2.4 -- how far a side floor may differ from the centre floor
local MIN_NORMAL_Y = 0.6 -- flattest-to-steepest floor that is walkable (cos 53 deg)
local BODY = Vector3.new(3.4, 4.2, 3.4) -- clearance box
local BODY_LIFT = 4.7 -- box centre above the floor (bottom 2.6: steps, kerbs and ramps behind are ignored)
local JUMP_CLEARANCE = 5 -- studs above the jump-over obstacle the body box must clear
local MAX_JUMP_HEIGHT = 22 -- never plan a jump higher than this, whatever the jump power says
local MAX_NODES = 40000 -- cells evaluated per plan (all corridor sizes together)
local PADDING = { 90, 300 } -- corridor padding around the straight line, tried in turn
local FAIL_CACHE_SECONDS = 240 -- a trip with no path is not searched again for this long
local HEURISTIC_WEIGHT = 1.35 -- slightly greedy: faster, a little longer paths
local SLICE_SECONDS = 0.008 -- planning work per frame before it yields
local CACHE_SECONDS = 600
local CACHE_LIMIT = 48
local LOOKAHEAD = 10 -- nodes the simplifier tries to skip at once
local MIN_PLAN_DISTANCE = 12

-- Folders whose contents move or are only effects.
local IGNORED_FOLDERS = {
    "Particles", "Collectibles", "Gadgets", "Stations", "Monsters", "NPCBees", "Bees", "Balloons",
    "GhostPlayerParts",
}

local DIRECTIONS = {
    { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 },
    { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 },
}

local cache = {}
local cacheCount = 0

-- Cell memo shared by every plan: the map is static, so a cell evaluated once
-- (standable or not, and the height of what blocks it) stays valid. It is
-- dropped when it grows too big or when the bee gates change (a gate that
-- opens stops being a wall).
local MEMO_LIMIT = 160000
local memoCells, memoTops, memoFloors, memoLandings, memoCount, memoGates = {}, {}, {}, {}, 0, nil

local function gateSignature()
    local gates = workspace:FindFirstChild("Gates")
    if not gates then
        return ""
    end
    local bits = {}
    for _, part in ipairs(gates:GetDescendants()) do
        if part:IsA("BasePart") then
            bits[#bits + 1] = part.CanCollide and "1" or "0"
        end
    end
    return table.concat(bits)
end

local function refreshMemo()
    local signature = gateSignature()
    if memoGates ~= signature or memoCount > MEMO_LIMIT then
        memoCells, memoTops, memoFloors, memoLandings, memoCount, memoGates = {}, {}, {}, {}, 0, signature
    end
end

-- Shared query parameters (rebuilt every few seconds: players come and go) ----
local rayParams, overlapParams, paramsAt = nil, nil, 0

local function buildParams()
    local list = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            list[#list + 1] = player.Character
        end
    end
    for _, name in ipairs(IGNORED_FOLDERS) do
        local folder = workspace:FindFirstChild(name)
        if folder then
            list[#list + 1] = folder
        end
    end
    rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    rayParams.RespectCanCollide = true
    rayParams.FilterDescendantsInstances = list
    overlapParams = OverlapParams.new()
    overlapParams.FilterType = Enum.RaycastFilterType.Exclude
    overlapParams.RespectCanCollide = true
    overlapParams.MaxParts = 6
    overlapParams.FilterDescendantsInstances = list
    paramsAt = os.clock()
end

local function params()
    if not rayParams or os.clock() - paramsAt > 3 then
        buildParams()
    end
end

-- Jump height of the local character (studs), conservative.
-- Parts overlapping the body box at `cframe`, by their real shape. (GetPartBoundsInBox compares
-- bounding boxes only: an arch, a wedge or a tilted slab then "blocks" all the empty air in its box,
-- e.g. the 35 Bee Gate frame that the character walks through.) The probe part is never parented.
local probe = nil
local function overlapping(cframe)
    if not probe then
        probe = Instance.new("Part")
        probe.Name = "AtlasXProbe"
        probe.Anchored = true
        probe.CanCollide = false
        probe.CanQuery = false
        probe.CanTouch = false
        probe.Size = BODY
    end
    probe.CFrame = cframe
    return workspace:GetPartsInPart(probe, overlapParams)
end

-- Jump physics of the local character. Measured from a hand-recorded run (owner's jump
-- power 77, walk speed 33, gravity 192.5): the apex above the take-off was 17.4 studs
-- (77^2 / (2 * 192.5) = 15.4, so the effective take-off speed is about 1.065 x the jump
-- power) and the jumps covered 14-25 studs sideways while rising 5-17 studs: that matches
-- flight time t = (v0 + sqrt(v0^2 - 2 g dy)) / g at the walk speed.
local JUMP_SPEED_FACTOR = 1.065
local MAX_JUMP_CELLS = 9 -- farthest landing tried, in cells (36 studs)

local function jumpPhysics()
    local character = Players.LocalPlayer and Players.LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local gravity = workspace.Gravity
    local v0, speed = 77, 33
    if humanoid then
        local ok, power, walk = pcall(function()
            local power
            if humanoid.UseJumpPower then
                power = humanoid.JumpPower
            else
                power = math.sqrt(2 * workspace.Gravity * humanoid.JumpHeight)
            end
            return power, humanoid.WalkSpeed
        end)
        if ok and type(power) == "number" and power > 0 then
            v0, speed = power, math.clamp(walk, 12, 90)
        end
    end
    v0 *= JUMP_SPEED_FACTOR
    local apex = v0 * v0 / (2 * gravity)
    return {
        v0 = v0, g = gravity, speed = speed, apex = apex,
        max = math.min(apex * 0.92 + 0.8, MAX_JUMP_HEIGHT), -- highest ledge planned for: a margin below what a human cleared (17.4)
    }
end

-- Flight time, the farthest sideways distance (with a margin) and the NEAREST take-off for a
-- landing dy above the take-off. The nearest matters for a ledge: the jump must already be
-- dy high when it reaches the ledge's face, which takes time tUp = (v0 - sqrt(v0^2 - 2 g dy)) / g
-- at the walk speed, so a take-off closer than speed * tUp hits the wall.
local function jumpFlight(physics, dy)
    local d = math.min(dy, physics.apex - 0.05)
    local root = math.sqrt(math.max(physics.v0 * physics.v0 - 2 * physics.g * d, 0))
    local t = (physics.v0 + root) / physics.g
    local tUp = (physics.v0 - root) / physics.g
    local nearest = dy > STEP_UP and physics.speed * tUp * 0.9 or 0
    return t, physics.speed * t * 0.88, nearest
end

-- Top of a part in world space (from its eight corners).
local function partTop(part)
    local cf, size = part.CFrame, part.Size
    local top = -math.huge
    for _, sx in ipairs({ -0.5, 0.5 }) do
        for _, sy in ipairs({ -0.5, 0.5 }) do
            for _, sz in ipairs({ -0.5, 0.5 }) do
                top = math.max(top, cf:PointToWorldSpace(Vector3.new(sx * size.X, sy * size.Y, sz * size.Z)).Y)
            end
        end
    end
    return top
end

-- Search state ---------------------------------------------------------------
local function makeSegment(a, b)
    local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
    local direction = flat.Magnitude > 0 and flat.Unit or Vector3.new(1, 0, 0)
    return { x = a.X, z = a.Z, direction = direction, side = Vector3.new(-direction.Z, 0, direction.X), length = flat.Magnitude }
end

local function makeSearch(from, to, pad, jumpMax, budget, blocked, transports)
    -- The corridor is the straight line start -> goal, plus (when a transport may
    -- be used) start -> where it starts and where it lands -> goal.
    local segments = { makeSegment(from, to) }
    for _, transport in ipairs(transports or {}) do
        segments[#segments + 1] = makeSegment(from, transport.from)
        segments[#segments + 1] = makeSegment(transport.to, to)
    end
    local search = {
        cells = memoCells, -- key -> info or false (shared between plans)
        tops = memoTops, -- key -> height of what blocks the cell
        evaluated = 0,
    }

    -- Corridor test: distance from the straight line and from the ends.
    function search.inCorridor(x, z)
        for _, segment in ipairs(segments) do
            local dx, dz = x - segment.x, z - segment.z
            local along = dx * segment.direction.X + dz * segment.direction.Z
            local across = dx * segment.side.X + dz * segment.side.Z
            if along > -pad and along < segment.length + pad and math.abs(across) < pad then
                return true
            end
        end
        return false
    end

    local function key(cx, cz, y)
        return ((cx + 16384) * 32768 + (cz + 16384)) * 128 + math.clamp(math.floor(y / 6) + 32, 0, 127)
    end
    search.key = key

    -- Floor below (x, z) reachable from height y, or nil.
    function search.floor(x, z, y, exact)
        -- remembered per cell and 3-stud band of the starting height (the map is static)
        local fk = ((math.floor(x / CELL + 0.5) + 16384) * 32768 + (math.floor(z / CELL + 0.5) + 16384)) * 64
            + math.clamp(math.floor(y / 3) + 16, 0, 63)
        local known = not exact and memoFloors[fk] or nil
        if known ~= nil then
            return known or nil
        end
        budget.tick()
        local top = y + STEP_UP + 0.4
        local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -(STEP_UP + 0.4 + DROP_MAX), 0), rayParams)
        local result = hit and hit.Normal.Y >= MIN_NORMAL_Y and hit.Position.Y or false
        if not exact then
            memoFloors[fk] = result
            memoCount += 1
        end
        return result or nil
    end

    -- Parts in the body box over a floor at (x, floorY, z).
    function search.blockers(x, floorY, z)
        budget.tick()
        return overlapping(CFrame.new(x, floorY + BODY_LIFT, z))
    end

    -- Height of a continuous slope up to (x, z) from (fromX, fromZ) at floor
    -- fromY, or nil: the floor at the cell and halfway must both be walkable
    -- and the halfway floor must lie on the straight rise.
    function search.ramp(x, z, fromX, fromZ, fromY)
        budget.tick()
        local top = fromY + RAMP_RISE + 0.4
        local down = Vector3.new(0, -(RAMP_RISE + 0.4 + 1), 0)
        local hit = workspace:Raycast(Vector3.new(x, top, z), down, rayParams)
        if not hit or hit.Normal.Y < MIN_NORMAL_Y then
            return nil
        end
        local rise = hit.Position.Y - fromY
        if rise <= STEP_UP or rise > RAMP_RISE then
            return nil
        end
        local mx, mz = (x + fromX) / 2, (z + fromZ) / 2
        local mid = workspace:Raycast(Vector3.new(mx, top, mz), down, rayParams)
        if not mid or mid.Normal.Y < MIN_NORMAL_Y or math.abs(mid.Position.Y - (fromY + rise / 2)) > RAMP_TOLERANCE then
            return nil
        end
        return hit.Position.Y
    end

    -- Node for the cell containing (x, z) standing at floor y; false = blocked.
    -- Landing for a jump from `node`: the first surface within jumpMax above
    -- (or DROP_MAX below) the take-off floor at cell (cx, cz), with room for
    -- the body, or nil.
    function search.landing(cx, cz, node)
        local x, z = cx * CELL, cz * CELL
        local lk = ((cx + 16384) * 32768 + (cz + 16384)) * 64 + math.clamp(math.floor(node.y / 3) + 16, 0, 63)
        local known = memoLandings[lk]
        if known ~= nil then
            return known or nil
        end
        budget.tick()
        local top = node.y + jumpMax + 0.4
        local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -(jumpMax + 0.4 + DROP_MAX), 0), rayParams)
        local result = false
        if hit and hit.Normal.Y >= MIN_NORMAL_Y then
            local k = key(cx, cz, hit.Position.Y)
            local info = search.cells[k]
            if info == nil then
                search.evaluated += 1
                if #search.blockers(x, hit.Position.Y, z) == 0 then
                    info = { cx = cx, cz = cz, y = hit.Position.Y }
                else
                    info = false
                end
                search.cells[k] = info
                memoCount += 1
            end
            result = info
        end
        memoLandings[lk] = result
        memoCount += 1
        return result or nil
    end

    -- The jump arc from `node` to `landing` (dy higher) is free of solids: the body box is
    -- tested at a quarter, half and three quarters of the way along the arc.
    function search.arcClear(node, landing, dy, physics)
        local t = jumpFlight(physics, dy)
        local fromX, fromZ = node.cx * CELL, node.cz * CELL
        local toX, toZ = landing.cx * CELL, landing.cz * CELL
        for _, fraction in ipairs({ 0.25, 0.5, 0.75 }) do
            local tt = t * fraction
            local height = node.y + physics.v0 * tt - 0.5 * physics.g * tt * tt
            local x, z = fromX + (toX - fromX) * fraction, fromZ + (toZ - fromZ) * fraction
            budget.tick()
            if #overlapping(CFrame.new(x, height + BODY_LIFT, z)) > 0 then
                return false
            end
        end
        return true
    end

    -- A cell that is solid at its own floor may still be a ramp up from where
    -- we stand: returns the node on the ramp, the ramp height and its key.
    local function rampNode(cx, cz, x, z, fromY, fromX, fromZ)
        local ramp = search.ramp(x, z, fromX, fromZ, fromY)
        if not ramp then
            return nil
        end
        local rk = key(cx, cz, ramp)
        local rinfo = search.cells[rk]
        if rinfo == nil then
            search.evaluated += 1
            if #search.blockers(x, ramp, z) == 0 then
                rinfo = { cx = cx, cz = cz, y = ramp }
            else
                rinfo = false
            end
            search.cells[rk] = rinfo
            memoCount += 1
        end
        return rinfo, ramp, rk
    end

    function search.node(cx, cz, fromY, fromX, fromZ)
        local x, z = cx * CELL, cz * CELL
        if blocked then
            for _, point in ipairs(blocked) do
                if (x - point.X) ^ 2 + (z - point.Z) ^ 2 < 36 then
                    return false, nil, nil -- a spot the walker got stuck at
                end
            end
        end
        local floorY = search.floor(x, z, fromY)
        if not floorY then
            return false, nil, nil
        end
        local k = key(cx, cz, floorY)
        local cached = search.cells[k]
        if cached == nil then
            search.evaluated += 1
            local parts = search.blockers(x, floorY, z)
            if #parts == 0 then
                cached = { cx = cx, cz = cz, y = floorY }
            else
                cached = false
                local tallest = -math.huge
                for _, part in ipairs(parts) do
                    tallest = math.max(tallest, part:IsA("Terrain") and math.huge or partTop(part))
                end
                search.tops[k] = tallest -- remembered for jump-over tests
            end
            search.cells[k] = cached
            memoCount += 1
        end
        if cached == false and fromX then
            local rinfo, ramp, rk = rampNode(cx, cz, x, z, fromY, fromX, fromZ)
            if rinfo then
                return rinfo, ramp, rk
            end
        end
        return cached, floorY, k
    end
    return search
end

-- Binary min-heap on field f --------------------------------------------------
local function heapPush(heap, node)
    heap[#heap + 1] = node
    local i = #heap
    while i > 1 do
        local parent = i // 2
        if heap[parent].f <= heap[i].f then
            break
        end
        heap[parent], heap[i] = heap[i], heap[parent]
        i = parent
    end
end

local function heapPop(heap)
    local top = heap[1]
    local last = table.remove(heap)
    if #heap > 0 then
        heap[1] = last
        local i, n = 1, #heap
        while true do
            local l, r, s = i * 2, i * 2 + 1, i
            if l <= n and heap[l].f < heap[s].f then s = l end
            if r <= n and heap[r].f < heap[s].f then s = r end
            if s == i then break end
            heap[s], heap[i] = heap[i], heap[s]
            i = s
        end
    end
    return top
end

-- Work budget: yields now and then so planning never holds a frame.
local function makeBudget(yieldFn)
    local budget = { cancelled = false, sliceStart = os.clock() }
    function budget.tick()
        if os.clock() - budget.sliceStart >= SLICE_SECONDS then
            if yieldFn then
                if yieldFn() == false then
                    budget.cancelled = true
                end
            else
                task.wait()
            end
            budget.sliceStart = os.clock()
        end
    end
    return budget
end

-- One A* run inside a corridor. Returns the node chain or nil, reason.
local function runSearch(from, to, pad, jumpMax, budget, trace, blocked, cellLimit, transports, physics)
    local search = makeSearch(from, to, pad, jumpMax, budget, blocked, transports)
    params()
    local startCx, startCz = math.floor(from.X / CELL + 0.5), math.floor(from.Z / CELL + 0.5)
    local goalCx, goalCz = math.floor(to.X / CELL + 0.5), math.floor(to.Z / CELL + 0.5)

    -- The start stands wherever the character is; use its own floor height.
    local startFloor = search.floor(from.X, from.Z, from.Y - 1, true) or (from.Y - 3)
    local startKey = search.key(startCx, startCz, startFloor)
    local goalFloor = to.Y - 3 -- the floor under the goal (root height is about 3 above it)
    local function toGoal(cx, cz, y)
        -- horizontal distance plus half the height difference: a goal on a cliff top is not "near" its foot
        return ((cx - goalCx) ^ 2 + (cz - goalCz) ^ 2) ^ 0.5 * CELL + math.abs(y - goalFloor) * 0.5
    end
    local startNode = { cx = startCx, cz = startCz, y = startFloor, g = 0, key = startKey }
    startNode.f = toGoal(startCx, startCz, startFloor) * HEURISTIC_WEIGHT
    local open, best, closed = { startNode }, {}, {}
    best[startKey] = startNode
    local nearest, nearestH = startNode, math.huge

    -- Adds the edge node -> info (a neighbour found by walking, dropping or jumping).
    local function push(node, info, cost, isJump)
        local k = search.key(info.cx, info.cz, info.y)
        local g = node.g + cost + (info.y < node.y - 6 and (3 + (node.y - info.y) * 0.05) or 0)
        local known = best[k]
        if not known or g < known.g then
            local neighbour = {
                cx = info.cx, cz = info.cz, y = info.y, g = g, key = k,
                f = g + toGoal(info.cx, info.cz, info.y) * HEURISTIC_WEIGHT, parent = node, jump = isJump,
            }
            best[k] = neighbour
            heapPush(open, neighbour)
        end
    end

    while #open > 0 do
        if budget.cancelled then
            return nil, "cancelled"
        end
        if search.evaluated > cellLimit then
            break
        end
        local node = heapPop(open)
        if not closed[node.key] then
            closed[node.key] = true
            local h = toGoal(node.cx, node.cz, node.y)
            if h < nearestH then
                nearest, nearestH = node, h
            end
            if h <= CELL * 1.5 + 4 then
                nearest = node
                break
            end
            for _, d in ipairs(DIRECTIONS) do
                local ncx, ncz = node.cx + d[1], node.cz + d[2]
                local nx, nz = ncx * CELL, ncz * CELL
                if search.inCorridor(nx, nz) then
                    local diagonal = d[1] ~= 0 and d[2] ~= 0
                    local cost = (diagonal and 1.4142 or 1) * CELL
                    local fromX, fromZ = node.cx * CELL, node.cz * CELL
                    local info = search.node(ncx, ncz, node.y, fromX, fromZ)
                    -- Corner cutting: both side cells must be walkable too.
                    if info and diagonal then
                        local a = search.node(node.cx + d[1], node.cz, node.y, fromX, fromZ)
                        local b = search.node(node.cx, node.cz + d[2], node.y, fromX, fromZ)
                        if not a or not b then
                            info = false
                        end
                    end
                    -- A step up or down that is too big is not a walk: info is nil from floor().
                    if info and info.y - node.y > RAMP_RISE then
                        info = false
                    end
                    -- A jump: up onto a ledge, over something low, or across a gap to a floor at about
                    -- the same height (the neighbour is blocked, or a drop of more than 4 studs).
                    local jumpInfo, jumpCost
                    local wantsJump = info == false
                    if info and info.y < node.y - 4 then
                        wantsJump = true -- also consider crossing instead of dropping
                    end
                    if wantsJump then
                        local top
                        if info == false then
                            local _, _, k = search.node(ncx, ncz, node.y, fromX, fromZ)
                            top = k and search.tops[k]
                            if top and top - node.y > jumpMax then
                                wantsJump = false -- too tall to jump over
                            end
                        end
                    end
                    if wantsJump then
                        -- Candidates one cell farther each; the take-off must be neither too close (the jump is
                        -- not as high as the ledge yet when it reaches its face) nor too far (out of reach), with a
                        -- margin on both sides because the walker is not exact. The best of the first few wins.
                        local stepLength = (diagonal and 1.4142 or 1) * CELL
                        local bestLanding, bestScore, bestDy, bestDistance, firstAt
                        for reach = 1, MAX_JUMP_CELLS do
                            if firstAt and reach > firstAt + 3 then
                                break
                            end
                            local distance = reach * stepLength
                            local landing = search.landing(node.cx + d[1] * reach, node.cz + d[2] * reach, node)
                            if landing then
                                local dy = landing.y - node.y
                                if dy <= jumpMax and dy >= -6 and (dy > STEP_UP or reach > 1 or info == false) then
                                    local _, reachable, nearest = jumpFlight(physics, dy)
                                    local low, high = nearest * 1.25, reachable * 0.85
                                    if distance >= low and distance <= high and search.arcClear(node, landing, dy, physics) then
                                        local score = math.abs(distance - (low + high) / 2) + math.max(dy, 0) * 0.3
                                        if not bestScore or score < bestScore then
                                            bestLanding, bestScore, bestDy, bestDistance = landing, score, dy, distance
                                        end
                                        firstAt = firstAt or reach
                                    end
                                end
                            end
                        end
                        if bestLanding then
                            jumpInfo = bestLanding
                            jumpCost = bestDistance + 6 + math.max(bestDy, 0) * 0.6
                                + math.max(bestDy - physics.apex * 0.7, 0) * 2 -- high ledges are riskier
                        end
                    end
                    if info then
                        push(node, info, cost, false)
                    end
                    if jumpInfo then
                        push(node, jumpInfo, jumpCost, true)
                    end
                end
            end
            -- Transports (a cannon): from a node standing on the launch spot, one edge to where it lands.
            for _, transport in ipairs(transports or {}) do
                local fx, fz = transport.from.X - node.cx * CELL, transport.from.Z - node.cz * CELL
                if fx * fx + fz * fz <= (CELL * 1.7) ^ 2 and math.abs(node.y - (transport.from.Y - 3)) <= 6 then
                    local lcx, lcz = math.floor(transport.to.X / CELL + 0.5), math.floor(transport.to.Z / CELL + 0.5)
                    local ly = transport.to.Y - 3
                    local k = search.key(lcx, lcz, ly)
                    local g = node.g + (transport.cost or 150)
                    local known = best[k]
                    if not known or g < known.g then
                        local neighbour = {
                            cx = lcx, cz = lcz, y = ly, g = g, key = k,
                            f = g + toGoal(lcx, lcz, ly) * HEURISTIC_WEIGHT, parent = node, transport = transport,
                        }
                        best[k] = neighbour
                        heapPush(open, neighbour)
                    end
                end
            end
        end
    end
    local reached = nearestH <= CELL * 2.5 + 6
    if not reached then
        if trace then
            trace(("search stopped %d cells (pad %d), nearest %.0f studs from the goal at (%d, %d, %d)"):format(
                search.evaluated, pad, nearestH, nearest.cx * CELL, nearest.y, nearest.cz * CELL))
        end
        return nil, "no path", nearest
    end
    local chain = {}
    local cursor = nearest
    while cursor do
        table.insert(chain, 1, cursor)
        cursor = cursor.parent
    end
    return chain, search.evaluated
end

-- The floor extends SUPPORT studs to every side of (x, z) at about height y
-- (so the character does not stand on the edge of a ramp or platform).
local function supported(x, z, y)
    for _, dx in ipairs({ -SUPPORT, SUPPORT }) do
        for _, dz in ipairs({ -SUPPORT, SUPPORT }) do
            local hit = workspace:Raycast(Vector3.new(x + dx, y + STEP_UP + 0.6, z + dz), Vector3.new(0, -(STEP_UP * 2 + 2), 0), rayParams)
            if not hit or hit.Normal.Y < MIN_NORMAL_Y or math.abs(hit.Position.Y - y) > SUPPORT_TOLERANCE then
                return false
            end
        end
    end
    return true
end

-- Straight leg a -> b is walkable: a swept body box is clear and the floor
-- under samples every 3 studs stays within STEP_UP of the straight line.
local function legWalkable(a, b)
    params()
    local d = b - a
    local length = d.Magnitude
    if length < 1 then
        return true
    end
    local sweep = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
    -- body box swept along the leg (at the leg's own start height)
    local steps = math.max(1, math.ceil(length / 3))
    local lastY = a.Y
    for i = 1, steps do
        local t = i / steps
        local x, z = a.X + sweep.X * t, a.Z + sweep.Z * t
        local ray = workspace:Raycast(Vector3.new(x, lastY + STEP_UP + 0.4, z), Vector3.new(0, -(STEP_UP + 0.4 + 6), 0), rayParams)
        if not ray or ray.Normal.Y < MIN_NORMAL_Y then
            return false
        end
        local expected = a.Y + (b.Y - a.Y) * t
        if math.abs(ray.Position.Y - expected) > STEP_UP + 0.5 then
            return false
        end
        local parts = overlapping(CFrame.new(x, ray.Position.Y + BODY_LIFT, z))
        if #parts > 0 then
            return false
        end
        if not supported(x, z, ray.Position.Y) then
            return false
        end
        lastY = ray.Position.Y
    end
    return true
end

-- Chain of nodes -> steps (positions at standing height, jump flags), merged
-- and shortcut where a longer straight leg is walkable.
local function toSteps(chain, from, to)
    local points = {}
    for index, node in ipairs(chain) do
        points[#points + 1] = { pos = Vector3.new(node.cx * CELL, node.y, node.cz * CELL), jump = node.jump == true, transport = node.transport }
        if index == 1 then
            points[1].pos = Vector3.new(from.X, node.y, from.Z)
            points[1].jump = false
        end
    end
    -- Nodes on the edge of a ramp or platform move toward the middle.
    params()
    for index = 2, #points - 1 do
        local point = points[index]
        local pos = point.pos
        if not supported(pos.X, pos.Z, pos.Y) then
            local before, after = points[index - 1].pos, points[index + 1].pos
            local along = Vector3.new(after.X - before.X, 0, after.Z - before.Z)
            if along.Magnitude > 0.1 then
                local side = Vector3.new(-along.Unit.Z, 0, along.Unit.X)
                for _, offset in ipairs({ 2, -2, 3.5, -3.5, 5, -5 }) do
                    local x, z = pos.X + side.X * offset, pos.Z + side.Z * offset
                    if supported(x, z, pos.Y) and #overlapping(CFrame.new(x, pos.Y + BODY_LIFT, z)) == 0 then
                        point.pos = Vector3.new(x, pos.Y, z)
                        break
                    end
                end
            end
        end
    end
    -- Shortcuts: from point i, jump ahead to the farthest j (within LOOKAHEAD)
    -- whose straight leg is walkable and contains no jump step.
    local result = { points[1] }
    local i = 1
    while i < #points do
        local reach = i + 1
        local limit = math.min(#points, i + LOOKAHEAD)
        for k = i + 1, limit do
            if points[k].jump or points[k].transport then
                limit = k - 1 -- never skip over a jump or a transport
                break
            end
        end
        -- Farthest walkable point by bisection (walkability is close to monotone).
        local lo, hi = i + 1, limit
        while lo < hi do
            local mid = (lo + hi + 1) // 2
            if legWalkable(points[i].pos, points[mid].pos) then
                lo = mid
            else
                hi = mid - 1
            end
        end
        reach = math.max(lo, i + 1)
        result[#result + 1] = points[reach]
        i = reach
    end
    -- A jump step is "jump here, then land there": the flag marks the take-off
    -- waypoint (the one before the landing).
    local steps = {}
    for index = 2, #result do
        local previous = result[index - 1]
        local current = result[index]
        local standing = current.pos + Vector3.new(0, 3, 0)
        if current.transport and current.transport.steps then
            -- a recorded route: its own steps (walks and jumps), ending where it ends
            for recordedIndex, recorded in ipairs(current.transport.steps) do
                steps[#steps + 1] = {
                    position = recorded.position, jump = recorded.jump, landing = recorded.landing,
                    route = current.transport.name, routeIndex = recordedIndex,
                }
            end
            standing = current.transport.to
        elseif current.transport then
            -- walk to the launch spot, use it, then carry on from where it lands
            steps[#steps + 1] = {
                position = current.transport.from, jump = false,
                transport = current.transport.name, landing = current.transport.to,
            }
            standing = current.transport.to
        elseif current.jump then
            -- take-off just before the obstacle: halfway between previous and landing
            steps[#steps + 1] = { position = previous.pos + Vector3.new(0, 3, 0), jump = true, landing = standing }
        end
        steps[#steps + 1] = { position = standing, jump = false }
    end
    -- the last step is the goal itself
    steps[#steps] = { position = to, jump = false }
    return steps
end

local function roundedKey(from, to)
    local function r(v)
        return math.floor(v / 6 + 0.5)
    end
    return ("%d,%d,%d>%d,%d,%d"):format(r(from.X), r(from.Y), r(from.Z), r(to.X), r(to.Y), r(to.Z))
end

--[[
    WalkPath.plan(from, to, options)
    options.yield   function called now and then; return false to abort
    options.trace   function(message) for diagnostics
    Returns steps and an info table { cells, length, direct }, or nil and a reason.
]]
function WalkPath.plan(from, to, options)
    options = options or {}
    local straight = (to - from).Magnitude
    if straight < MIN_PLAN_DISTANCE then
        return { { position = to, jump = false } }, { cells = 0, length = straight, direct = straight }
    end
    local key = roundedKey(from, to)
    local cached = cache[key]
    if cached and not options.fresh and cached.failed and os.clock() - cached.time < FAIL_CACHE_SECONDS then
        return nil, "no path"
    end
    if cached and not options.fresh and not cached.failed and os.clock() - cached.time < CACHE_SECONDS then
        return table.clone(cached.steps), cached.info
    end
    local budget = makeBudget(options.yield)
    params()
    refreshMemo()
    local physics = jumpPhysics()
    local jumpMax = physics.max
    local chain, evaluated
    -- Walking only first; when that finds nothing, transports (a cannon) are allowed.
    local attempts = { false }
    if options.transports and #options.transports > 0 then
        attempts[2] = true
    end
    for _, withTransports in ipairs(attempts) do
        local used = 0
        for _, pad in ipairs(PADDING) do
            chain, evaluated = runSearch(from, to, pad, jumpMax, budget, options.trace, options.blocked, MAX_NODES - used,
                withTransports and options.transports or nil, physics)
            if chain or evaluated == "cancelled" or budget.cancelled then
                break
            end
            used += MAX_NODES // #PADDING
            if used >= MAX_NODES then
                break
            end
        end
        if chain or budget.cancelled then
            break
        end
    end
    if budget.cancelled then
        return nil, "cancelled"
    end
    if not chain then
        if not (options.blocked and #options.blocked > 0) then
            cache[key] = { time = os.clock(), failed = true }
        end
        return nil, "no path"
    end
    local steps = toSteps(chain, from, to)
    local length, previous = 0, from
    for _, step in ipairs(steps) do
        length += (step.position - previous).Magnitude
        previous = step.position
    end
    local info = { cells = evaluated, length = length, direct = straight }
    if options.blocked and #options.blocked > 0 then
        return steps, info -- a plan around a stuck spot is not cached
    end
    if cacheCount >= CACHE_LIMIT then
        table.clear(cache)
        cacheCount = 0
    end
    cache[key] = { time = os.clock(), steps = table.clone(steps), info = info }
    cacheCount += 1
    return steps, info
end

-- True when the straight walk from a to b has nothing in the way.
function WalkPath.straightOk(a, b)
    params()
    return legWalkable(Vector3.new(a.X, a.Y - 3, a.Z), Vector3.new(b.X, b.Y - 3, b.Z))
end

function WalkPath.clearCache()
    table.clear(cache)
    cacheCount = 0
    memoCells, memoTops, memoFloors, memoLandings, memoCount, memoGates = {}, {}, {}, {}, 0, nil
end

return WalkPath
