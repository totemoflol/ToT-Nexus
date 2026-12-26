--[[
    Features/Travel.lua
    Gets the character to a spot, by `farm.mode`:
      Blatant  flies the character there in a straight line through walls, floors and ceilings at `farm.tweenspeed`
               studs a second (see "Flights" below; a teleport got the owner kicked, 2026-12-24: never set the
               character far in one frame). With the beast close it flies on lifted out of its reach (Travel.liftFor).
      Normal   walks a path planned over the map's real geometry (Game/NavGrid): windows are double-jumped through,
               vents crawled through (the crawl key held), closed doors opened with E, and cells near the beast cost
               more. While the beast is within 60 studs the path is planned again every 2 s; a stuck leg is planned
               again too, up to 4 times. When nothing is found it walks straight.

        Travel.to(position, stop) -> true when the character stands within REACH studs of it
        stop: optional function, true = give up now
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local Input = require("Game/Input")
local NavGrid = require("Game/NavGrid")
local NavLinks = require("Game/NavLinks")
local Logger = require("Core/Logger")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local REACH = 3.5 -- studs
local STEP_LIMIT = 3 -- s to reach one waypoint
local REPATHS = 4
local BEAST_WATCH = 60 -- studs: closer than this, the path is worked out again every REPLAN s
local REPLAN = 2

local Travel = { lastRoute = "" }

local function body()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local human = character and character:FindFirstChildOfClass("Humanoid")
    if root and human and human.Health > 0 then
        return root, human
    end
    return nil
end

local function flat(a, b)
    return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

function Travel.near(position, reach)
    local root = body()
    return root ~= nil and flat(root.Position, position) <= (reach or REACH) and math.abs(root.Position.Y - position.Y) < 8
end

-- The floor under a spot (solid parts only, no characters), or nil. Measured: a trigger's centre is 3.2 studs above
-- the floor and a standing character's root 3.0, so standing on the floor under one puts the torso in it.
function Travel.floor(position)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    local characters = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(characters, player.Character)
        end
    end
    params.FilterDescendantsInstances = characters
    local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -16, 0), params)
    return hit and hit.Position or nil
end

-- Where the root stands on the floor under a spot.
local function standPoint(position)
    local floor = Travel.floor(position)
    return floor and floor + Vector3.new(0, 3, 0) or position
end

local function beastPosition()
    local beast = Facility.beast()
    local theirs = beast and beast ~= Players.LocalPlayer and Facility.root(beast)
    return theirs and theirs.Position or nil
end

local function describe(steps)
    local counts = {}
    for _, step in ipairs(steps) do
        if step.kind then
            counts[step.kind] = (counts[step.kind] or 0) + 1
        end
    end
    local text = #steps .. " steps"
    for kind, count in pairs(counts) do
        text ..= (", %d %s"):format(count, kind:lower())
    end
    return text
end

--[[
    Flights (Blatant), forced: nothing stops them, ceilings and floors included. The flight follows a line of points
    (a route along the corridors from Game/NavGrid, or one straight leg) with its corners rounded. Before the frame is
    drawn and before every physics step the root is put on the spot of that moment (`farm.tweenspeed` studs a second,
    at most 0.1 s of it per frame, so a freeze is no jump) and its velocity is set to the flight's own, so the physics
    step carries it on to about where the next frame puts it. The facing turns towards the way it flies, smoothly.
    The Humanoid is in the Physics state (it does nothing by itself) and no part of the character collides meanwhile.
    Measured live 2026-12-25 (lobby, 30 studs/s, 18 studs up through the ceiling and back): 29.7-30.1 studs/s per
    frame after physics, 27.4-32.4 on screen. The old tween (CFrame after physics, velocity zero, the Humanoid
    fighting it) stuttered; a physics-driven one (AlignPosition) got held back by ceilings. Consecutive flights (a
    hover, then on) keep the same flight, no drop in between; a hover holds its spot until the next flight or land().
]]
local SENT_BACK = 30 -- studs off the flight's own spot after a physics step = the game put the character elsewhere
local MAX_FRAME = 0.1 -- s of flight per frame at most
local ROUND = 5 -- studs: corners of a route are rounded off over this much on each side
local CURVE_POINTS = 8 -- pieces of each rounded corner
local EASE_IN = 0.3 -- s from the slowest to full speed when a flight starts
local EASE_OUT = 4 -- studs before the end where it slows down
local SLOWEST = 0.3 -- of the speed, at the start and the very end
local TURN = 10 -- how fast the facing follows the way it flies (per second, exponential)
-- studs a second the beast lift rises and comes down. Up was 40: seen live 2026-12-25, the beast was 20 studs away when the
-- lift began and hit the character 0.5 s later, 16 studs up of the 20 it needed.
local LIFT_UP, LIFT_DOWN = 90, 20

--[[
    Beast lift: `Travel.liftFor(spot)` (set by the Autofarm, nil = none) says how many studs above the route the root
    has to be right now so that the beast cannot reach it. Every flight rises to that while it goes on along its route
    and comes down again when it is 0. A flight that has reached its end waits above it until the lift is 0, then lands.
]]
Travel.liftFor = nil
Travel.ground = nil -- while a flight runs: its spot on the route this frame, without the lift (where it comes down)

local flight = nil -- the flight while one runs or holds: see startFlight
local flightCount = 0 -- names the render step of each flight

-- Ends the flight (or hover): collisions back, no velocity, the Humanoid falls and stands up by itself.
-- Safe to call at any time.
function Travel.land()
    local current = flight
    if not current then
        return
    end
    flight = nil
    Travel.ground = nil
    current.drive:Disconnect()
    for part, collide in pairs(current.collide) do
        if part.Parent then
            part.CanCollide = collide
        end
    end
    local root, human = current.root, current.human
    if root.Parent then
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
    if human.Parent and human.Health > 0 then
        pcall(human.ChangeState, human, Enum.HumanoidStateType.Freefall)
    end
end

-- Facing on the ground plane only (no tilt), or nil for a (nearly) vertical direction.
local function yaw(look)
    local flat = Vector3.new(look.X, 0, look.Z)
    return flat.Magnitude > 0.05 and CFrame.lookAt(Vector3.zero, flat) or nil
end

-- The points with their corners rounded: each inner corner becomes a short curve (quadratic, 4 pieces) that starts
-- and ends up to ROUND studs before and after it. Pure: points in, points out.
local function rounded(points)
    if #points < 3 then
        return points
    end
    local out = { points[1] }
    for i = 2, #points - 1 do
        local a, corner, b = points[i - 1], points[i], points[i + 1]
        local into, outOf = corner - a, b - corner
        local r = math.min(ROUND, into.Magnitude / 2, outOf.Magnitude / 2)
        if r < 0.3 then
            table.insert(out, corner)
        else
            local p0, p2 = corner - into.Unit * r, corner + outOf.Unit * r
            for k = 0, CURVE_POINTS do
                local t = k / CURVE_POINTS
                table.insert(out, p0 * (1 - t) ^ 2 + corner * (2 * (1 - t) * t) + p2 * t ^ 2)
            end
        end
    end
    table.insert(out, points[#points])
    return out
end

-- One placement of the flight: before the camera, before physics and after physics, every frame. A root found far
-- from where the last placement and the flight's own speed can have taken it was moved by the game: the flight
-- stops there (`current.moved`) instead of pulling it back.
local function drive(current)
    if current.moved then
        return
    end
    local now = os.clock()
    local dt = math.min(now - current.last, MAX_FRAME)
    current.last = now
    for part in pairs(current.collide) do
        if part.Parent then
            part.CanCollide = false
        end
    end
    local root = current.root
    if not root.Parent then
        return
    end
    local speed = math.max(Config.get("farm.tweenspeed"), 1)
    local off = (root.Position - current.spot).Magnitude
    if off > SENT_BACK + speed * MAX_FRAME then
        current.moved = off
        return
    end
    local path, at = current.path, current.at
    -- ease in and out (smoothstep), so it does not jump from standing to full speed or stop dead
    local started = math.clamp((now - current.began) / EASE_IN, 0, 1)
    local left = math.clamp((current.total - current.along) / EASE_OUT, 0, 1)
    local ease = math.min(started * started * (3 - 2 * started), math.sqrt(left))
    speed *= SLOWEST + (1 - SLOWEST) * ease
    current.along = math.min(current.total, current.along + speed * dt)
    local i = current.segment
    while i < #path - 1 and at[i + 1] <= current.along do
        i += 1
    end
    current.segment = i
    local span = at[i + 1] - at[i]
    local spot = span > 0 and path[i]:Lerp(path[i + 1], math.clamp((current.along - at[i]) / span, 0, 1)) or path[i + 1]
    local direction = span > 0 and (path[i + 1] - path[i]) / span or Vector3.zero
    Travel.ground = spot
    local wantLift = Travel.liftFor and Travel.liftFor(spot) or 0
    current.liftTarget = wantLift
    local before = current.lift
    if wantLift > current.lift then
        current.lift = math.min(wantLift, current.lift + LIFT_UP * dt)
    else
        current.lift = math.max(wantLift, current.lift - LIFT_DOWN * dt)
    end
    local climb = dt > 0 and (current.lift - before) / dt or 0
    spot += Vector3.new(0, current.lift, 0)
    local moving = current.total - current.along > 0.05
    local wanted = moving and yaw(direction)
    if wanted then
        current.facing = current.facing:Lerp(wanted, math.min(1, dt * TURN))
    end
    current.spot = spot
    root.CFrame = CFrame.new(spot) * current.facing
    root.AssemblyLinearVelocity = (moving and direction * speed or Vector3.zero) + Vector3.new(0, climb, 0)
    root.AssemblyAngularVelocity = Vector3.zero
end

local function setPath(current, points, start)
    local path, at = { start or current.root.Position }, { 0 }
    for _, point in ipairs(points) do
        local length = (point - path[#path]).Magnitude
        if length > 0.05 then
            table.insert(path, point)
            table.insert(at, at[#at] + length)
        end
    end
    if #path == 1 then -- already there: hold the spot
        table.insert(path, path[1])
        table.insert(at, 0)
    end
    current.path, current.at, current.total = path, at, at[#at]
    current.along, current.segment, current.last, current.began = 0, 1, os.clock(), os.clock()
end

local function startFlight(root, human)
    if flight and flight.root == root and root.Parent then
        return flight
    end
    Travel.land()
    local collide = {} -- every part of the character and whether it collided before
    for _, part in ipairs(root.Parent:GetDescendants()) do
        if part:IsA("BasePart") then
            collide[part] = part.CanCollide
        end
    end
    local current = { root = root, human = human, collide = collide, spot = root.Position, lift = 0, liftTarget = 0,
        facing = yaw(root.CFrame.LookVector) or CFrame.identity }
    setPath(current, {})
    -- Placed on the line of the moment three times a frame. Measured live: with Stepped alone the drawn speed jumped
    -- between 12 and 46 studs/s at a setting of 30 (0, 1 or 2 physics steps a frame carry it on by the velocity); with
    -- a RenderStepped connection too, at 17 FPS (BJDHC2) the state after physics still jumped between 11 and 60 at 24.
    -- So: right before the camera (BindToRenderStep, so the camera follows the spot that is drawn), before physics,
    -- and after physics (what the server gets and the next frame starts from).
    flightCount += 1
    local bind = "ToTFlight" .. flightCount
    RunService:BindToRenderStep(bind, Enum.RenderPriority.Camera.Value - 1, function()
        drive(current)
    end)
    local stepped = RunService.Stepped:Connect(function()
        drive(current)
    end)
    local after = RunService.Heartbeat:Connect(function()
        drive(current)
    end)
    current.drive = {
        Disconnect = function()
            pcall(RunService.UnbindFromRenderStep, RunService, bind)
            stepped:Disconnect()
            after:Disconnect()
        end,
    }
    pcall(human.ChangeState, human, Enum.HumanoidStateType.Physics)
    flight = current
    return current
end

-- Flies the root along the points (root positions) to the last one. keep: it holds the last spot after arriving
-- (a hover); "go on": it never lands, also when stopped (the caller flies on or lands). True when there.
local function fly(points, stop, keep)
    local root, human = body()
    if not root or #points == 0 then
        return false
    end
    local goal = points[#points]
    local current = startFlight(root, human)
    local from = root.Position - Vector3.new(0, current.lift, 0) -- the route itself; the lift stays on top of it
    local smooth = rounded({ from, table.unpack(points) })
    table.remove(smooth, 1)
    setPath(current, smooth, from)
    current.spot = root.Position
    local token = {} -- another fly() on the same flight (it is reused) takes it over: this one then ends, no landing
    current.owner = token
    local arrived = false
    while true do
        if stop and stop() then -- asked every frame, before the first one too
            break
        end
        RunService.Heartbeat:Wait()
        if flight ~= current or current.owner ~= token or not root.Parent or human.Health <= 0 then
            break
        end
        if current.moved then
            Logger.info(("Travel: the game moved the character %d studs, flight stopped"):format(math.floor(current.moved)))
            break
        end
        if current.along >= current.total and current.lift < 0.05 and current.liftTarget <= 0
            and (root.Position - goal).Magnitude <= 1 then
            arrived = true
            break
        end
    end
    if flight == current and current.owner == token and keep ~= "go on" and not (keep and arrived) then
        Travel.land()
    end
    return arrived
end

-- Flies straight to stand on the floor under the spot, through walls, and lands. True when it got there.
function Travel.tween(position, stop)
    return fly({ standPoint(position) }, stop, false)
end

-- The route of a Blatant flight: along the corridors (Game/NavGrid, the walk's planner: doors, windows and vents
-- are flown through) at root height, or straight when it is short or no route is found.
local ROUTE_FROM = 12 -- studs: shorter trips go straight
local function route(goal)
    local root = body()
    if not root then
        return { goal }
    end
    local start = root.Position - Vector3.new(0, flight and flight.root == root and flight.lift or 0, 0) -- under a lift
    if (goal - start).Magnitude < ROUTE_FROM then
        return { goal }
    end
    NavLinks.ensure(Facility.map())
    local ok, steps, why = pcall(NavGrid.plan, start, goal, { beast = beastPosition(), yield = function()
        task.wait()
    end })
    if not ok or not steps then
        Travel.lastRoute = "flying straight: " .. tostring(ok and why or steps)
        return { goal }
    end
    Travel.lastRoute = "flying " .. describe(steps)
    local points = {}
    for _, step in ipairs(steps) do
        table.insert(points, step.position + Vector3.new(0, 3, 0))
    end
    points[#points] = goal
    return points
end

-- Flies along the corridors to stand at the spot, and lands. stop() is asked every frame. True when it got there.
function Travel.fly(position, stop)
    local goal = standPoint(position)
    local points = route(goal)
    if stop and stop() then
        return false
    end
    return fly(points, stop, false)
end

-- Blatant: flies along the corridors to the spot (a root position, e.g. the middle of a vent) and stays there in the
-- air, no landing, until another flight or Travel.land(). True when there.
-- via: a place the route goes to first (a vent's opening: the middle of a vent is no place to stand, so a route search
-- to it runs to its limit, seen live 2026-12-25: 15 s of searching), then straight on to the spot.
function Travel.hover(position, stop, via)
    local points = route(via or position)
    if via then
        table.insert(points, position)
    end
    if stop and stop() then
        return false
    end
    return fly(points, stop, true)
end

-- The beast lift when nothing flies: a flight that holds the spot it starts from, rises as far as Travel.liftFor asks
-- and lands when that is 0 again. Started by the beast watcher every frame it is needed (nothing happens while a
-- flight runs: that one is lifted already). Seen live 2026-12-25, four times: the danger was seen 1.5 to 2 s before
-- the hit, but the farm was busy (searching a route, at a trigger) and no flight ran, so nothing rose.
function Travel.rise()
    local root = body()
    if flight or not root then
        return
    end
    local spot = standPoint(root.Position)
    task.spawn(fly, { spot }, nil, false)
end

-- Is a flight (or a hover) running?
function Travel.flying()
    return flight ~= nil
end

-- Is the character lifted over the beast (or about to be)?
function Travel.lifted()
    local current = flight
    return current ~= nil and (current.lift > 0.05 or current.liftTarget > 0)
end

local function beastDistance(root)
    local beast = Facility.beast()
    local theirs = beast and beast ~= Players.LocalPlayer and Facility.root(beast)
    return theirs and (theirs.Position - root.Position).Magnitude or math.huge
end

-- Walks to one waypoint. jump: keep jumping (a window); stop(): give up.
local function walkTo(human, root, target, stop, jump, limit)
    human:MoveTo(target)
    local started, last, lastAt = os.clock(), root.Position, os.clock()
    while flat(root.Position, target) > 2 do
        if stop and stop() or human.Health <= 0 then
            return false
        end
        if os.clock() - started > (limit or STEP_LIMIT) then
            return false
        end
        if jump then
            human.Jump = true
        elseif (root.Position - last).Magnitude > 1 then
            last, lastAt = root.Position, os.clock()
        elseif os.clock() - lastAt > 0.6 then
            human.Jump = true -- a ledge or a door frame
            lastAt = os.clock()
        end
        human:MoveTo(target) -- MoveTo stops by itself after 8 s
        task.wait(0.1)
    end
    return true
end

-- A closed door at a link end: stand in its DoorTrigger and press E until it opens.
local function openDoor(item)
    local trigger = item and Facility.triggers(item.model, "DoorTrigger")[1]
    local sign = trigger and trigger:FindFirstChild("ActionSign")
    if not sign or sign.Value ~= 10 then
        return -- open, or not a door the script knows
    end
    local started = os.clock()
    while sign.Value == 10 and os.clock() - started < 2.5 do
        if Facility.stat(Players.LocalPlayer, "OnTrigger") == true then
            Input.pressE()
        end
        task.wait(0.4)
    end
end

-- Crosses a link from where the character is to `target`.
local function cross(kind, human, root, target, stop, from)
    if kind == "Window" or kind == "climb" then
        -- a window sill is 4 studs up, a jump lifts 3.3: the game's double jump (a second Space while in the air)
        human:MoveTo(target)
        if not Input.press(Enum.KeyCode.Space) then
            human.Jump = true
        end
        task.wait(0.3)
        Input.press(Enum.KeyCode.Space)
        return walkTo(human, root, target, stop, false, 3)
    elseif kind == "jump" then
        human.Jump = true
        return walkTo(human, root, target, stop, false, 3)
    elseif kind == "Vent" then
        Input.hold(Enum.KeyCode.LeftShift, true)
        local ok = walkTo(human, root, target, stop, false, 6)
        Input.hold(Enum.KeyCode.LeftShift, false)
        return ok
    elseif kind == "Door" then
        openDoor(NavLinks.info(from))
        return walkTo(human, root, target, stop, false, 4)
    end
    return walkTo(human, root, target, stop)
end

local function pathTo(position, stop)
    local goal = Travel.floor(position) or position
    for _ = 1, REPATHS do
        local root, human = body()
        if not root then
            return false
        end
        NavLinks.ensure(Facility.map())
        local steps, why = NavGrid.plan(root.Position, goal + Vector3.new(0, 3, 0), { beast = beastPosition() })
        Travel.lastRoute = steps and describe(steps) or ("walking straight: " .. tostring(why))
        steps = steps or { { position = goal } }
        if stop and stop() or human.Health <= 0 then
            return false
        end
        local planned, again = os.clock(), false
        for _, step in ipairs(steps) do
            local ok
            if step.kind then
                ok = cross(step.kind, human, root, step.position, stop, root.Position)
            else
                ok = walkTo(human, root, step.position, stop)
            end
            if stop and stop() or human.Health <= 0 then
                return false
            end
            if not ok then
                again = true -- stuck: plan again from here
                break
            end
            if os.clock() - planned > REPLAN and beastDistance(root) < BEAST_WATCH then
                again = true -- the beast moved: a new way around it
                break
            end
        end
        if not again and Travel.near(position) then
            return true
        end
    end
    return Travel.near(position)
end

--[[
    Chasing a moving target (the beast's Autofarm). target() gives where it is now, or nil when it is gone; reach is
    how near counts (across the ground, and less than 5 studs up or down). Blatant flies at it without landing in
    between: along the corridors while it is far, straight once it is within CHASE_STRAIGHT, aimed anew every
    CHASE_AIM s or when it has moved CHASE_MOVED studs. Normal walks the NavGrid route (no vents: the beast cannot
    crawl), planned anew the same way, and straight at it when it is close and nothing is between. True when it got
    within reach; it is then standing (Blatant lands there).
]]
local CHASE_AIM, CHASE_MOVED, CHASE_STRAIGHT = 0.8, 6, 20

local function within(target, reach)
    local root = body()
    return root ~= nil and flat(root.Position, target) <= reach and math.abs(root.Position.Y - target.Y) < 5
end

local function clearBetween(a, b)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    local characters = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(characters, player.Character)
        end
    end
    params.FilterDescendantsInstances = characters
    return workspace:Raycast(a, b - a, params) == nil
end

function Travel.chase(target, stop, reach)
    local blatant = Config.get("farm.mode") == "Blatant"
    while true do
        local at = target()
        if not at or (stop and stop()) then
            break
        end
        if within(at, reach) then
            Travel.land()
            return true
        end
        local root, human = body()
        if not root then
            break
        end
        local started = os.clock()
        local function retarget()
            local now = target()
            return not now or (stop and stop()) or within(now, reach) or (now - at).Magnitude > CHASE_MOVED
                or os.clock() - started > CHASE_AIM
        end
        if blatant then
            local goal = standPoint(at)
            fly(flat(root.Position, at) < CHASE_STRAIGHT and { goal } or route(goal), retarget, "go on")
        else
            Travel.land()
            if flat(root.Position, at) < CHASE_STRAIGHT and clearBetween(root.Position, at) then
                walkTo(human, root, at, retarget, false, CHASE_AIM)
            else
                NavLinks.ensure(Facility.map())
                local ok, steps = pcall(NavGrid.plan, root.Position, (Travel.floor(at) or at) + Vector3.new(0, 3, 0),
                    { noVents = true })
                steps = ok and steps or { { position = at } }
                for _, step in ipairs(steps) do
                    local done
                    if step.kind then
                        done = cross(step.kind, human, root, step.position, retarget, root.Position)
                    else
                        done = walkTo(human, root, step.position, retarget)
                    end
                    if not done or retarget() then
                        break
                    end
                end
            end
        end
    end
    Travel.land()
    local at = target()
    return at ~= nil and within(at, reach)
end

-- Goes along steps planned already (NavGrid.plan's steps: floor points, kind = how to cross): Blatant flies them,
-- Normal walks them (doors, windows and vents as on a planned walk). No new search. True when at the last one.
function Travel.along(steps, stop)
    local root, human = body()
    if not root or #steps == 0 then
        return false
    end
    local goal = steps[#steps].position
    if Config.get("farm.mode") == "Blatant" then
        local points = {}
        for _, step in ipairs(steps) do
            table.insert(points, step.position + Vector3.new(0, 3, 0))
        end
        fly(points, stop, false)
    else
        Travel.land()
        for _, step in ipairs(steps) do
            local ok
            if step.kind then
                ok = cross(step.kind, human, root, step.position, stop, root.Position)
            else
                ok = walkTo(human, root, step.position, stop)
            end
            if not ok or (stop and stop()) or human.Health <= 0 then
                break
            end
        end
    end
    return Travel.near(goal + Vector3.new(0, 3, 0), REACH + 1)
end

function Travel.to(position, stop)
    if Travel.near(position) then
        return true
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.fly(position, stop)
        return Travel.near(position, REACH + 1)
    end
    Travel.land() -- a hover left from Blatant: the Humanoid cannot walk in the Physics state
    return pathTo(position, stop)
end

-- A short move: a tween in Blatant, a walk of at most 2 s in Normal.
function Travel.step(position)
    local root, human = body()
    if not root then
        return
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.tween(position)
    else
        walkTo(human, root, position, nil, false, 2)
    end
end

-- Keeps the character on the spot (Blatant tweens back, Normal walks back).
function Travel.hold(position)
    if Travel.near(position, 2.5) then
        return
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.tween(position)
    else
        local root, human = body()
        if root then
            human:MoveTo(position)
        end
    end
end

return Travel
