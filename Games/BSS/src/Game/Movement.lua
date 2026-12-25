--[[
    Game/Movement.lua
    Moves the character. Two modes, like Atlas's `vars.movement`:

      Tween  moves the character the way Atlas does (readable Atlas handlers
             17, 186 and 271): an AlignPosition + AlignOrientation on the
             HumanoidRootPart's RootAttachment (OneAttachment,
             Responsiveness 200, unlimited force, MaxVelocity =
             vars.tweenspeed * 10 studs/s, tweenspeed clamped to 1-12
             unless _G.unlocktween), the Humanoid in the Physics state and
             collisions off while moving (Atlas "tweennoclip"), Freefall
             once within 4 studs. It is physics-driven, so it speeds up and
             settles like Atlas's instead of sliding at a fixed rate.
             Route (handler 186): when the straight line to the target
             passes through workspace.Cave, Atlas first goes to Mountain
             Top Field (25+ bees; its FlowerZones part 148 studs lower) or
             above Spider Field (60 studs higher), then to the target.
             Checked live: from the hive no field's straight line crosses
             the Cave, and Pineapple Patch sends you back because of the
             10 Bee Gate, not the route.
      Walk   uses Humanoid:MoveTo at the target's spot on the
             character's own height, re-issued every 2 s (Roblox drops
             MoveTo after 8 s) or at once when the character stops short,
             and jumps when stuck. With options.flow it does not stop on the
             target: it runs through it at full speed and goes on that way
             until the next order (Autofarm, from token to token).

    Only one movement runs at a time; starting a new one or calling
    Movement.stop() cancels the current one.

    Result log: every trip of REPORT_DISTANCE studs or more (or with
    options.label) logs one line, "[Tween OK]" on arrival or
    "[Tween FAIL] <reason>" otherwise, and Movement.lastResult keeps the
    details. A jump of SENT_BACK_JUMP studs or more away from the target in
    one frame means the game teleported the character back (checked live:
    a bee-gated zone such as the 10 Bee Gate's Pineapple Patch does this
    when the hive has too few bees); the tween stops there instead of
    flying until its timeout. The spot is remembered with the bee count:
    until the hive has more bees, a new tween to within BLOCKED_RADIUS
    studs of it fails at once ("zone locked") instead of flying there to be
    sent back again.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Pace = require("Core/Pace")
local Config = require("Configuration/ConfigManager")
local Player = require("Game/Player")
local Hive = require("Game/Hive")
local Route = require("Game/Route")
local WalkPath = require("Game/WalkPath")
local Input = require("Game/Input")
local RecordedRoutes = require("Game/RecordedRoutes")
local BakedRoutes = require("Game/BakedRoutes")
local Glide = require("Game/Glide")
local Logger = require("Core/Logger")
local Util = require("Core/Util")

local Movement = {}

local generation = 0
local flowing = nil -- the generation of the last flowing walk (options.flow) while its order may still stand
local noclipConnection = nil
local savedCollisions = Util.instanceMap()
local noclipParts = {}
local noclipCleanup = nil -- disconnects the DescendantAdded watcher
-- { target = Vector3, bees = number }: targets the game sent us back from.
local blockedTargets = {}

local ARRIVE_DISTANCE = 4 -- [Atlas] handler 17: Freefall within 4 studs
-- One-frame jump (studs) on top of the normal travel that counts as being
-- teleported back by the game. Normal travel is at most speed * dt.
local SENT_BACK_JUMP = 30
-- Trips at least this long (studs) log a [Tween OK] / [Tween FAIL] line.
local REPORT_DISTANCE = 60
-- Targets this close (studs) to one the game sent us back from count as
-- the same locked zone.
local BLOCKED_RADIUS = 40

Movement.lastResult = nil
-- The last trip that says something about the place it went to: 60+ studs, or one the game refused.
-- Short hops and cancelled trips are left out. Features/Runner.lua reads it after a job's run.
Movement.lastTrip = nil

local function humanoidState(state)
    local humanoid = Player.humanoid()
    if humanoid then
        pcall(function()
            humanoid:ChangeState(state)
        end)
    end
end

local function clearMovers(root)
    if not root then
        return
    end
    for _, child in ipairs(root:GetChildren()) do
        if child:IsA("AlignPosition") or child:IsA("AlignOrientation") then
            child:Destroy()
        end
    end
end

local function collectParts(character)
    table.clear(noclipParts)
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") then
            table.insert(noclipParts, part)
        end
    end
end

-- Collisions off for the character's parts every physics step while a
-- tween runs. The part list is collected once and refreshed only when the
-- character changes or a part is added (an accessory, a tool).
local function setNoclip(enabled)
    if enabled then
        if noclipConnection then
            return
        end
        local character = nil
        local dirty = true
        local addedConnection = nil
        noclipConnection = Services.RunService.Stepped:Connect(function()
            local current = Player.character()
            if not current then
                return
            end
            if current ~= character then
                character = current
                dirty = true
                if addedConnection then
                    addedConnection:Disconnect()
                end
                addedConnection = current.DescendantAdded:Connect(function(child)
                    if child:IsA("BasePart") then
                        dirty = true
                    end
                end)
            end
            if dirty then
                dirty = false
                collectParts(current)
            end
            for _, part in ipairs(noclipParts) do
                if part.CanCollide then
                    if savedCollisions[part] == nil then
                        savedCollisions[part] = true
                    end
                    part.CanCollide = false
                end
            end
        end)
        noclipCleanup = function()
            if addedConnection then
                addedConnection:Disconnect()
                addedConnection = nil
            end
        end
    elseif noclipConnection then
        noclipConnection:Disconnect()
        noclipConnection = nil
        if noclipCleanup then
            noclipCleanup()
            noclipCleanup = nil
        end
        for part in pairs(savedCollisions) do
            if part.Parent then
                part.CanCollide = true
            end
        end
        table.clear(savedCollisions)
        table.clear(noclipParts)
    end
end

-- Drops the humanoid's walk order. A MoveTo stays set for up to 8 s: after a flight the
-- character walked back towards the token it had been walking to (into fences, then the
-- flight was repeated). Seen live on the way to the hive.
local function haltWalk()
    local humanoid = Player.humanoid()
    local root = Player.root()
    if humanoid and root then
        pcall(function()
            humanoid:MoveTo(root.Position)
        end)
    end
end

-- [Atlas] handler 271 (stop): remove the movers, collisions back on, Freefall.
local function clearTween()
    local hadMovers = noclipConnection ~= nil
    clearMovers(Player.root())
    setNoclip(false)
    if hadMovers then
        humanoidState(Enum.HumanoidStateType.Freefall)
        haltWalk()
    end
end

function Movement.stop()
    generation += 1
    clearTween()
    local humanoid = Player.humanoid()
    local root = Player.root()
    if humanoid and root then
        pcall(function()
            humanoid:MoveTo(root.Position)
        end)
    end
end

function Movement.isCurrent(token)
    return token == generation
end

-- [Atlas] handler 186: vars.tweenspeed is clamped to 1-12 (unless
-- _G.unlocktween is true) and the speed is tweenspeed * 10 studs/s.
function Movement.tweenSpeed()
    local setting = tonumber(Config.get("vars.tweenspeed")) or 8
    local okGlobals, globals = pcall(function()
        return _G
    end)
    local unlocked = okGlobals and type(globals) == "table" and rawget(globals, "unlocktween") == true
    setting = unlocked and math.max(setting, 1) or math.clamp(setting, 1, 12)
    return setting * 10
end

local function distance(a, b)
    return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

-- [Atlas] handler 186: the waypoint to use first when the straight line
-- from `from` to `to` passes through workspace.Cave, else nil.
function Movement.caveWaypoint(from, to)
    local cave = workspace:FindFirstChild("Cave")
    local zones = workspace:FindFirstChild("FlowerZones")
    if not cave or not zones then
        return nil
    end
    local ok, hit = pcall(function()
        local params = RaycastParams.new()
        params.FilterDescendantsInstances = { cave }
        params.FilterType = Enum.RaycastFilterType.Include
        return workspace:Raycast(from, to - from, params)
    end)
    if not ok or not hit then
        return nil
    end
    local bees = Hive.beeCount()
    local zone = zones:FindFirstChild(bees >= 25 and "Mountain Top Field" or "Spider Field")
    if not zone then
        return nil
    end
    return zone.Position + Vector3.new(0, bees >= 25 and -148 or 60, 0)
end

-- Puts the movers on the root part and takes the walk order and collisions off.
-- Returns the AlignPosition, or nil without a character.
local function startMovers(speed, position)
    local root = Player.root()
    if not root then
        return nil
    end
    clearMovers(root)
    haltWalk()
    local attachment = root:FindFirstChild("RootAttachment")
    if not attachment then
        attachment = Instance.new("Attachment")
        attachment.Name = "RootAttachment"
        attachment.Parent = root
    end
    humanoidState(Enum.HumanoidStateType.Freefall)
    local align = Instance.new("AlignPosition")
    align.Name = "AtlasXMove"
    align.Mode = Enum.PositionAlignmentMode.OneAttachment
    align.Attachment0 = attachment
    align.Responsiveness = 200
    align.MaxForce = math.huge
    align.MaxVelocity = speed
    align.Position = position or root.Position
    align.Parent = root
    local orientation = Instance.new("AlignOrientation")
    orientation.Name = "AtlasXFacing"
    orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
    orientation.Attachment0 = attachment
    orientation.RigidityEnabled = true
    orientation.CFrame = root.CFrame - root.CFrame.Position -- keep facing
    orientation.Parent = root
    setNoclip(true)
    humanoidState(Enum.HumanoidStateType.Physics)
    return align
end

-- Why a flight has to end now, or nil.
local function flightStop(token, options, align)
    if not Movement.isCurrent(token) then
        return "cancelled"
    end
    if not Player.alive() then
        return "character died"
    end
    if options.shouldContinue and not options.shouldContinue() then
        return "cancelled"
    end
    if not Player.root() or not align.Parent then
        return "mover removed"
    end
    return nil
end

-- A flight goes on for as long as it gets anywhere: a slow client needs longer for the same way. Returns
-- a function that is asked every frame with the studs still to go; false: nothing happened for too long.
local GIVE_UP, SETTLE = 5, 1 -- s (Core/Pace) without getting nearer: on the way, and beside the target

local function patience()
    local best, since = math.huge, Pace.clock()
    return function(remaining)
        local now = Pace.clock()
        if remaining < best - (remaining > ARRIVE_DISTANCE and 1.5 or 0.2) then
            best, since = remaining, now
        end
        return now - since <= (remaining > ARRIVE_DISTANCE and GIVE_UP or SETTLE)
    end
end

local function landFlight(target, options)
    clearTween()
    local root = Player.root()
    if root ~= nil and distance(root.Position, target) <= (options.tolerance or 6) then
        return true
    end
    return false, "timed out"
end

-- One straight AlignPosition move (Atlas handler 17 / 186).
-- Returns ok, reason, extra (extra: where the game sent the character).
local function glide(token, target, options, speed)
    local align = startMovers(speed, target)
    if not align then
        return false, "no character"
    end
    local root = Player.root()
    local goingOn = patience()
    local settled = false
    local lastPosition = root.Position
    local lastRemaining = (lastPosition - target).Magnitude
    local lastTime = os.clock()
    while goingOn(lastRemaining) do
        align.MaxVelocity = speed * Pace.slowness() -- so many studs in real seconds, also at 5 frames a second
        local why = flightStop(token, options, align)
        if why then
            clearTween()
            return false, why
        end
        local position = Player.root().Position
        local remaining = (position - target).Magnitude
        local now = os.clock()
        local jump = (position - lastPosition).Magnitude
        if jump >= SENT_BACK_JUMP + speed * (now - lastTime) and remaining > lastRemaining then
            clearTween()
            return false, "sent back by the game", position
        end
        lastPosition, lastRemaining, lastTime = position, remaining, now
        if remaining <= ARRIVE_DISTANCE then
            if not settled then
                settled = true
                humanoidState(Enum.HumanoidStateType.Freefall) -- [Atlas] within 4 studs
            end
            if remaining <= 1 or options.keepMoving then
                break
            end
        end
        task.wait()
    end
    return landFlight(target, options)
end

--[[
    One flight along a whole route (Game/Route.lua), without stopping at its
    points: the AlignPosition's target runs along the path at the tween speed
    just ahead of the character, so corners are rounded by about half that lead
    and the speed stays even. Flying point by point slowed down and restarted
    the movers at every waypoint (choppy, and it cut corners into the obstacle).
]]
local LEAD_MIN = 1.5 -- studs the target is always ahead of the character
local LEAD_SECONDS = 0.05 -- ...and at most this much flying time ahead
local LEAD_FRAMES = 1.6 -- on a slow client: as far as it flies in this many frames, else it would wait there for the next one
local SLOW_FRAME = 1 / 25 -- s

local function followPath(token, points, options, speed)
    local root = Player.root()
    if not root then
        return false, "no character"
    end
    local path, at = { root.Position }, { 0 } -- points and the distance along the path to each
    for _, point in ipairs(points) do
        local length = (point - path[#path]).Magnitude
        if length > 0.05 then
            table.insert(at, at[#at] + length)
            table.insert(path, point)
        end
    end
    local target = points[#points]
    if #path < 3 then
        return glide(token, target, options, speed)
    end
    local total = at[#at]
    local function pointAt(s, from)
        local i = from
        while i < #path - 1 and at[i + 1] < s do
            i += 1
        end
        local span = at[i + 1] - at[i]
        return path[i]:Lerp(path[i + 1], math.clamp((s - at[i]) / span, 0, 1))
    end

    local align = startMovers(speed)
    if not align then
        return false, "no character"
    end
    local segment, progress, carrot = 1, 0, 0
    local goingOn = patience()
    local settled = false
    local lastPosition = root.Position
    local lastTime = os.clock()
    while goingOn(math.max(total - progress, (lastPosition - target).Magnitude)) do
        align.MaxVelocity = speed * Pace.slowness()
        local why = flightStop(token, options, align)
        if why then
            clearTween()
            return false, why
        end
        local position = Player.root().Position
        local now = os.clock()
        local dt = now - lastTime
        if (position - lastPosition).Magnitude >= SENT_BACK_JUMP + speed * 1.25 * dt then
            clearTween()
            return false, "sent back by the game", position
        end
        lastPosition, lastTime = position, now
        -- how far along the path the character is (never backwards)
        local bestDistance, bestAt, bestSegment = math.huge, progress, segment
        for i = segment, math.min(segment + 3, #path - 1) do
            local a, b = path[i], path[i + 1]
            local ab = b - a
            local t = math.clamp((position - a):Dot(ab) / ab:Dot(ab), 0, 1)
            local d = (a + ab * t - position).Magnitude
            if d < bestDistance - 0.01 then
                bestDistance, bestAt, bestSegment = d, at[i] + (at[i + 1] - at[i]) * t, i
            end
        end
        if bestAt > progress then
            progress, segment = bestAt, bestSegment
        end
        local slow = Pace.frame() > SLOW_FRAME and speed * Pace.frame() * LEAD_FRAMES or 0
        carrot = math.min(total, math.max(carrot + speed * dt, progress + math.max(LEAD_MIN, slow)), progress + math.max(3, speed * LEAD_SECONDS, slow))
        align.Position = pointAt(carrot, segment)
        local remaining = (position - target).Magnitude
        if carrot >= total and remaining <= ARRIVE_DISTANCE then
            if not settled then
                settled = true
                humanoidState(Enum.HumanoidStateType.Freefall) -- [Atlas] within 4 studs
            end
            if remaining <= 1 or options.keepMoving then
                break
            end
        end
        task.wait()
    end
    return landFlight(target, options)
end

-- Obstacle-aware flight (Game/Route.lua): open space is flown straight, an
-- obstacle in the way is flown over or around. Returns the waypoints to fly
-- through (target last), or nil to fly straight (switched off, no route, an
-- error). Always on; options.avoid == false skips it.
local function avoidRoute(token, from, target, options)
    if options.avoid == false then
        return nil
    end
    local ok, waypoints, info = pcall(Route.plan, from, target, {
        yield = function()
            task.wait()
            return Movement.isCurrent(token) and (not options.shouldContinue or options.shouldContinue())
        end,
    })
    if not ok then
        Logger.warn("Tween route failed: " .. tostring(waypoints))
        return nil
    end
    if not waypoints then
        if info ~= "cancelled" then
            Logger.debug("Tween route: " .. tostring(info) .. ", flying straight")
        end
        return nil
    end
    if info.kind ~= "direct" then
        Logger.info(("Tween route: %s, %d waypoints, %d studs (straight %d), around %s"):format(
            info.kind, #waypoints, info.length, info.direct, tostring(info.hit)))
    end
    return waypoints
end

--[[
    The hives cannot be crossed to the north-west: a flight that starts over or inside the hive row
    and heads for the Coconut Field is sent back by the game to (-114, 5, 272) (seen 8 times out of 8
    from the hive slot at x -3; from beside the Red Cannon the same flight arrived every time). The way
    the owner knows is: fly to the Red Cannon first, then on to the Coconut Field. Returns the spot to
    fly to first (the Red Cannon's platform), or nil when the trip needs no detour.
]]
local HIVE_AREA = { minX = -215, maxX = 30, minZ = 285, maxZ = 395 } -- the hive row (z 331) and what stands over it
local COCONUT_MARGIN = 80 -- studs round the Coconut Field that count as "going there"

function Movement.hiveWaypoint(from, target)
    if from.X < HIVE_AREA.minX or from.X > HIVE_AREA.maxX or from.Z < HIVE_AREA.minZ or from.Z > HIVE_AREA.maxZ then
        return nil
    end
    local zones = workspace:FindFirstChild("FlowerZones")
    local field = zones and zones:FindFirstChild("Coconut Field")
    if not field then
        return nil
    end
    local offset = field.CFrame:PointToObjectSpace(target)
    if math.abs(offset.X) > field.Size.X / 2 + COCONUT_MARGIN or math.abs(offset.Z) > field.Size.Z / 2 + COCONUT_MARGIN then
        return nil
    end
    local toys = workspace:FindFirstChild("Toys")
    local cannon = toys and toys:FindFirstChild("Red Cannon")
    local platform = cannon and cannon:FindFirstChild("Platform")
    if not (platform and platform:IsA("BasePart")) then
        return nil
    end
    return platform.Position + Vector3.new(0, 3, 0)
end

local function tweenTo(token, target, options)
    local root = Player.root()
    if not root then
        return false, "no character"
    end
    local speed = tonumber(options.speed) or Movement.tweenSpeed() -- studs/s
    if not options.direct then
        local waypoint = Movement.caveWaypoint(root.Position, target)
        if waypoint then
            local ok, reason, extra = glide(token, waypoint, { shouldContinue = options.shouldContinue, tolerance = 12, keepMoving = true }, speed)
            if not ok and (reason ~= "timed out") then
                return false, reason .. " (cave waypoint)", extra
            end
        end
    end
    root = Player.root()
    if not root then
        return false, "no character"
    end
    if not options.direct then
        local via = Movement.hiveWaypoint(root.Position, target)
        if via then
            Logger.info("Tween: by the Red Cannon first (the hives cannot be crossed to the Coconut Field)")
            local ok, reason, extra = glide(token, via, { shouldContinue = options.shouldContinue, tolerance = 8 }, speed)
            if not ok and reason ~= "timed out" then
                return false, reason .. " (red cannon waypoint)", extra
            end
            root = Player.root()
            if not root then
                return false, "no character"
            end
        end
    end
    local points = avoidRoute(token, root.Position, target, options)
    if not Movement.isCurrent(token) then
        return false, "cancelled"
    end
    if points and #points > 1 then
        return followPath(token, points, options, speed)
    end
    return glide(token, target, options, speed)
end

local STOPPED_SPEED = 2 -- studs/s: below this the humanoid has stopped
local REISSUE_WHEN_STOPPED = 0.15 -- seconds before a stopped walk is sent again

local function formatPosition(position)
    return ("(%d, %d, %d)"):format(position.X, position.Y, position.Z)
end

-- Stuck handling inside one leg: a stall of STUCK_CHECK seconds with less than
-- STUCK_PROGRESS studs gained is an attempt (1: jump, 2: step sideways, 3: give
-- up so the caller can plan around the spot).
local STUCK_CHECK = 0.8
local STUCK_PROGRESS = 1.2
local MAX_REPLANS = 3
local PLAN_MIN_DISTANCE = 30 -- shorter walks are not planned
local ARRIVE_HEIGHT = 25 -- a planned walk has arrived only when within this height of the goal too
local SENT_BACK_WALK = 40 -- one-frame jump (studs) that means the game sent us back
local GLIDE_MIN_DISTANCE = 60 -- shorter walks are not checked for a glide down

-- Walks to one point. Returns true, or false and a reason ("stuck",
-- "timed out", "cancelled", "no character", "sent back by the game" + where).
local function walkLeg(token, target, options, tolerance, deadline, verticalLimit)
    local humanoid = Player.humanoid()
    local root = Player.root()
    if not humanoid or not root then
        return false, "no character"
    end
    local lastIssue = 0
    local lastCheck = Pace.clock()
    local lastDistance = distance(root.Position, target)
    local lastPosition = root.Position
    local startY = root.Position.Y
    local attempts = 0

    while Pace.clock() < deadline do
        if not Movement.isCurrent(token) or not Player.alive() then
            return false, "cancelled"
        end
        if options.shouldContinue and not options.shouldContinue() then
            return false, "cancelled"
        end
        root = Player.root()
        humanoid = Player.humanoid()
        if not root or not humanoid then
            return false, "no character"
        end
        local position = root.Position
        if (position - lastPosition).Magnitude >= SENT_BACK_WALK then
            return false, "sent back by the game", position
        end
        lastPosition = position
        -- Fell off a ramp or ledge on a leg that was not meant to go down.
        if startY - position.Y > 7 and target.Y > startY - 4 then
            return false, "stuck", position
        end
        local remaining = distance(position, target)
        if remaining <= tolerance and (not verticalLimit or math.abs(position.Y - target.Y) <= verticalLimit) then
            return true
        end
        -- MoveTo aims at the target's spot at the character's own height:
        -- with a floating target (a token, a bubble) the humanoid treats a
        -- point a few studs short as reached and stops there. When it has
        -- stopped short anyway, the order is sent again at once instead of
        -- waiting for the 2 s refresh (Roblox drops MoveTo after 8 s).
        local stopped = root.AssemblyLinearVelocity.Magnitude < STOPPED_SPEED
        local refresh = Pace.clock() - lastIssue > 2 or (stopped and Pace.clock() - lastIssue > REISSUE_WHEN_STOPPED)
        if refresh then
            humanoid:MoveTo(Vector3.new(target.X, position.Y, target.Z))
            lastIssue = Pace.clock()
        end
        if Pace.clock() - lastCheck > STUCK_CHECK then
            local gained = lastDistance - remaining
            if gained < STUCK_PROGRESS then
                attempts += 1
                if attempts == 1 then
                    humanoid.Jump = true
                    humanoid:MoveTo(Vector3.new(target.X, position.Y, target.Z))
                elseif attempts == 2 then
                    local toward = Vector3.new(target.X - position.X, 0, target.Z - position.Z)
                    if toward.Magnitude > 0.1 then
                        local side = Vector3.new(-toward.Unit.Z, 0, toward.Unit.X)
                        humanoid:MoveTo(position + side * 6 * (token % 2 == 0 and 1 or -1))
                        lastIssue = Pace.clock()
                    end
                else
                    return false, "stuck", position
                end
            elseif gained > STUCK_PROGRESS * 2 then
                attempts = 0
            end
            lastDistance = remaining
            lastCheck = Pace.clock()
        end
        task.wait(0.05)
    end
    return false, "timed out"
end

--[[
    options.flow: one leg of a run that goes on. The humanoid brakes on the point it is sent to, and from 70
    studs a second to a stop and back costs a fifth of a second; from token to token that was a third of the way
    (measured in the game: 43 of 70 studs a second). So it is sent RUN_OUT studs past the target, and the leg is
    over in the frame the target comes within `tolerance`, or was passed that close since the frame before. The
    walk order stays: the caller gives the next one at once, or calls Movement.rest().
    options.bounds(point) keeps the point it runs out to on the ground it belongs to.
]]
local RUN_OUT = 12
local ORDER_ANGLE = math.cos(math.rad(3)) -- a new order when the way there has turned by more than this
local ORDER_EVERY = 1 -- ...and at least this often (s)

-- Studs between `point` and the way from `a` to `b` (seen from above).
local function besideWay(a, b, point)
    local wayX, wayZ = b.X - a.X, b.Z - a.Z
    local toX, toZ = point.X - a.X, point.Z - a.Z
    local length = wayX * wayX + wayZ * wayZ
    local share = length > 0 and math.clamp((toX * wayX + toZ * wayZ) / length, 0, 1) or 0
    local x, z = toX - wayX * share, toZ - wayZ * share
    return math.sqrt(x * x + z * z)
end

local function flowLeg(token, target, options, tolerance, deadline)
    local root = Player.root()
    if not root then
        return false, "no character"
    end
    local before, startY = root.Position, root.Position.Y
    local orderedAt, orderX, orderZ = -math.huge, 0, 0
    local lastCheck, lastDistance = Pace.clock(), distance(before, target)
    local attempts = 0
    while Pace.clock() < deadline do
        if not Movement.isCurrent(token) or not Player.alive() then
            return false, "cancelled"
        end
        root = Player.root()
        local humanoid = Player.humanoid()
        if not root or not humanoid then
            return false, "no character"
        end
        local position = root.Position
        if (position - before).Magnitude >= SENT_BACK_WALK then
            return false, "sent back by the game", position
        end
        if besideWay(before, position, target) <= tolerance then
            return true
        end
        before = position
        if options.shouldContinue and not options.shouldContinue() then
            return false, "cancelled"
        end
        if startY - position.Y > 7 and target.Y > startY - 4 then
            return false, "stuck", position -- fell off something
        end
        local now = Pace.clock()
        local dx, dz = target.X - position.X, target.Z - position.Z
        local remaining = math.max(math.sqrt(dx * dx + dz * dz), 0.01)
        dx, dz = dx / remaining, dz / remaining
        if now - lastCheck > STUCK_CHECK then
            if lastDistance - remaining < STUCK_PROGRESS then
                attempts += 1
                if attempts == 1 then
                    humanoid.Jump = true
                elseif attempts == 2 then
                    local side = token % 2 == 0 and 6 or -6
                    humanoid:MoveTo(position + Vector3.new(-dz * side, 0, dx * side))
                    orderedAt, orderX, orderZ = now - ORDER_EVERY + 0.4, dx, dz -- (0.4 s of it)
                else
                    return false, "stuck", position
                end
            else
                attempts = 0
            end
            lastCheck, lastDistance = now, remaining
        end
        if now - orderedAt >= ORDER_EVERY or attempts ~= 2 and dx * orderX + dz * orderZ < ORDER_ANGLE then
            local ahead = Vector3.new(target.X + dx * RUN_OUT, position.Y, target.Z + dz * RUN_OUT)
            humanoid:MoveTo(options.bounds and options.bounds(ahead) or ahead)
            orderedAt, orderX, orderZ = now, dx, dz
        end
        task.wait()
    end
    return false, "timed out"
end

-- Waits (up to `limit` s) until the character stands on something: a jump asked
-- for in mid-air (just after the landing of the one before) is lost, which used
-- to leave the character standing on a ledge for two seconds.
local function waitGrounded(token, limit)
    local until_ = Pace.clock() + limit
    while Pace.clock() < until_ and Movement.isCurrent(token) do
        local humanoid = Player.humanoid()
        if not humanoid or humanoid.FloorMaterial ~= Enum.Material.Air then
            return
        end
        task.wait(0.03)
    end
end

local JUMP_ASK = 0.6 -- seconds the jump is asked for again while the character is still on the ground

-- Take-off for a jump step: jump, then head for the landing spot.
local function jumpTo(token, landing, options)
    waitGrounded(token, 0.8)
    local humanoid = Player.humanoid()
    if not humanoid then
        return
    end
    humanoid:MoveTo(Vector3.new(landing.X, landing.Y, landing.Z))
    local started = Pace.clock()
    local until_ = started + 1.6
    local left = false -- off the ground
    while Pace.clock() < until_ and Movement.isCurrent(token) do
        humanoid = Player.humanoid()
        if humanoid and not left then
            local state = humanoid:GetState()
            if state == Enum.HumanoidStateType.Jumping or state == Enum.HumanoidStateType.Freefall then
                left = true
            elseif Pace.clock() - started < JUMP_ASK then
                humanoid.Jump = true
            end
        end
        local root = Player.root()
        if root and (Vector3.new(root.Position.X, 0, root.Position.Z) - Vector3.new(landing.X, 0, landing.Z)).Magnitude < 3.5 then
            return
        end
        task.wait(0.03)
    end
end

-- Transports the walk planner may use when walking alone finds no way.
-- The Red Cannon (workspace.Toys["Red Cannon"], needs 25 discovered bees) throws
-- the character from its barrel up to a top near (14, 250, -85) and on towards
-- Mountain Top Field, (75, 175, -191) measured live; the walker plans again from
-- wherever it lands. With a glider equipped (the owner's is the Glider) the trip
-- ends differently: the glider opens at the top and flies to the goal itself
-- (Game/Glide.lua), so the throw lands next to the goal instead of on Mountain
-- Top and the rest of the way is a few steps.
local RED_CANNON_LANDING = Vector3.new(75, 175, -191)
local CANNON_COST = 140 -- studs of walking one cannon trip is worth

-- Where a trip by the cannon ends for a walk to `target`: the glide's landing
-- when a glider is equipped, the goal is within its reach and the flight is
-- clear, else Mountain Top Field (a goal beyond the reach, like Pepper Patch,
-- is left to the walk planner and the other routes).
local function cannonLanding(target)
    if target and Glide.stats() then
        local ok, plan = pcall(Glide.plan, Glide.CANNON_APEX, target)
        if ok and plan and plan.reach and plan.clear then
            return plan.landing
        end
    end
    return RED_CANNON_LANDING
end

local function transports(target)
    local toys = workspace:FindFirstChild("Toys")
    local cannon = toys and toys:FindFirstChild("Red Cannon")
    local platform = cannon and cannon:FindFirstChild("Platform")
    local bees = Hive.beeCount()
    local list = {}
    if platform and platform:IsA("BasePart") and not (bees > 0 and bees < 25) then -- the cannon needs 25 discovered bees
        local landing = cannonLanding(target)
        list[#list + 1] = { name = "Red Cannon", from = platform.Position + Vector3.new(0, 3, 0), to = landing, cost = CANNON_COST }
    end
    -- Routes walked by hand (Game/RecordedRoutes.lua): from the first step to the last.
    for _, route in ipairs(RecordedRoutes.list) do
        if not (bees > 0 and bees < (route.minBees or 0)) then
            local first, last = route.steps[1].position, route.steps[#route.steps].position
            local length = 0
            for index = 2, #route.steps do
                length += (route.steps[index].position - route.steps[index - 1].position).Magnitude
            end
            list[#list + 1] = { name = route.name, from = first, to = last, cost = length, steps = route.steps }
        end
    end
    return #list > 0 and list or nil
end

-- The transports the planner is offered for a trip to `target` (the baking tool plans with them).
function Movement.transportsFor(target)
    return transports(target)
end

-- Fires the cannon the character stands on and rides it to `step.landing`.
-- With a glider the first jump press goes out while the throw is still rising
-- (the game opens the glider on the second press), the glider opens at the top
-- and flies to the landing (Game/Glide.lua). Without one Space is pressed about
-- 0.9 s after the shot like Atlas does and the cannon's throw ends where it ends.
local ARM_SPEED = 70 -- upward speed (studs/s) at which the first jump press goes out
local APEX_SPEED = 8 -- upward speed at which the glider is opened
local LAUNCH_SPEED = 150 -- speed (studs/s) that means the cannon has thrown us

local function useTransport(token, step)
    task.wait(0.3)
    if not Input.pressActivateButton(2) then
        return false, "not ready"
    end
    local started = Pace.clock()
    -- a landing other than Mountain Top is a glide's (cannonLanding)
    local gliding = step.landing ~= RED_CANNON_LANDING and Glide.stats() ~= nil
    local launched, armed, pressed = false, false, false
    while Pace.clock() - started < 9 and Movement.isCurrent(token) do
        task.wait(0.05)
        local root, humanoid = Player.root(), Player.humanoid()
        if root and humanoid then
            local elapsed = Pace.clock() - started
            local velocity = root.AssemblyLinearVelocity
            if gliding then
                if not launched and velocity.Magnitude > LAUNCH_SPEED then
                    launched = true
                end
                if launched and not armed and velocity.Y <= ARM_SPEED then
                    armed = true
                    Glide.arm()
                end
                if launched and velocity.Y <= APEX_SPEED then
                    local ok, info = Glide.fly(step.landing, {
                        shouldContinue = function()
                            return Movement.isCurrent(token)
                        end,
                    })
                    if ok then
                        return true
                    end
                    Logger.warn("Glide: " .. tostring(info))
                    gliding = false -- no glider flight: wait for the throw to end like before
                end
            else
                if not pressed and elapsed > 0.9 then
                    pressed = true
                    Input.pressKey(Enum.KeyCode.Space)
                end
                if elapsed > 1.5 and (root.Position - step.landing).Magnitude < 45 then
                    local state = humanoid:GetState()
                    if state == Enum.HumanoidStateType.Running or state == Enum.HumanoidStateType.Landed then
                        return true
                    end
                end
            end
        end
    end
    return false, "no landing"
end

local function planYield(token, options)
    return function()
        task.wait()
        return Movement.isCurrent(token) and (not options.shouldContinue or options.shouldContinue())
    end
end

local function walkTo(token, target, options)
    local humanoid = Player.humanoid()
    local root = Player.root()
    if not humanoid or not root then
        return false, "no character"
    end
    local tolerance = options.tolerance or 4
    local walkSpeed = math.max(humanoid.WalkSpeed, 8)
    local startDistance = distance(root.Position, target)
    local deadline = Pace.clock() + (options.timeout or (startDistance / walkSpeed * 2 + 4))
    if options.flow then
        return flowLeg(token, target, options, tolerance, deadline)
    end

    -- Planning: only for real trips whose straight line is not walkable.
    local steps = { { position = target } }
    local planned = options.avoid ~= false and startDistance >= PLAN_MIN_DISTANCE
    local blockedPoints = {}
    local function plan(fresh)
        local current = Player.root()
        if not current then
            return nil
        end
        local ok, result, info = pcall(WalkPath.plan, current.Position, target, {
            yield = planYield(token, options),
            fresh = fresh,
            blocked = blockedPoints,
            transports = transports(target),
        })
        if not ok then
            Logger.warn("Walk route failed: " .. tostring(result))
            return nil
        end
        if not result then
            if info ~= "cancelled" then
                Logger.debug("Walk route: " .. tostring(info))
            end
            return nil, info
        end
        return result, info
    end
    -- A route worked out beforehand (Game/BakedRoutes.lua) needs no planning.
    local baked, bakedName, bakedLength
    if planned then
        baked, bakedName, bakedLength = BakedRoutes.find(root.Position, target, Hive.beeCount())
    end
    if baked then
        steps = baked
        Logger.info(("Walk route: %s (baked), %d steps, %d studs"):format(bakedName, #baked, bakedLength))
        deadline = math.max(deadline, Pace.clock() + bakedLength / walkSpeed * 2 + 6)
    elseif planned then
        local okStraight, straight = pcall(WalkPath.straightOk, root.Position, target, planYield(token, options))
        if okStraight and not straight then
            local result, info = plan(false)
            if result then
                steps = result
                local jumps = 0
                for _, step in ipairs(result) do
                    if step.jump then
                        jumps += 1
                    end
                end
                Logger.info(("Walk route: %d steps (%d jumps), %d studs (straight %d)"):format(
                    #result, jumps, info.length, info.direct))
                -- the planned way is longer than the straight line: more time
                deadline = math.max(deadline, Pace.clock() + info.length / walkSpeed * 2 + 6)
            end
            if not Movement.isCurrent(token) or info == "cancelled" then
                return false, "cancelled"
            end
            -- No walkable way (a cannon trip, a gate, a wall too high): say so at once
            -- instead of pushing against it for half a minute.
            if not result then
                return false, "no path"
            end
        end
    end

    -- A walk that goes downhill may be flown instead (Game/Glide.lua).
    local glideOn = options.avoid ~= false
        and baked == nil
        and options.glide ~= false
        and startDistance >= GLIDE_MIN_DISTANCE
        and Config.get("vars.walkglide") ~= false
    if glideOn then
        local current = Player.root()
        if current then
            local glideStart = os.clock()
            local okGlide, better, info = pcall(Glide.shortcuts, current.Position, steps, walkSpeed, planYield(token, options))
            if okGlide and better then
                steps = better
                Logger.info(("Walk: gliding down %d time(s), about %.0f s faster (planned in %.0f ms)"):format(info.glides, info.saved, (os.clock() - glideStart) * 1000))
            elseif not okGlide then
                Logger.warn("Glide shortcut failed: " .. tostring(better))
            end
            if not Movement.isCurrent(token) then
                return false, "cancelled"
            end
        end
    end

    local replans = 0
    local routeRetries = {}
    local index = 1
    while index <= #steps do
        local step = steps[index]
        local last = index == #steps
        local ok, reason, where = walkLeg(token, step.position, options, last and tolerance or ((step.jump or step.transport) and 2.5 or 4), deadline, planned and last and ARRIVE_HEIGHT or nil)
        if ok then
            if step.transport then
                local used, why = useTransport(token, step)
                if not used then
                    Logger.warn(("Walk: the %s did not work (%s)"):format(step.transport, tostring(why)))
                    return false, "stuck"
                end
                Logger.info(("Walk: used the %s"):format(step.transport))
            elseif step.glide then
                local flew, why = Glide.descend(step.glide.goal, {
                    shouldContinue = function()
                        return Movement.isCurrent(token)
                    end,
                })
                if not flew then
                    Logger.warn(("Walk: the glide did not work (%s)"):format(tostring(why)))
                    if not Movement.isCurrent(token) then
                        return false, "cancelled"
                    end
                    -- walk the rest: plan again from wherever the character is
                    local result, info = plan(true)
                    if not result then
                        return false, info == "cancelled" and info or "stuck"
                    end
                    steps, index = result, 1
                    deadline = math.max(deadline, Pace.clock() + 12)
                    continue
                end
            elseif step.jump and step.landing then
                jumpTo(token, step.landing, options)
            end
            index += 1
        elseif reason == "stuck" and step.route and (routeRetries[step.route] or 0) < 2 then
            -- A recorded route went wrong (a jump landed badly): start it over from its first step
            routeRetries[step.route] = (routeRetries[step.route] or 0) + 1
            local restart = index
            while restart > 1 and steps[restart - 1].route == step.route do
                restart -= 1
            end
            Logger.info(("Walk: the %s went wrong at step %d, starting it again (%d/2)"):format(step.route, step.routeIndex or 0, routeRetries[step.route]))
            index = restart
            deadline = math.max(deadline, Pace.clock() + 20)
        elseif reason == "stuck" and planned and replans < MAX_REPLANS then
            replans += 1
            local current = Player.root()
            if current then
                -- remember the spot in front of the character as blocked and plan again
                local toward = Vector3.new(step.position.X - current.Position.X, 0, step.position.Z - current.Position.Z)
                local ahead = toward.Magnitude > 0.1 and current.Position + toward.Unit * 4 or current.Position
                table.insert(blockedPoints, ahead)
                Logger.info(("Walk stuck at %s, planning around it (%d/%d)"):format(formatPosition(current.Position), replans, MAX_REPLANS))
            end
            local result, info = plan(true)
            if not result then
                return false, info == "cancelled" and info or "stuck"
            end
            steps, index = result, 1
            deadline = math.max(deadline, Pace.clock() + 12)
        else
            -- only a teleport back is a zone lock; "stuck" and "timed out" are not
            return false, reason, reason == "sent back by the game" and where or nil
        end
    end
    return true
end


-- The blocked entry covering `target` while the hive still has no more
-- bees than when the game sent us back, else nil.
-- A spot is only treated as locked after BLOCK_STRIKES "sent back" events in
-- a row, and the lock ends by itself after BLOCK_SECONDS (or when the hive
-- has more bees). One stray event (a respawn, a lag spike) used to lock a
-- field for the rest of the session, which left the farmer idle.
local BLOCK_STRIKES = 2
local BLOCK_SECONDS = 600
local BLOCK_NOTE_SECONDS = 300 -- a locked zone is mentioned in the log at most this often

local function blockedEntry(target)
    for index = #blockedTargets, 1, -1 do
        local entry = blockedTargets[index]
        if (entry.target - target).Magnitude <= BLOCKED_RADIUS then
            if Hive.beeCount() > entry.bees or os.clock() - entry.time > BLOCK_SECONDS then
                table.remove(blockedTargets, index) -- more bees, or long enough: try again
                return nil
            end
            if entry.strikes >= BLOCK_STRIKES then
                return entry
            end
            return nil -- one strike only: try again
        end
    end
    return nil
end

local function rememberBlocked(target)
    local bees = Hive.beeCount()
    for _, entry in ipairs(blockedTargets) do
        if (entry.target - target).Magnitude <= BLOCKED_RADIUS then
            entry.bees = bees
            entry.time = os.clock()
            entry.strikes += 1
            return
        end
    end
    table.insert(blockedTargets, { target = target, bees = bees, time = os.clock(), strikes = 1 })
end

-- True while the game keeps sending the character back from `target`
-- (a bee-gated zone the hive has too few bees for).
function Movement.isBlocked(target)
    return blockedEntry(target) ~= nil
end

-- Forget every remembered locked zone.
function Movement.clearBlocked()
    table.clear(blockedTargets)
end

-- Logs the outcome of one trip and stores it in Movement.lastResult.
local function report(result, options)
    Movement.lastResult = result
    if result.reason == "cancelled" then
        return -- superseded by another move or stopped on purpose
    end
    if result.distance >= REPORT_DISTANCE or result.sentTo or result.blockedBees then
        Movement.lastTrip = result
    end
    if result.noted or (not options.label and result.distance < REPORT_DISTANCE) then
        return
    end
    if result.ok and (options.quiet or (options.avoid == false and not options.label)) then
        return -- hops inside a field: only failures are worth a line
    end
    local name = options.label or formatPosition(result.target)
    if result.ok then
        Logger.success(("[%s OK] reached %s (%d studs, %.1f s)"):format(result.mode == "Walk" and "Walk" or "Tween", name, result.distance, result.seconds))
        return
    end
    local line = ("[%s FAIL] %s: %s after %.1f s"):format(result.mode == "Walk" and "Walk" or "Tween", name, result.reason, result.seconds)
    if result.sentTo then
        line ..= (" (sent to %s%s)"):format(
            formatPosition(result.sentTo),
            options.neverLocked and "" or ("; %d bees, this zone probably needs more"):format(Hive.beeCount())
        )
    elseif result.blockedBees then
        line ..= (" (the game sent you back from here with %d bees; skipped until you have more)"):format(result.blockedBees)
    end
    Logger.warn(line)
end

--[[
    Moves to `target` (Vector3). Returns true on arrival, else false and a
    reason ("sent back by the game", "zone locked", "timed out",
    "cancelled", ...).
    options:
        mode            "Tween" or "Walk" (default: vars.movement)
        tolerance       arrival distance in studs
        timeout         walk timeout in seconds
        speed           tween speed override (studs/s)
        direct          true: skip Atlas's cave waypoint
        shouldContinue  function; returning false aborts the move
        label           name used in the [Tween OK] / [Tween FAIL] log line
        quiet           true: no [Tween OK] line
        neverLocked     true: a place that is never closed (the own hive): always tried again
        fallbackTween   a walk that fails: nil = fly there when there is no way or it stays stuck,
                        true = after any failure, false = never
        flow            a short walk on open ground that goes on: through the target at full speed, and
                        nothing halts the character afterwards, also when shouldContinue ends the walk.
                        Give the next order at once, or call Movement.rest()
        bounds          with flow: function(point) returning the point it may run out to
]]
function Movement.to(target, options)
    options = options or {}
    if typeof(target) ~= "Vector3" then
        return false, "bad target"
    end
    generation += 1
    local token = generation
    local startPosition = Player.position()
    local startTime = os.clock()
    local mode = options.mode or Config.get("vars.movement")
    local clockBefore = Pace.clock()
    local blocked = not options.neverLocked and blockedEntry(target)
    if blocked then
        local noted = blocked.notedAt ~= nil and startTime - blocked.notedAt < BLOCK_NOTE_SECONDS
        if not noted then
            blocked.notedAt = startTime
        end
        report({
            ok = false,
            noted = noted,
            reason = "zone locked",
            blockedBees = blocked.bees,
            target = target,
            mode = mode,
            distance = startPosition and (startPosition - target).Magnitude or 0,
            seconds = 0,
        }, options)
        task.wait() -- see the end of this function
        return false, "zone locked"
    end
    local ok, reason, sentTo
    if mode == "Walk" then
        local fallback = options.fallbackTween
        ok, reason, sentTo = walkTo(token, target, options)
        if options.flow and Movement.isCurrent(token) then
            flowing = token -- the walk order stays, for the next one or Movement.rest()
        elseif not ok and Movement.isCurrent(token) then
            haltWalk() -- given up or interrupted: the walk order must not stay
        end
        if reason == "sent back by the game" then
            fallback = false -- the game said no; flying there would be sent back too
        elseif not ok and fallback == nil and (reason == "no path" or reason == "stuck") then
            -- No walkable way, or stuck even after replanning: fly there instead
            -- (over or around obstacles, Game/Route.lua).
            Logger.info(("Walk %s: flying to %s instead"):format(reason, options.label or formatPosition(target)))
            fallback = true
        end
        if not ok and fallback and Movement.isCurrent(token) then
            ok, reason, sentTo = tweenTo(token, target, options)
        end
    else
        ok, reason, sentTo = tweenTo(token, target, options)
    end
    if sentTo and not options.neverLocked then
        rememberBlocked(target)
    end
    report({
        ok = ok,
        reason = reason,
        sentTo = sentTo,
        target = target,
        mode = mode,
        distance = startPosition and (startPosition - target).Magnitude or 0,
        seconds = os.clock() - startTime,
    }, options)
    if not ok and not (options.flow and Pace.clock() > clockBefore) then
        task.wait() -- a trip can fail at once: a caller that tries again in a loop must not freeze the game
    end
    return ok, reason
end

-- Ends what a flowing walk left behind: the character stops, unless something has moved it since.
function Movement.rest()
    if flowing == generation then
        haltWalk()
    end
    flowing = nil
end

-- Instant teleport (used sparingly: short hops inside a field).
function Movement.teleport(target)
    local root = Player.root()
    if not root then
        return false
    end
    root.CFrame = CFrame.new(target) * (root.CFrame - root.CFrame.Position)
    return true
end

function Movement.distanceTo(target)
    local position = Player.position()
    if not position or not target then
        return math.huge
    end
    return distance(position, target)
end

return Movement
