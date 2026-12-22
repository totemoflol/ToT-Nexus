--[[
    Game/Route.lua
    Obstacle-aware flight route for Tween movement.

    Tween moves the character with an AlignPosition and collisions off, so a
    straight line passes straight through walls, fences, machines and hills.
    Open space is fine; an obstacle in the way is not (the owner suspects
    server-side checks on moving through geometry). Route.plan(from, to)
    returns the waypoints to fly through instead:

      * direct   the straight line is free: { to }
      * over     the straight line is flown, and only where something is in
                 the way the path rises over it (a taut string CLEARANCE
                 studs above its tops) and comes back down to the line
      * around   where rising would be a big climb, a step beside the obstacle
                 and back to the line is taken instead, if that is shorter
    Every leg is checked with a character-sized Blockcast. When no such
    outline can be made (a goal walled in), or it comes out much longer than
    the straight line, the whole-trip planner is tried too (one arc over
    everything, or a detour by a point beside the first obstacle) and the
    shortest of them is flown.

    What counts as an obstacle: any collidable part (Terrain included) whose
    largest side is at least MIN_OBSTACLE_SIZE studs. The character, other
    players' characters and the game's moving effect folders are ignored.

    Cost: a free line is one Blockcast. A blocked one takes about one raycast
    per 3.3 studs of the trip (three probes per sample), a few more per
    candidate detour, spread over frames through options.yield. Results are
    cached for CACHE_SECONDS by rounded start and goal.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua); this module needs none

local Route = {}

local Players = game:GetService("Players")

-- Tunables ------------------------------------------------------------------
local BOX = Vector3.new(5, 4, 5) -- the swept shape (root height +-2 keeps the ground out of it)
local CLEARANCE = 5 -- root height above a surface it flies over (feet ~2 above it)
local SAMPLE_STEP = 10 -- studs between height samples along the line
local SIDE_PROBE = 3 -- studs either side of the line that are sampled too
local FREE_ZONE = 12 -- studs next to the start and goal that are not sampled
local MAX_SHAPECAST = 900 -- the engine refuses shapecasts longer than 1024
local MIN_OBSTACLE_SIZE = 3 -- largest side (studs) below which a part is ignored
local END_GRACE = 4.5 -- a hit this close to either end of a leg is the ground the end rests on
local MAX_CLIMB = 300 -- studs above the higher end a route may go
local MIN_PLAN_DISTANCE = 30 -- shorter trips are flown straight
local AROUND_OFFSETS = { 25, -25, 50, -50, 90, -90, 150, -150 }
local AROUND_WHEN_CLIMB_OVER = 25 -- try detours when over needs this much extra height
local REFINE_ROUNDS = 4
local CACHE_SECONDS = 600
local CACHE_LIMIT = 48
local SLICE_SECONDS = 0.004 -- planning work per frame before it yields
local OUTLINE_STEP = 4 -- studs between the heights of an outline
local OUTLINE_SLOPE = 1.5 -- studs up or down per stud along the line, onto and off an obstacle
local OUTLINE_ROUNDS = 16
local MERGE_GAP = 28 -- obstacles closer together than this are crossed in one go, without a dip
local SIDE_ROOM = 3.5 -- studs between the line and an obstacle's side when going round it
local SIDE_MAX = 90 -- a part reaching further sideways than this (ground, platforms) is not gone round
local SIDE_WHEN_CLIMB_OVER = 6 -- a step aside is tried where going over needs this much climb
local ARC_WHEN_LONGER = 1.12 -- an outline this much longer than the straight line is compared with the arcs

-- Folders whose contents move or are only effects.
local IGNORED_FOLDERS = { "Particles", "Collectibles", "Gadgets", "Stations", "Monsters", "NPCBees", "Bees", "Balloons" }

local cache = {} -- key -> { time, waypoints, info }
local cacheCount = 0

local function isObstacle(instance)
    if not instance or not instance:IsA("BasePart") then
        return false
    end
    if instance:IsA("Terrain") then
        return true
    end
    local size = instance.Size
    return math.max(size.X, size.Y, size.Z) >= MIN_OBSTACLE_SIZE
end

local function buildParams()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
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
    params.FilterDescendantsInstances = list
    return params
end

local cachedParams, cachedParamsAt = nil, 0
local function makeParams()
    local now = os.clock()
    if not cachedParams or now - cachedParamsAt > 2 then
        cachedParams, cachedParamsAt = buildParams(), now
    end
    return cachedParams
end

-- Work budget: yields now and then so planning never holds a frame.
local function makeBudget(yieldFn)
    local budget = { rays = 0, cancelled = false, sliceStart = os.clock() }
    function budget.tick()
        budget.rays += 1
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
        return not budget.cancelled
    end
    return budget
end

-- First obstacle between a and b for the character-sized box, or nil. A hit
-- next to an end of the leg is the ground that end rests on and is skipped;
-- freeStart / freeEnd = false turns that off for an end in mid-flight.
local function firstHit(a, b, params, budget, freeStart, freeEnd)
    local cur = a
    for _ = 1, 24 do
        local rem = b - cur
        local dist = rem.Magnitude
        if dist < 1 then
            return nil
        end
        local direction = rem.Unit
        local length = math.min(dist, MAX_SHAPECAST)
        budget.tick()
        local hit = workspace:Blockcast(CFrame.new(cur), BOX, direction * length, params)
        if not hit then
            if length >= dist then
                return nil
            end
            cur += direction * length
        elseif isObstacle(hit.Instance)
            and (freeStart == false or (hit.Position - a).Magnitude > END_GRACE)
            and (freeEnd == false or (hit.Position - b).Magnitude > END_GRACE) then
            return hit
        else
            cur = hit.Position + direction * 2 -- a small thing: step past it
        end
    end
    return nil
end

-- Height of the highest obstacle surface at (x, z) below yTop, or nil.
local function surfaceY(x, z, yTop, yBottom, params, budget)
    local origin = Vector3.new(x, yTop, z)
    local down = Vector3.new(0, yBottom - yTop, 0)
    for _ = 1, 6 do
        budget.tick()
        local hit = workspace:Raycast(origin, down, params)
        if not hit then
            return nil
        end
        if isObstacle(hit.Instance) then
            return hit.Position.Y
        end
        origin = Vector3.new(x, hit.Position.Y - 0.25, z) -- a small thing: look below it
        down = Vector3.new(0, yBottom - origin.Y, 0)
    end
    return nil
end

-- World-space top of a part and the span it covers along the route
-- (distances from `origin` along the unit vector `direction`): from the part's
-- eight corners, so a rotated or thin part is covered completely.
local function partBounds(part, origin, direction)
    local cf, size = part.CFrame, part.Size
    local top, low, high = -math.huge, math.huge, -math.huge
    for _, sx in ipairs({ -0.5, 0.5 }) do
        for _, sy in ipairs({ -0.5, 0.5 }) do
            for _, sz in ipairs({ -0.5, 0.5 }) do
                local corner = cf:PointToWorldSpace(Vector3.new(sx * size.X, sy * size.Y, sz * size.Z))
                top = math.max(top, corner.Y)
                local d = (corner - origin):Dot(direction)
                low, high = math.min(low, d), math.max(high, d)
            end
        end
    end
    return top, low, high
end

-- Upper convex hull of points {d, y} sorted by d: the taut string over them.
local function upperHull(points)
    table.sort(points, function(p, q)
        if p[1] == q[1] then
            return p[2] < q[2]
        end
        return p[1] < q[1]
    end)
    local hull = {}
    for _, point in ipairs(points) do
        while #hull >= 2 do
            local o, a = hull[#hull - 1], hull[#hull]
            local cross = (a[1] - o[1]) * (point[2] - o[2]) - (a[2] - o[2]) * (point[1] - o[1])
            if cross >= 0 then
                table.remove(hull) -- a is on or below the string o -> point
            else
                break
            end
        end
        hull[#hull + 1] = point
    end
    return hull
end

local function pathLength(from, waypoints)
    local total, previous = 0, from
    for _, point in ipairs(waypoints) do
        total += (point - previous).Magnitude
        previous = point
    end
    return total
end

-- Flight over everything between a and b (see the header). Returns the
-- waypoints (a excluded, b included) and the length, or nil.
local function overRoute(a, b, params, budget, trace)
    local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
    local total = flat.Magnitude
    if total < 1 then
        return { b }, (b - a).Magnitude
    end
    local direction = flat / total
    local side = Vector3.new(-direction.Z, 0, direction.X)
    local yTop = math.max(a.Y, b.Y) + MAX_CLIMB
    local yBottom = math.min(a.Y, b.Y) - 80
    local points = { { 0, a.Y }, { total, b.Y } }

    local function sample(d)
        if d <= FREE_ZONE or d >= total - FREE_ZONE then
            return
        end
        local x, z = a.X + direction.X * d, a.Z + direction.Z * d
        local top
        for _, offset in ipairs({ 0, SIDE_PROBE, -SIDE_PROBE }) do
            local y = surfaceY(x + side.X * offset, z + side.Z * offset, yTop, yBottom, params, budget)
            if y and (not top or y > top) then
                top = y
            end
        end
        if top then
            local needed = top + CLEARANCE
            local line = a.Y + (b.Y - a.Y) * d / total
            if needed > line then
                points[#points + 1] = { d, needed }
            end
        end
    end

    local steps = math.max(2, math.ceil(total / SAMPLE_STEP))
    for index = 1, steps - 1 do
        sample(total * index / steps)
        if budget.cancelled then
            return nil
        end
    end

    for _ = 1, REFINE_ROUNDS + 1 do
        local hull = upperHull(points)
        local waypoints, ceiling = {}, math.max(a.Y, b.Y) + MAX_CLIMB
        for index = 2, #hull do
            local d, y = hull[index][1], hull[index][2]
            if y > ceiling then
                if trace then trace(("ceiling: hull needs y=%d, limit %d"):format(y, ceiling)) end
                return nil -- too high to be worth it
            end
            waypoints[#waypoints + 1] = Vector3.new(a.X + direction.X * d, y, a.Z + direction.Z * d)
        end
        waypoints[#waypoints] = b -- the goal itself
        -- Check every leg; a hit adds the heights around it to the samples.
        local previous, blockedAt, blockedBy = a, nil, nil
        for _, waypoint in ipairs(waypoints) do
            local hit = firstHit(previous, waypoint, params, budget)
            if budget.cancelled then
                return nil
            end
            if hit then
                blockedAt, blockedBy = hit.Position, hit.Instance
                break
            end
            previous = waypoint
        end
        if not blockedAt then
            return waypoints, pathLength(a, waypoints)
        end
        if trace then trace(("leg blocked at (%d,%d,%d) by %s"):format(blockedAt.X, blockedAt.Y, blockedAt.Z, blockedBy:GetFullName())) end
        local hitDistance = (blockedAt - a):Dot(direction)
        local before = #points
        if blockedBy:IsA("Terrain") then
            for _, offset in ipairs({ -SAMPLE_STEP / 2, 0, SAMPLE_STEP / 2 }) do
                local d = hitDistance + offset
                local x, z = a.X + direction.X * d, a.Z + direction.Z * d
                local top = surfaceY(x, z, yTop, yBottom, params, budget)
                if top and d > 0 and d < total then
                    points[#points + 1] = { d, top + CLEARANCE }
                end
            end
        else
            -- Go over the whole part: its corners give the top and the span.
            local top, low, high = partBounds(blockedBy, a, direction)
            local height = top + CLEARANCE
            for _, d in ipairs({ low - 1.5, hitDistance, high + 1.5 }) do
                points[#points + 1] = { math.clamp(d, 0.5, total - 0.5), height }
            end
        end
        if #points == before then
            if trace then trace("no new height samples") end
            return nil -- nothing new to try
        end
    end
    return nil
end

-- Checks a path leg by leg; returns the first hit, or nil when it is clear.
local function pathHit(a, waypoints, params, budget)
    local previous = a
    for index, waypoint in ipairs(waypoints) do
        local hit = firstHit(previous, waypoint, params, budget, index == 1, index == #waypoints)
        if hit or budget.cancelled then
            return hit
        end
        previous = waypoint
    end
    return nil
end

-- The straight line with the obstacles outlined (see the header). Returns the
-- waypoints (a excluded, b included) and "over" or "around", or nil.
local function outlineRoute(a, b, params, budget, trace)
    local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
    local total = flat.Magnitude
    if total < 2 * OUTLINE_STEP then
        return nil
    end
    local direction = flat / total
    local side = Vector3.new(-direction.Z, 0, direction.X)
    local yTop = math.max(a.Y, b.Y) + MAX_CLIMB
    local down = Vector3.new(0, math.min(a.Y, b.Y) - 80 - yTop, 0)
    local count = math.max(2, math.ceil(total / OUTLINE_STEP))
    local step = total / count

    local function lineY(d)
        return a.Y + (b.Y - a.Y) * d / total
    end
    local function at(d, y, offset)
        offset = offset or 0
        return Vector3.new(a.X + direction.X * d + side.X * offset, y, a.Z + direction.Z * d + side.Z * offset)
    end

    local lift = {} -- [sample] studs the path must be above the straight line there
    for i = 0, count do
        lift[i] = 0
    end
    local function raise(i, y)
        local by = y - lineY(i * step)
        if i > 0 and i < count and by > lift[i] then
            lift[i] = by
            return true
        end
        return false
    end

    local only = RaycastParams.new()
    only.FilterType = Enum.RaycastFilterType.Include
    local blockers = {} -- { part, i }: what was in the way, and where

    -- Lifts the path over `part`, following its surface from the hit both ways.
    local function outline(part, d)
        only.FilterDescendantsInstances = { part }
        local centre = math.clamp(math.floor(d / step + 0.5), 1, count - 1)
        blockers[#blockers + 1] = { part = part, i = centre }
        local changed = false
        for _, way in ipairs({ 1, -1 }) do
            local i, misses = way == 1 and centre or centre - 1, 0
            while i > 0 and i < count and misses < 2 do
                local top
                for _, offset in ipairs({ 0, SIDE_PROBE, -SIDE_PROBE }) do
                    budget.tick()
                    local hit = workspace:Raycast(at(i * step, yTop, offset), down, only)
                    if hit and (not top or hit.Position.Y > top) then
                        top = hit.Position.Y
                    end
                end
                if top and top + CLEARANCE > lineY(i * step) then
                    misses = 0
                    changed = raise(i, top + CLEARANCE) or changed
                else
                    misses += 1
                end
                if budget.cancelled then
                    return false
                end
                i += way
            end
        end
        if not changed and not part:IsA("Terrain") then
            -- thinner than the sample step, or hit from the side: its own top, at the spot
            local top = partBounds(part, a, direction)
            for i = centre - 1, centre + 1 do
                changed = raise(i, top + CLEARANCE) or changed
            end
        end
        return changed
    end

    -- Waypoints for the lifted line. Where nothing is in the way it is the straight line; over
    -- each stretch that has to be lifted (with its ramps, and short gaps) it is the taut string
    -- over the heights: it touches the tops it has to and nothing else, so no stairs or dips.
    local function build()
        local high = {}
        for i = 0, count do -- the box is wider than one sample
            high[i] = math.max(lift[i], lift[math.max(i - 1, 0)], lift[math.min(i + 1, count)])
        end
        high[0], high[count] = 0, 0
        local runs = {} -- { from, to } samples, ramps included
        local i = 1
        while i < count do
            if high[i] > 0 then
                local first = i
                while i + 1 < count and high[i + 1] > 0 do
                    i += 1
                end
                local from = math.max(first - math.ceil(high[first] / (OUTLINE_SLOPE * step)), 0)
                local to = math.min(i + math.ceil(high[i] / (OUTLINE_SLOPE * step)), count)
                local previous = runs[#runs]
                if previous and (from - previous.to) * step <= MERGE_GAP then
                    previous.to = math.max(previous.to, to)
                else
                    runs[#runs + 1] = { from = from, to = to }
                end
            end
            i += 1
        end
        local waypoints = {}
        for _, run in ipairs(runs) do
            local points = {}
            for k = run.from, run.to do
                points[#points + 1] = { k * step, (k == run.from or k == run.to) and 0 or high[k] }
            end
            for index, point in ipairs(upperHull(points)) do
                if point[1] > 0.01 and (index > 1 or run.from > 0) then
                    waypoints[#waypoints + 1] = at(point[1], lineY(point[1]) + point[2])
                end
            end
        end
        if #waypoints > 0 and (waypoints[#waypoints] - b).Magnitude < step then
            waypoints[#waypoints] = b
        else
            waypoints[#waypoints + 1] = b
        end
        return waypoints, high
    end

    local path, heights
    for _ = 1, OUTLINE_ROUNDS do
        path, heights = build()
        local hit = pathHit(a, path, params, budget)
        if budget.cancelled then
            return nil
        end
        if not hit then
            break
        end
        if trace then
            trace(("outline: blocked at (%d,%d,%d) by %s"):format(hit.Position.X, hit.Position.Y, hit.Position.Z, hit.Instance:GetFullName()))
        end
        if not outline(hit.Instance, (hit.Position - a):Dot(direction)) then
            return nil
        end
        path = nil
    end
    if not path then
        return nil
    end
    for i = 1, count - 1 do
        if lineY(i * step) + heights[i] > yTop then
            return nil
        end
    end

    -- Where going over is a big climb, try going round that stretch and back to the line.
    local kind = "over"
    local i = 1
    while i < count do
        if heights[i] <= SIDE_WHEN_CLIMB_OVER then
            i += 1
        else
            local first = i
            while i < count and heights[i] > SIDE_WHEN_CLIMB_OVER do
                i += 1
            end
            local near, far, left, right = math.huge, -math.huge, math.huge, -math.huge
            for _, blocker in ipairs(blockers) do
                if blocker.i >= first - 3 and blocker.i <= i + 3 and not blocker.part:IsA("Terrain") then
                    local _, low, high = partBounds(blocker.part, a, direction)
                    local _, sideLow, sideHigh = partBounds(blocker.part, a, side)
                    if sideHigh - sideLow <= SIDE_MAX then -- the ground itself is not gone round
                        near, far = math.min(near, low), math.max(far, high)
                        left, right = math.min(left, sideLow), math.max(right, sideHigh)
                    end
                end
            end
            local offsets = {}
            for _, offset in ipairs({ left - SIDE_ROOM, right + SIDE_ROOM }) do
                if math.abs(offset) <= SIDE_MAX then
                    offsets[#offsets + 1] = offset
                end
            end
            table.sort(offsets, function(p, q)
                return math.abs(p) < math.abs(q)
            end)
            for _, offset in ipairs(offsets) do
                local leave = math.clamp(near - math.abs(offset) - 2, 0, total)
                local back = math.clamp(far + math.abs(offset) + 2, 0, total)
                local around, placed = {}, false
                local function detour()
                    if not placed then
                        placed = true
                        around[#around + 1] = at(leave, lineY(leave))
                        local q1, q2 = math.clamp(near - 3, 0, total), math.clamp(far + 3, 0, total)
                        around[#around + 1] = at(q1, lineY(q1), offset)
                        around[#around + 1] = at(q2, lineY(q2), offset)
                        around[#around + 1] = at(back, lineY(back))
                    end
                end
                for _, waypoint in ipairs(path) do
                    local d = (waypoint - a):Dot(direction)
                    if d < leave then
                        around[#around + 1] = waypoint
                    elseif d > back or waypoint == b then
                        detour()
                        around[#around + 1] = waypoint
                    end
                end
                if pathLength(a, around) < pathLength(a, path) and not pathHit(a, around, params, budget) and not budget.cancelled then
                    path, kind = around, "around"
                    break
                end
            end
        end
    end
    return path, kind
end

local function roundedKey(from, to)
    local function r(v)
        return math.floor(v / 8 + 0.5)
    end
    return ("%d,%d,%d>%d,%d,%d"):format(r(from.X), r(from.Y), r(from.Z), r(to.X), r(to.Y), r(to.Z))
end

local function store(key, waypoints, info)
    if cacheCount >= CACHE_LIMIT then
        table.clear(cache)
        cacheCount = 0
    end
    cache[key] = { time = os.clock(), waypoints = waypoints, info = info }
    cacheCount += 1
end

--[[
    Route.plan(from, to, options)
    options.yield   function called now and then; return false to abort
    Returns waypoints (Vector3 list, `from` excluded, `to` last) and an info
    table { kind = "direct" | "over" | "around", length, direct, hit }, or
    nil and a reason when no route was found (the caller flies straight).
]]
function Route.plan(from, to, options)
    options = options or {}
    local straight = (to - from).Magnitude
    if straight < MIN_PLAN_DISTANCE then
        return { to }, { kind = "direct", length = straight, direct = straight }
    end
    local params = makeParams()
    local budget = makeBudget(options.yield)
    local hit = firstHit(from, to, params, budget)
    if budget.cancelled then
        return nil, "cancelled"
    end
    if not hit then
        return { to }, { kind = "direct", length = straight, direct = straight }
    end

    local key = roundedKey(from, to)
    local cached = cache[key]
    if cached and os.clock() - cached.time < CACHE_SECONDS then
        return table.clone(cached.waypoints), cached.info
    end

    local outlined, outlinedKind = outlineRoute(from, to, params, budget, options.trace)
    if budget.cancelled then
        return nil, "cancelled"
    end
    local outlinedLength = outlined and pathLength(from, outlined)
    if outlined and outlinedLength <= straight * ARC_WHEN_LONGER then
        local info = { kind = outlinedKind, length = outlinedLength, direct = straight, hit = hit.Instance:GetFullName() }
        store(key, table.clone(outlined), info)
        return outlined, info
    end
    if options.trace then
        options.trace(outlined and "outline is long, comparing the arcs" or "no outline, trying the whole-trip planner")
    end

    local best, bestLength = overRoute(from, to, params, budget, options.trace)
    local kind = "over"
    if budget.cancelled then
        return nil, "cancelled"
    end
    local climb = math.huge
    if best then
        climb = 0
        for _, waypoint in ipairs(best) do
            climb = math.max(climb, waypoint.Y - math.max(from.Y, to.Y))
        end
    end
    if climb > AROUND_WHEN_CLIMB_OVER then
        local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
        if flat.Magnitude > 1 then
            local direction = flat.Unit
            local side = Vector3.new(-direction.Z, 0, direction.X)
            local lineY = from.Y + (to.Y - from.Y) * math.clamp((hit.Position - from):Dot(direction) / flat.Magnitude, 0, 1)
            for _, offset in ipairs(AROUND_OFFSETS) do
                local x, z = hit.Position.X + side.X * offset, hit.Position.Z + side.Z * offset
                local ground = surfaceY(x, z, lineY + 40, lineY - 120, params, budget)
                if budget.cancelled then
                    return nil, "cancelled"
                end
                if ground then
                    local via = Vector3.new(x, ground + 4, z)
                    local first = overRoute(from, via, params, budget)
                    local second = first and overRoute(via, to, params, budget)
                    if budget.cancelled then
                        return nil, "cancelled"
                    end
                    if first and second then
                        local combined = table.clone(first)
                        for _, waypoint in ipairs(second) do
                            combined[#combined + 1] = waypoint
                        end
                        local length = pathLength(from, combined)
                        if not bestLength or length < bestLength then
                            best, bestLength, kind = combined, length, "around"
                        end
                    end
                end
            end
        end
    end
    if outlined and (not bestLength or outlinedLength <= bestLength) then
        best, bestLength, kind = outlined, outlinedLength, outlinedKind
    end
    if not best then
        return nil, "no route"
    end
    local info = { kind = kind, length = bestLength, direct = straight, hit = hit.Instance:GetFullName() }
    store(key, table.clone(best), info)
    return best, info
end

function Route.clearCache()
    table.clear(cache)
    cacheCount = 0
end

return Route
