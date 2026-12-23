--[[
    Game/Course.lua
    AFK Clone Obby: finds a way through the course of a room and follows it.

    Course.plan(room, body)  -> route, or nil and the reason
    Course.walk(route, alive) -> true, or false and the reason
    Course.fly(route, speed, atLeast, alive)  the same way, moved along it at a steady speed and never in less
                              than `atLeast` seconds
    Course.approach(room, body, spot) -> a walk to a spot in the ready area that steps on no buy pad

    The floor is read from the room's real parts, one column of 2 x 2 studs at a time. An A* search joins the
    columns by steps and by jumps: a jump is only used when the character's own speed, jump height and gravity
    carry it there and its body fits through the arc. Walking uses the humanoid like a player does. Flying
    glides in straight lines from point to point (no jumps, owner's wish) and lifts only where such a line would
    touch a trap; Course.stride() is a body with longer jumps for courses a walk cannot do.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Course = {}

local CELL = 2 -- studs, one column of the floor map
local STEP_UP = 1.3 -- studs a walking step may rise
local STEP_DOWN = 2.6
local DROP = 45 -- deepest fall that is planned
local ROOT = 3 -- the root part's height above the floor
local BODY = Vector3.new(2.6, 4.2, 2.6)
local REACH = 0.93 -- share of the calculated jump length that is used
local SLICE = 0.006 -- s of planning per frame
local NODE_LIMIT = 26000

-- The game's own names for its parts (tags) and attributes.
local TAG = {
    Start = "起点区域",
    Finish = "终点区域",
    Checkpoint = "终点检查点",
    Barrier = "终点阻挡", -- opens at the checkpoint
    Trap = "陷阱",
    BuyPad = "场景购买按钮",
}
local START_HINT = "起点提示" -- faces the way a race leaves the start
local WALLS = "围墙"
local PASSABLE = { "房间克隆体", "特效", "客户端宝箱", "死亡回溯残影", "子弹目录", "奖励部件" }

function Course.room(index)
    for _, folder in ipairs(workspace:GetChildren()) do
        if folder:IsA("Folder") then
            for _, model in ipairs(folder:GetChildren()) do
                if model:IsA("Model") and tostring(model:GetAttribute("RoomIndex")) == tostring(index) then
                    return model
                end
            end
        end
    end
    return nil
end

local function tagged(model, tag)
    for _, part in ipairs(CollectionService:GetTagged(tag)) do
        if part:IsDescendantOf(model) then
            return part
        end
    end
    return nil
end

local function inside(position, part, margin)
    local at = part.CFrame:PointToObjectSpace(position)
    local half = part.Size / 2 + Vector3.new(margin or 0, margin or 0, margin or 0)
    return math.abs(at.X) <= half.X and math.abs(at.Y) <= half.Y and math.abs(at.Z) <= half.Z
end

-- What the body can do right now.
function Course.body(humanoid)
    local gravity = workspace.Gravity
    local height = humanoid.UseJumpPower and humanoid.JumpPower ^ 2 / (2 * gravity) or humanoid.JumpHeight
    return { speed = humanoid.WalkSpeed, height = height, gravity = gravity, launch = math.sqrt(2 * gravity * height) }
end

-- A body that jumps further than the character can: only for flying along.
function Course.stride(body)
    local height, speed = math.max(body.height, 16), math.max(body.speed, 42)
    return { speed = speed, height = height, gravity = body.gravity, launch = math.sqrt(2 * body.gravity * height) }
end

-- Floor map ------------------------------------------------------------------------------------------

local function newMap(model)
    local start, finish = tagged(model, TAG.Start), tagged(model, TAG.Finish)
    local checkpoint, barrier = tagged(model, TAG.Checkpoint), tagged(model, TAG.Barrier)
    if not (start and finish and checkpoint) then
        return nil, "the room is not loaded"
    end
    local hint = start.Parent:FindFirstChild(START_HINT)
    if not hint then
        return nil, "the start has no direction"
    end

    local ignored, traps, pads = { barrier }, {}, {}
    for _, name in ipairs(PASSABLE) do
        for _, object in ipairs(workspace:GetChildren()) do
            if object.Name == name then
                table.insert(ignored, object)
            end
        end
    end
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(ignored, player.Character)
        end
    end
    for _, trap in ipairs(CollectionService:GetTagged(TAG.Trap)) do
        if trap:IsDescendantOf(model) then
            table.insert(traps, trap)
        end
    end
    for _, pad in ipairs(CollectionService:GetTagged(TAG.BuyPad)) do
        if pad:IsDescendantOf(model) then
            table.insert(pads, pad)
        end
    end

    local cast = RaycastParams.new()
    cast.FilterType = Enum.RaycastFilterType.Exclude
    cast.FilterDescendantsInstances = ignored
    cast.RespectCanCollide = true
    cast.IgnoreWater = true
    local solid = OverlapParams.new()
    solid.FilterType = Enum.RaycastFilterType.Exclude
    solid.FilterDescendantsInstances = ignored
    solid.RespectCanCollide = true
    solid.MaxParts = 1
    local deadly = OverlapParams.new()
    deadly.FilterType = Enum.RaycastFilterType.Include
    deadly.FilterDescendantsInstances = traps
    deadly.MaxParts = 1

    local low, high = Vector3.new(math.huge, 0, math.huge), Vector3.new(-math.huge, 0, -math.huge)
    local top = start.Position.Y + 60
    local walls = model:FindFirstChild(WALLS)
    for _, part in ipairs(walls and walls:GetChildren() or {}) do
        if part:IsA("BasePart") then
            low, high = low:Min(part.Position), high:Max(part.Position)
        end
    end
    if low.X >= high.X then
        return nil, "the room has no walls"
    end

    return {
        model = model, start = start, finish = finish, checkpoint = checkpoint,
        forward = hint.CFrame.LookVector, traps = traps, pads = pads,
        cast = cast, solid = solid, deadly = deadly,
        low = low, high = high, top = top, columns = {}, count = 0,
    }
end

local function isTrap(map, part)
    for _, trap in ipairs(map.traps) do
        if part:IsDescendantOf(trap) then
            return true
        end
    end
    return false
end

-- Room for a body whose feet are at `feet`; `slope` is how far a tilted floor rises under half of it.
local function fits(map, feet, slope)
    local place = CFrame.new(feet + Vector3.new(0, 0.7 + (slope or 0) + BODY.Y / 2, 0))
    return #workspace:GetPartBoundsInBox(place, BODY, map.solid) == 0
        and #workspace:GetPartBoundsInBox(place, BODY, map.deadly) == 0
end

local function centre(ix, iz)
    return (ix + 0.5) * CELL, (iz + 0.5) * CELL
end

-- The floors of one column, highest first: { { y, node }, ... }
local function column(map, ix, iz)
    local key = ix * 65536 + iz
    local floors = map.columns[key]
    if floors then
        return floors
    end
    floors = {}
    map.columns[key] = floors
    local x, z = centre(ix, iz)
    if x <= map.low.X + 1 or x >= map.high.X - 1 or z <= map.low.Z + 1 or z >= map.high.Z - 1 then
        return floors
    end
    local from = map.top
    for _ = 1, 6 do
        local hit = workspace:Raycast(Vector3.new(x, from, z), Vector3.new(0, -150, 0), map.cast)
        if not hit then
            break
        end
        if isTrap(map, hit.Instance) then
            break
        end
        local tilt = math.sqrt(math.max(1 - hit.Normal.Y ^ 2, 0)) / math.max(hit.Normal.Y, 0.01) -- rise per stud
        if hit.Normal.Y > 0.6 and fits(map, hit.Position, tilt * BODY.X / 2) then
            map.count += 1
            local spot = Vector3.new(x, hit.Position.Y, z)
            local pad = false
            for _, part in ipairs(map.pads) do
                if inside(spot + Vector3.new(0, 1, 0), part, 1.7) then
                    pad = true
                    break
                end
            end
            table.insert(floors, { id = map.count, ix = ix, iz = iz, at = spot, pad = pad, tilt = tilt })
        end
        from = hit.Position.Y - 0.5
        -- what is inside this part is no floor: go on below it
        local bottom = hit.Instance.Position.Y - hit.Instance.Size.Y / 2
        if hit.Instance.Orientation.X == 0 and hit.Instance.Orientation.Z == 0 and bottom < from then
            from = bottom - 0.05
        end
    end
    return floors
end

-- The floor of a column that a step from height `y` leads to.
local function stepTo(map, ix, iz, y, tilt)
    for _, floor in ipairs(column(map, ix, iz)) do
        local rise = floor.at.Y - y
        local slope = math.max(floor.tilt, tilt or 0) * CELL * 1.5
        if rise <= STEP_UP + slope and rise >= -STEP_DOWN - slope then
            return floor
        end
    end
    return nil
end

local AROUND = {}
for dx = -1, 1 do
    for dz = -1, 1 do
        if dx ~= 0 or dz ~= 0 then
            table.insert(AROUND, { dx, dz, math.sqrt(dx * dx + dz * dz) * CELL })
        end
    end
end

-- Seconds in the air until the feet are `rise` studs above the take-off, on the way down.
local function airTime(body, rise)
    local rest = body.launch ^ 2 - 2 * body.gravity * rise
    return rest > 0 and (body.launch + math.sqrt(rest)) / body.gravity or nil
end

-- How far the floor goes on from the middle of its column in a direction (at most to the next column's middle).
local function brink(map, floor, direction)
    local out = 0
    for ahead = 0.4, 2, 0.4 do
        local hit = workspace:Raycast(floor.at + direction * ahead + Vector3.new(0, 2, 0), Vector3.new(0, -3, 0), map.cast)
        if not hit or math.abs(hit.Position.Y - floor.at.Y) > 0.6 + floor.tilt * ahead or not fits(map, hit.Position, floor.tilt * BODY.X / 2) then
            break
        end
        out = ahead
    end
    return direction * out
end

-- Is the way through the air free? Either at full speed from the take-off, or first up along a wall and then over it.
local function arcIsFree(map, body, from, to, seconds, launch)
    launch = launch or body.launch
    local way = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
    local length = way.Magnitude
    local rise = to.Y - from.Y
    local up = rise > 0 and 2 * launch / body.gravity - seconds or 0 -- when the feet first reach the landing's height
    for _, wait in ipairs(rise > 1 and { 0, up } or { 0 }) do
        if length <= (seconds - wait) * body.speed * REACH + 0.5 then
            local free = true
            for share = 0.12, 0.95, 0.12 do
                local t = seconds * share
                local along = math.clamp((t - wait) * body.speed / math.max(length, 0.01), 0, 1)
                local y = from.Y + launch * t - body.gravity * t * t / 2
                if not fits(map, Vector3.new(from.X + way.X * along, math.max(y, math.min(from.Y, to.Y)), from.Z + way.Z * along)) then
                    free = false
                    break
                end
            end
            if free then
                return wait
            end
        end
    end
    return nil
end

-- A straight way from one point to another, or one that rises `height` over its middle part; `ramp` is the share
-- of the way the rise takes (0: straight up first, where a trap stands right before the point).
local function glide(from, to, height, ramp)
    if height == 0 then
        return { from, to }
    end
    local up = Vector3.new(0, height, 0)
    return { from, from:Lerp(to, ramp) + up, from:Lerp(to, 1 - ramp) + up, to }
end

local function glideIsFree(map, points)
    for index = 2, #points do
        local from, way = points[index - 1], points[index] - points[index - 1]
        for along = 0, 1, 1 / math.max(math.ceil(way.Magnitude), 1) do
            -- the whole body, feet included, and a little below them
            local place = CFrame.new(from + way * along + Vector3.new(0, 2.2, 0))
            if #workspace:GetPartBoundsInBox(place, Vector3.new(BODY.X, 5.6, BODY.Z), map.deadly) > 0 then
                return false
            end
        end
    end
    return true
end

-- Search ---------------------------------------------------------------------------------------------

local function push(heap, item)
    local index = #heap + 1
    heap[index] = item
    while index > 1 do
        local up = index // 2
        if heap[up].f <= item.f then
            break
        end
        heap[index], heap[up] = heap[up], item
        index = up
    end
end

local function pop(heap)
    local first, last = heap[1], heap[#heap]
    heap[#heap] = nil
    if #heap > 0 then
        local index = 1
        heap[1] = last
        while true do
            local child = index * 2
            if child > #heap then
                break
            end
            if child < #heap and heap[child + 1].f < heap[child].f then
                child += 1
            end
            if heap[child].f >= last.f then
                break
            end
            heap[index], heap[child] = heap[child], last
            index = child
        end
    end
    return first
end

--[[ options: sources (floors), done(floor), aim (Vector3), allowed(position), pads (true: may step on buy pads) ]]
local function search(map, body, options)
    local best, from, jumped, closed, heap = {}, {}, {}, {}, {} -- jumped: { take-off, landing, falls, arc }
    local clock, opened = os.clock(), 0
    local nearest, closest = math.huge, nil
    local function reach(floor, cost, parent, jump)
        if best[floor.id] and best[floor.id] <= cost then
            return
        end
        best[floor.id], from[floor.id], jumped[floor.id] = cost, parent, jump
        push(heap, { f = cost + (floor.at - options.aim).Magnitude / body.speed, floor = floor, cost = cost })
    end
    local function usable(floor)
        return floor and (options.pads or not floor.pad) and (not options.allowed or options.allowed(floor.at))
    end
    for _, floor in ipairs(options.sources) do
        reach(floor, 0, nil, nil)
    end

    local farthest = airTime(body, -DROP) * body.speed * REACH
    while #heap > 0 do
        local item = pop(heap)
        local floor = item.floor
        if not closed[floor.id] and item.cost <= best[floor.id] then
            closed[floor.id] = true
            opened += 1
            local gap = (floor.at - options.aim).Magnitude
            if gap < nearest then
                nearest, closest = gap, floor.at
            end
            if options.done(floor) then
                local path = {}
                local node = floor
                while node do
                    local jump = jumped[node.id]
                    table.insert(path, 1, { at = jump and jump[2] or node.at, jump = jump and jump[1], fall = jump and jump[3], arc = jump and jump[4], floor = node })
                    node = from[node.id]
                end
                return path, item.cost
            end
            if opened > (options.limit or NODE_LIMIT) then
                return nil, "the course is too large", closest
            end

            local open = {}
            local gaps = 0
            for _, side in ipairs(AROUND) do
                local next = stepTo(map, floor.ix + side[1], floor.iz + side[2], floor.at.Y, floor.tilt)
                -- a diagonal step needs both corners
                if next and side[1] ~= 0 and side[2] ~= 0 then
                    if not (stepTo(map, floor.ix + side[1], floor.iz, floor.at.Y, floor.tilt) and stepTo(map, floor.ix, floor.iz + side[2], floor.at.Y, floor.tilt)) then
                        next = nil
                    end
                end
                if next then
                    open[side[1] * 3 + side[2]] = true
                else
                    gaps += 1
                end
            end
            for _, side in ipairs(AROUND) do
                if open[side[1] * 3 + side[2]] then
                    local next = stepTo(map, floor.ix + side[1], floor.iz + side[2], floor.at.Y, floor.tilt)
                    if usable(next) and not closed[next.id] then
                        reach(next, item.cost + side[3] / body.speed + gaps * 0.012, floor, nil)
                    end
                end
            end

            if gaps > 0 then
                local cells = math.ceil(farthest / CELL)
                for dx = -cells, cells do
                    for dz = -cells, cells do
                        local length = math.sqrt(dx * dx + dz * dz) * CELL
                        local heading = math.sign(math.round(dx / math.max(math.abs(dx), math.abs(dz), 1))) * 3
                            + math.sign(math.round(dz / math.max(math.abs(dx), math.abs(dz), 1)))
                        if length > 0 and length <= farthest + CELL and not open[heading] then
                            for _, next in ipairs(column(map, floor.ix + dx, floor.iz + dz)) do
                                local rise = next.at.Y - floor.at.Y
                                if rise <= body.height - 0.8 and rise >= -DROP and usable(next) and not closed[next.id] then
                                    local seconds = airTime(body, rise)
                                    local falling = rise <= -1.5 and math.sqrt(-2 * rise / body.gravity)
                                    if falling and length <= falling * body.speed * REACH + CELL then
                                        -- low enough to just walk off the edge
                                        local direction = Vector3.new(dx, 0, dz).Unit
                                        local takeOff = floor.at + brink(map, floor, direction) + direction * 0.6
                                        local cost = item.cost + math.max(falling + (takeOff - floor.at).Magnitude / body.speed, length / body.speed) + 0.06
                                        if (not best[next.id] or cost < best[next.id])
                                            and Vector3.new(next.at.X - takeOff.X, 0, next.at.Z - takeOff.Z).Magnitude <= falling * body.speed * REACH
                                            and arcIsFree(map, body, takeOff, next.at, falling, 0) then
                                            reach(next, cost, floor, { takeOff, next.at, true, { seconds = falling, wait = 0, launch = 0, speed = body.speed, gravity = body.gravity } })
                                        end
                                    end
                                    local carried = seconds and seconds * body.speed * REACH or 0
                                    if seconds and length <= carried + 2 * CELL then
                                        local cost = item.cost + math.max(seconds, length / body.speed) + 0.12
                                        if not best[next.id] or cost < best[next.id] then
                                            local direction = Vector3.new(dx, 0, dz).Unit
                                            local takeOff = floor.at + brink(map, floor, direction)
                                            local landing = next.at
                                            if (landing - takeOff).Magnitude > carried * 0.85 then
                                                landing += brink(map, next, -direction) * 0.8
                                            end
                                            local wait = Vector3.new(landing.X - takeOff.X, 0, landing.Z - takeOff.Z).Magnitude <= carried
                                                and arcIsFree(map, body, takeOff, landing, seconds)
                                            if wait then
                                                reach(next, cost, floor, { takeOff, landing, false, { seconds = seconds, wait = wait, launch = body.launch, speed = body.speed, gravity = body.gravity } })
                                            end
                                        end
                                    end
                                end
                            end
                        end
                    end
                    if os.clock() - clock > SLICE then
                        RunService.Heartbeat:Wait()
                        clock = os.clock()
                    end
                end
            end
            if os.clock() - clock > SLICE then
                RunService.Heartbeat:Wait()
                clock = os.clock()
            end
        end
    end
    return nil, "no way through (" .. opened .. " spots seen)", closest
end

-- Can the character walk straight from a to b? Every stud must have floor at the right height.
local function straight(map, a, b, pads)
    local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
    local steps = math.ceil(flat.Magnitude)
    if steps == 0 then
        return true
    end
    local side = flat.Unit:Cross(Vector3.yAxis) * 1.1
    for _, offset in ipairs({ Vector3.zero, side, -side }) do
        local y = a.Y
        for index = 1, steps do
            local at = a + flat * (index / steps) + offset
            local floor = stepTo(map, math.floor(at.X / CELL), math.floor(at.Z / CELL), y)
            if not floor or (floor.pad and not pads) then
                return false
            end
            y = floor.at.Y
        end
        if math.abs(y - b.Y) > STEP_UP then
            return false
        end
    end
    return true
end

-- Joins cells in a row to one leg.
local function shorten(map, path, pads)
    local out = { path[1] }
    local index = 1
    while index < #path do
        local last = index + 1
        if not path[last].jump then
            while path[last + 1] and not path[last + 1].jump and last - index < 40
                and straight(map, path[index].at, path[last + 1].at, pads) do
                last += 1
            end
        end
        if path[last].jump then
            table.insert(out, { at = path[last].jump, floor = path[index].floor, edge = true })
        end
        table.insert(out, path[last])
        index = last
    end
    return out
end

local function floorAt(map, position)
    local best, bestGap = nil, math.huge
    local ix, iz = math.floor(position.X / CELL), math.floor(position.Z / CELL)
    for dx = -2, 2 do
        for dz = -2, 2 do
            for _, floor in ipairs(column(map, ix + dx, iz + dz)) do
                local gap = (floor.at - position).Magnitude
                if gap < bestGap then
                    best, bestGap = floor, gap
                end
            end
        end
    end
    return best
end

-- How far a position is past the front of the start (negative: still in the ready area).
local function past(map, position)
    local half = math.abs(map.start.CFrame:VectorToObjectSpace(map.forward):Dot(map.start.Size)) / 2
    return (position - map.start.Position):Dot(map.forward) - half
end

-- from: plan on from a place on the course instead of from the start (after a respawn at a checkpoint)
function Course.plan(index, body, from)
    local model = Course.room(index)
    local map, why = nil, "the room is not loaded"
    if model then
        map, why = newMap(model)
    end
    if not map then
        return nil, why
    end

    local sources = {}
    local across = map.forward:Cross(Vector3.yAxis)
    local width = math.abs(map.start.CFrame:VectorToObjectSpace(across):Dot(map.start.Size)) / 2
    for offset = -width, width, CELL do
        for ahead = 1, 4, 1.5 do
            local at = map.start.Position + across * offset + map.forward * (ahead + map.start.Size:Dot(map.start.CFrame:VectorToObjectSpace(map.forward):Abs()) / 2)
            for _, floor in ipairs(column(map, math.floor(at.X / CELL), math.floor(at.Z / CELL))) do
                if past(map, floor.at) > 0.3 and inside(floor.at + Vector3.new(0, ROOT, 0) - map.forward * (past(map, floor.at) + 0.2), map.start) then
                    table.insert(sources, floor)
                end
            end
        end
    end
    if from then
        sources = { past(map, from) > 0 and floorAt(map, from) or nil }
    end
    if #sources == 0 then
        return nil, from and "not on the course" or "no floor behind the start"
    end

    local root = Vector3.new(0, ROOT, 0)
    local path, cost, closest = search(map, body, {
        sources = sources,
        aim = map.checkpoint.Position - root,
        allowed = function(at)
            return past(map, at) > 0
        end,
        done = function(floor)
            return inside(floor.at + root, map.checkpoint, -0.1)
        end,
    })
    if not path then
        return nil, cost, closest
    end
    local last, more = search(map, body, {
        sources = { path[#path].floor },
        aim = map.finish.Position - root,
        pads = true,
        limit = 600,
        done = function(floor)
            return inside(floor.at + root, map.finish, -0.5)
        end,
    })

    local route = shorten(map, path)
    if last then
        for number, step in ipairs(shorten(map, last, true)) do
            if number > 1 then
                table.insert(route, step)
            end
        end
    else
        -- the finish hangs in the air behind the last platform: leap into it
        local from = route[#route].at
        local at = map.finish.CFrame:PointToObjectSpace(from + root)
        local half = map.finish.Size / 2 - Vector3.new(2, 2, 2)
        local into = map.finish.CFrame * at:Max(-half):Min(half)
        more = (into - from).Magnitude / body.speed
        if more > 1.6 then
            return nil, "the finish cannot be reached"
        end
        table.insert(route, { at = Vector3.new(into.X, from.Y, into.Z), leap = true })
    end
    -- where a straight glide across a gap would touch a trap it is lifted, as little as possible
    for _, step in ipairs(route) do
        if step.jump then
            for _, ramp in ipairs({ 0.25, 0 }) do
                for _, height in ipairs({ 0, 1.5, 3, 4.5, 6, 8, 10 }) do
                    if not step.lift and glideIsFree(map, glide(step.jump, step.at, height, ramp)) then
                        step.lift, step.ramp = height, ramp
                    end
                end
            end
        end
    end
    route[#route].finish, route[#route].checkpoint = map.finish, map.checkpoint
    return {
        steps = route,
        seconds = cost + more,
        entry = route[1].at - map.forward * (past(map, route[1].at) + map.start.Size:Dot(map.start.CFrame:VectorToObjectSpace(map.forward):Abs()) + 2.5),
        columns = map.count,
    }
end

-- Is a position on the course (past the start)?
function Course.onCourse(index, position)
    local model = Course.room(index)
    local map = model and newMap(model)
    return map ~= nil and past(map, position) > 0.5
end

-- A walk inside the ready area.
function Course.approach(index, body, from, to, pads)
    local model = Course.room(index)
    local map = model and newMap(model)
    if not map then
        return nil, "the room is not loaded"
    end
    local a, b = floorAt(map, from), floorAt(map, to)
    if not (a and b) then
        return nil, "no floor there"
    end
    local path, why = search(map, body, {
        sources = { a },
        aim = b.at,
        pads = pads,
        done = function(floor)
            return floor == b
        end,
    })
    if not path then
        return nil, why
    end
    return { steps = shorten(map, path, pads) }
end

-- Walking --------------------------------------------------------------------------------------------

local function flat(vector)
    return Vector3.new(vector.X, 0, vector.Z)
end

-- Setting Jump alone is lost now and then: the game's own controls write it again every frame.
local function leap(humanoid)
    humanoid.Jump = true
    humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
end

-- alive(): false calls the walk off.
function Course.walk(route, alive)
    local character = Players.LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.RootPart
    if not root then
        return false, "no character"
    end
    local function going()
        return humanoid.Parent and root.Parent and humanoid.Health > 0 and (not alive or alive())
    end

    for number, step in ipairs(route.steps) do
        local before = route.steps[number - 1]
        local start = root.Position
        local target = step.at
        local distance = flat(target - start).Magnitude
        local limit = os.clock() + distance / math.max(humanoid.WalkSpeed, 1) * 1.8 + 1.2
        if step.leap then
            -- run on and jump at the end of the floor
            local ahead = flat(target - start).Magnitude > 0.1 and flat(target - start).Unit or Vector3.zero
            local cast = RaycastParams.new()
            cast.FilterDescendantsInstances = { character }
            cast.RespectCanCollide = true
            while going() and os.clock() < limit do
                humanoid:MoveTo(target + ahead * 6)
                if not workspace:Raycast(root.Position + ahead * 1.2, Vector3.new(0, -5, 0), cast) then
                    leap(humanoid)
                    break
                end
                RunService.Heartbeat:Wait()
            end
            target += ahead * 6
        end
        if step.jump and not step.fall and before then
            leap(humanoid)
            local wait = os.clock() + 0.3
            while going() and humanoid.FloorMaterial ~= Enum.Material.Air and os.clock() < wait do
                humanoid:MoveTo(target + (target - start).Unit)
                RunService.Heartbeat:Wait()
            end
        end
        local direction = distance > 0.1 and flat(target - start).Unit or Vector3.zero
        local close = step.jump and 1.4 or step.edge and 0.35 or 0.9
        -- MoveTo stops up to a stud short: aimed that much past a landing, further past the end of a walked leg
        local aim = target + direction * (step.jump and 0.9 or 2)
        local nudged = false
        local last = root.Position
        while true do
            if not going() then
                humanoid:MoveTo(root.Position)
                return false, "called off"
            end
            if step.finish and (inside(root.Position, step.finish) or flat(root.Position - last).Magnitude > 12) then
                return true
            end
            last = root.Position
            local left = flat(target - root.Position)
            local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
            if (left.Magnitude < close or left:Dot(direction) <= 0) and (grounded or not step.jump) then
                if math.abs(root.Position.Y - ROOT - target.Y) < 3 then
                    break
                end
            end
            if root.Position.Y - ROOT < target.Y - 6 and (not before or root.Position.Y - ROOT < before.at.Y - 6) then
                return false, "fell"
            end
            if os.clock() > limit then
                if nudged then
                    return false, "stuck"
                end
                nudged = true
                leap(humanoid)
                limit = os.clock() + 1.2
            end
            humanoid:MoveTo(aim)
            RunService.Heartbeat:Wait()
        end
    end
    humanoid:MoveTo(root.Position)
    return true
end

-- Flying -----------------------------------------------------------------------------------------------

-- The way of a route as points for the root part, `stand` studs above the floor.
local function trace(route, from, stand)
    local lift = Vector3.new(0, stand, 0)
    local points = { from }
    for _, step in ipairs(route.steps) do
        local arc = step.arc
        if step.jump and step.lift then
            local way = glide(step.jump, step.at, step.lift, step.ramp)
            for index = 1, #way - 1 do
                table.insert(points, way[index] + lift)
            end
        elseif step.jump and arc then -- no glide is free: the arc that was checked
            local way = flat(step.at - step.jump)
            local length = math.max(way.Magnitude, 0.01)
            table.insert(points, step.jump + lift)
            for index = 1, 9 do
                local t = arc.seconds * index / 10
                local along = math.clamp((t - arc.wait) * arc.speed / length, 0, 1)
                local y = step.jump.Y + arc.launch * t - arc.gravity * t * t / 2
                table.insert(points, Vector3.new(step.jump.X + way.X * along, math.max(y, math.min(step.jump.Y, step.at.Y)), step.jump.Z + way.Z * along) + lift)
            end
        end
        table.insert(points, step.at + lift)
    end
    return points
end

local function lengthOf(points)
    local length = 0
    for index = 2, #points do
        length += (points[index] - points[index - 1]).Magnitude
    end
    return length
end

-- Studs from the start to the finish.
function Course.length(route)
    return lengthOf(trace(route, route.steps[1].at + Vector3.new(0, ROOT, 0), ROOT))
end

function Course.fly(route, speed, atLeast, alive)
    local character = Players.LocalPlayer.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local root = humanoid and humanoid.RootPart
    if not root then
        return false, "no character"
    end
    local points = trace(route, root.Position, humanoid.HipHeight + root.Size.Y / 2)
    local finish, checkpoint = route.steps[#route.steps].finish, route.steps[#route.steps].checkpoint
    if atLeast and atLeast > 0 then
        speed = math.min(speed, Course.length(route) / atLeast)
    end
    local turn = humanoid.AutoRotate
    humanoid.AutoRotate = false
    -- a straight line may cut the corner of a ledge: nothing solid holds the character meanwhile
    local solid = {}
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") and part.CanCollide then
            table.insert(solid, part)
        end
    end
    local ghost = RunService.Stepped:Connect(function()
        for _, part in ipairs(solid) do
            part.CanCollide = false
        end
    end)
    local index, place, facing = 2, points[1], flat(root.CFrame.LookVector)
    local done, why = true, nil
    while index <= #points do
        local dt = RunService.Heartbeat:Wait()
        if not humanoid.Parent or not root.Parent or humanoid.Health <= 0 or (alive and not alive()) then
            done, why = false, "called off"
            break
        end
        if (root.Position - place).Magnitude > 14 then
            -- the game moved the character: at the finish that is its reward, anywhere else a trap or a respawn
            done, why = finish ~= nil and index >= #points - 1, "thrown off the way"
            break
        end
        if finish and inside(root.Position, finish) then
            break
        end
        local left = speed * math.min(dt, 0.1)
        if checkpoint and (checkpoint.Position - place).Magnitude < checkpoint.Size.Magnitude / 2 + 8 then
            -- the game only looks where the character stands each frame, and the checkpoint is 3 studs thick
            left = math.min(left, 1.4)
        end
        while left > 0 and index <= #points do
            local way = points[index] - place
            if way.Magnitude <= left then
                left -= way.Magnitude
                place = points[index]
                index += 1
            else
                place += way.Unit * left
                left = 0
            end
        end
        local ahead = points[math.min(index, #points)] - place
        if flat(ahead).Magnitude > 0.05 then
            facing = flat(ahead).Unit
        end
        root.CFrame = CFrame.lookAt(place, place + facing)
        -- plus what gravity takes away until the next frame
        root.AssemblyLinearVelocity = (ahead.Magnitude > 0.05 and ahead.Unit * speed or Vector3.zero) + Vector3.new(0, workspace.Gravity * dt / 2, 0)
        root.AssemblyAngularVelocity = Vector3.zero
    end
    if finish and done then
        -- the last point lies inside the finish: give the game a moment to see it
        local limit = os.clock() + 0.5
        while os.clock() < limit and inside(root.Position, finish) and (not alive or alive()) do
            RunService.Heartbeat:Wait()
        end
    end
    ghost:Disconnect()
    for _, part in ipairs(solid) do
        part.CanCollide = true
    end
    if humanoid.Parent then
        humanoid.AutoRotate = turn
        root.AssemblyLinearVelocity = Vector3.zero
    end
    return done, why
end

Course.parts = { newMap = newMap, column = column, stepTo = stepTo, fits = fits, search = search } -- for tests

return Course
