--[[
    Game/Glide.lua
    Flies the equipped glider (a "parachute" in the game's stats) to a spot.

    How the game's glider works (ReplicatedStorage.Parachutes data, the player's
    Controls script, read 2026-12-15):
      * Press jump twice while in the air (the game wants 0.2 s of Freefall and
        two JumpRequests 0.15 s apart): the glider opens. The script puts a
        BodyVelocity named "SteeringVelocity" on the root part and, every 0.1 s,
        sets it to (look.X * Speed, Float, look.Z * Speed). Speed 70 and Float
        -24 for the Glider: a constant 70 studs/s along where the character
        faces and a constant 24 studs/s down. The cannon's own speed is gone
        the moment it opens.
      * Landing (any state but Freefall / Jumping) closes it again.
    So the path is a straight line with a fixed slope (24 down per 70 across),
    steered by turning the character.

    Used by the Red Cannon trip (Game/Movement.lua): the cannon throws the
    character up to an apex near (96, 250, -223); the glider opens there and
    flies to the goal. The goal is usually closer than the slope needs (a field
    lies ~200-500 studs away, the height is 250), so the flight takes a bend: two
    equal legs through a waypoint beside the straight line, sized so that the
    descent ends exactly at the goal. Both sides are checked against the terrain
    and the clearer one is flown.

    Glide.plan(from, goal)        -> plan table (see below) or nil
    Glide.cannonApex()            -> predicted top of the Red Cannon's flight
    Glide.open()                  -> opens the glider (jump twice) in the air
    Glide.fly(goal, options)      -> ok, info | reason; steers until landing
    Glide.stats()                 -> { name, speed, float } of the equipped glider, or nil

    A plan is { reach = bool, landing = Vector3, path = { Vector3, ... },
    length = studs flown, clear = bool, drop = studs to lose }.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Player = require("Game/Player")
local Input = require("Game/Input")
local GameModules = require("Game/GameModules")
local Logger = require("Core/Logger")

local Glide = {}

-- Tunables ------------------------------------------------------------------
local DEFAULT_SPEED = 70 -- studs/s across (Glider)
local DEFAULT_FLOAT = -24 -- studs/s down (Glider)
local ROOT_HEIGHT = 3 -- root part height above the floor it stands on
local CLEARANCE = 12 -- studs of root height above the floor the flight prefers to keep
local HARD_CLEARANCE = 3 -- below this the body would touch the surface
local SAMPLE_STEP = 20 -- studs between terrain samples along a leg
local LANDING_STRETCH = 45 -- studs before the goal that are not checked for clearance
local MARCH_STEP = 12 -- studs per step when finding where a flight would land
local OPEN_TRIES = 5
local OPEN_GAP = 0.26 -- seconds between jump presses (the game wants 0.15)
local STEER_STEP = 0.05
local LEG_REACHED = 7 -- studs from a waypoint that count as there
local FLY_TIMEOUT = 45
local CACHE_SECONDS = 600
local CACHE_LIMIT = 40
local IGNORED_FOLDERS = { "Particles", "Collectibles", "Gadgets", "Stations", "Monsters", "NPCBees", "Bees", "Balloons" }

local ELLIPSE_ANGLES = { 90, -90, 60, -60, 120, -120, 30, -30, 150, -150, 0, 180 }

local cache = {} -- key -> { time, plan }
local cacheCount = 0

-- Equipped glider -----------------------------------------------------------
function Glide.stats()
    local stats = GameModules.stats()
    local name = stats and stats.EquippedParachute
    if type(name) ~= "string" or name == "None" then
        return nil
    end
    local speed, float = DEFAULT_SPEED, DEFAULT_FLOAT
    local module = GameModules.get("Parachutes")
    if module and type(module.Get) == "function" then
        local ok, data = pcall(module.Get, name)
        if ok and type(data) == "table" then
            speed = tonumber(data.Speed) or speed
            float = tonumber(data.Float) or float
        end
    end
    if float >= 0 or speed <= 0 then
        return nil
    end
    return { name = name, speed = speed, float = float }
end

-- Terrain -------------------------------------------------------------------
local rayParams, rayParamsAt = nil, 0
local function params()
    local now = os.clock()
    if not rayParams or now - rayParamsAt > 2 then
        rayParams = RaycastParams.new()
        rayParams.FilterType = Enum.RaycastFilterType.Exclude
        rayParams.RespectCanCollide = true
        local list = {}
        for _, player in ipairs(Services.Players:GetPlayers()) do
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
        rayParams.FilterDescendantsInstances = list
        rayParamsAt = now
    end
    return rayParams
end

-- Height of the first collidable surface below (x, fromY, z), or nil.
local function surfaceY(x, z, fromY)
    local hit = workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -(fromY + 400), 0), params())
    return hit and hit.Position.Y or nil
end

-- Height of the floor at the goal: the goal itself when it is a standing spot.
local function goalHeight(goal)
    local floor = surfaceY(goal.X, goal.Z, goal.Y + 30)
    if floor and math.abs(floor + ROOT_HEIGHT - goal.Y) <= 12 then
        return floor + ROOT_HEIGHT
    end
    return goal.Y
end

local function flat(vector)
    return Vector3.new(vector.X, 0, vector.Z)
end

-- Planning ------------------------------------------------------------------
-- Altitude (root height) of a flight that opens at `from` and has flown `s` studs.
local function altitudeAt(from, s, slope)
    return from.Y - s * slope
end

-- Samples one leg of a flight. `startS` is how far along the whole flight the
-- leg begins, `total` its whole length. Returns hard (samples where the body
-- would touch a surface) and soft (studs short of the preferred clearance,
-- summed). The last LANDING_STRETCH studs are not checked: the flight ends on
-- the ground there.
local function sampleLeg(a, b, startS, total, from, slope)
    local legLength = (flat(b) - flat(a)).Magnitude
    local hard, soft = 0, 0
    if legLength < 1 then
        return hard, soft
    end
    local steps = math.max(1, math.ceil(legLength / SAMPLE_STEP))
    for index = 1, steps do
        local t = index / steps
        local s = startS + legLength * t
        if total - s > LANDING_STRETCH then
            local altitude = altitudeAt(from, s, slope)
            local floor = surfaceY(a.X + (b.X - a.X) * t, a.Z + (b.Z - a.Z) * t, altitude + 60)
            if floor then
                local margin = altitude - (floor + ROOT_HEIGHT)
                if margin < HARD_CLEARANCE then
                    hard += 1
                end
                if margin < CLEARANCE then
                    soft += CLEARANCE - margin
                end
            end
        end
    end
    return hard, soft
end

-- Where a straight flight from `from` along `direction` ends (first surface it
-- meets, or the end of its height).
local function marchLanding(from, direction, slope, maxLength)
    local s = MARCH_STEP
    while s <= maxLength + MARCH_STEP do
        local point = from + direction * s
        local altitude = altitudeAt(from, s, slope)
        local floor = surfaceY(point.X, point.Z, altitude + 60)
        if floor and altitude <= floor + ROOT_HEIGHT then
            return Vector3.new(point.X, floor + ROOT_HEIGHT, point.Z), s
        end
        s += MARCH_STEP
    end
    local ending = from + direction * maxLength
    return Vector3.new(ending.X, altitudeAt(from, maxLength, slope), ending.Z), maxLength
end

function Glide.plan(from, goal, speed, float)
    local stats = (speed and float) and { speed = speed, float = float } or Glide.stats()
    if not stats then
        return nil
    end
    local key = string.format("%d,%d,%d>%d,%d,%d", from.X // 8, from.Y // 8, from.Z // 8, goal.X // 8, goal.Y // 8, goal.Z // 8)
    local cached = cache[key]
    if cached and os.clock() - cached.time < CACHE_SECONDS then
        return cached.plan
    end
    local slope = math.abs(stats.float) / stats.speed -- studs down per stud across
    local goalY = goalHeight(goal)
    local drop = from.Y - goalY
    if drop <= 0 then
        return nil
    end
    local needed = drop / slope -- the flight length that ends exactly at the goal's height
    local offset = flat(goal - from)
    local distance = offset.Magnitude
    local plan
    if distance < 1 then
        return nil
    end
    local direction = offset.Unit
    if distance >= needed * 0.97 then
        -- the goal is at or beyond the reach: straight, ending where the ground meets the slope
        local landing, length = marchLanding(from, direction, slope, math.min(distance, needed))
        local reach = distance <= needed * 1.03 or (landing - Vector3.new(goal.X, landing.Y, goal.Z)).Magnitude < 20
        plan = {
            reach = reach,
            landing = reach and Vector3.new(goal.X, goalY, goal.Z) or landing,
            path = { Vector3.new(goal.X, goalY, goal.Z) },
            length = length,
            drop = drop,
            clear = true,
            straight = true,
        }
        if not reach then
            plan.path = { landing }
        end
    else
        -- too high for a straight glide: two legs through a waypoint W with
        -- |AW| + |WT| = needed (an ellipse around the start and the goal), so
        -- the descent ends exactly at the goal. Waypoints round the ellipse are
        -- tried, beside the line first, and the one with the clearest flight wins.
        local half = needed / 2
        local semiMinor = math.sqrt(math.max(half * half - (distance / 2) ^ 2, 0))
        local middle = from + offset * 0.5
        local perpendicular = Vector3.new(-direction.Z, 0, direction.X)
        local goalPoint = Vector3.new(goal.X, goalY, goal.Z)
        local best
        for _, degrees in ipairs(ELLIPSE_ANGLES) do
            local angle = math.rad(degrees)
            local point = middle + direction * (half * math.cos(angle)) + perpendicular * (semiMinor * math.sin(angle))
            local firstLeg = (flat(point) - flat(from)).Magnitude
            local waypoint = Vector3.new(point.X, altitudeAt(from, firstLeg, slope), point.Z)
            local hard1, soft1 = sampleLeg(from, waypoint, 0, needed, from, slope)
            local hard2, soft2 = sampleLeg(waypoint, goalPoint, firstLeg, needed, from, slope)
            local hard, soft = hard1 + hard2, soft1 + soft2
            local score = hard * 1000 + soft
            if not best or score < best.score then
                best = { score = score, hard = hard, soft = soft, waypoint = waypoint, degrees = degrees }
            end
            if score == 0 then
                break
            end
        end
        plan = {
            reach = true,
            landing = goalPoint,
            path = { best.waypoint, goalPoint },
            length = needed,
            drop = drop,
            clear = best.hard == 0,
            hard = best.hard,
            soft = best.soft,
            angle = best.degrees,
        }
    end
    if cacheCount >= CACHE_LIMIT then
        cache, cacheCount = {}, 0
    end
    cache[key] = { time = os.clock(), plan = plan }
    cacheCount += 1
    return plan
end

-- The top of the Red Cannon's flight: the character leaves the barrel mount at
-- unit(ShootAt - Mount) * Force (read from the cannon's ClientEffect) and
-- rises until gravity has used up the vertical speed. nil without the toy.
function Glide.cannonApex()
    local toys = workspace:FindFirstChild("Toys")
    local cannon = toys and toys:FindFirstChild("Red Cannon")
    local force = cannon and cannon:FindFirstChild("Force")
    local barrel = cannon and cannon:FindFirstChild("Model") and cannon.Model:FindFirstChild("Barrel")
    local backplate = barrel and barrel:FindFirstChild("Backplate")
    local mount = backplate and backplate:FindFirstChild("Mount")
    local aim = backplate and backplate:FindFirstChild("ShootAt")
    if not (force and mount and aim) then
        return nil
    end
    local velocity = (aim.WorldPosition - mount.WorldPosition).Unit * force.Value
    local gravity = workspace.Gravity
    if velocity.Y <= 0 then
        return nil
    end
    local time = velocity.Y / gravity
    local apex = mount.WorldPosition + velocity * time - Vector3.new(0, 0.5 * gravity * time * time, 0)
    return apex, time, velocity
end

-- Opening and flying ----------------------------------------------------------
local function steering()
    local root = Player.root()
    return root and root:FindFirstChild("SteeringVelocity")
end

function Glide.isOpen()
    return steering() ~= nil
end

-- Presses jump until the glider is out. The first press only counts, the
-- second one (0.15 s later, after 0.2 s of Freefall) opens it.
function Glide.open()
    for _ = 1, OPEN_TRIES do
        if steering() then
            return true
        end
        local humanoid = Player.humanoid()
        if not humanoid or not Player.alive() then
            return false
        end
        Input.pressKey(Enum.KeyCode.Space)
        local until_ = os.clock() + OPEN_GAP
        while os.clock() < until_ do
            task.wait(0.03)
            if steering() then
                return true
            end
        end
    end
    return steering() ~= nil
end

local function face(root, heading)
    if heading.Magnitude < 0.001 then
        return
    end
    local position = root.Position
    root.CFrame = CFrame.lookAt(position, position + Vector3.new(heading.X, 0, heading.Z))
end

local function landed(humanoid)
    local state = humanoid:GetState()
    return state == Enum.HumanoidStateType.Running
        or state == Enum.HumanoidStateType.Landed
        or state == Enum.HumanoidStateType.RunningNoPhysics
        or state == Enum.HumanoidStateType.Seated
        or state == Enum.HumanoidStateType.Dead
end

--[[
    Flies to `goal`: opens the glider when it is not out, then steers along the
    plan until the character lands. options.shouldContinue() == false cancels.
    Returns true and { landing, seconds, miss, plan } or false and a reason.
]]
function Glide.fly(goal, options)
    options = options or {}
    local root, humanoid = Player.root(), Player.humanoid()
    if not root or not humanoid then
        return false, "no character"
    end
    local stats = Glide.stats()
    if not stats then
        return false, "no glider equipped"
    end
    local started = os.clock()
    if not Glide.open() then
        return false, "the glider did not open"
    end
    root = Player.root()
    if not root then
        return false, "no character"
    end
    local plan = Glide.plan(root.Position, goal, stats.speed, stats.float)
    if not plan then
        return false, "no glide plan"
    end
    local legs = {}
    for _, point in ipairs(plan.path) do
        legs[#legs + 1] = point
    end
    local goalPoint = Vector3.new(goal.X, goal.Y, goal.Z)
    local leg = 1
    local lastHeading
    while os.clock() - started < FLY_TIMEOUT do
        if options.shouldContinue and not options.shouldContinue() then
            return false, "cancelled"
        end
        root, humanoid = Player.root(), Player.humanoid()
        if not root or not humanoid or not Player.alive() then
            return false, "no character"
        end
        if os.clock() - started > 0.6 and (not steering() or landed(humanoid)) then
            break
        end
        local target = legs[leg] or goalPoint
        local toward = flat(target - root.Position)
        if toward.Magnitude <= LEG_REACHED and leg < #legs then
            leg += 1
            target = legs[leg]
            toward = flat(target - root.Position)
        end
        if toward.Magnitude > 0.5 then
            local heading = toward.Unit
            -- turn only when the heading changed: the game reads the look vector every 0.1 s
            if not lastHeading or heading:Dot(lastHeading) < 0.9998 then
                face(root, heading)
                lastHeading = heading
            end
        end
        task.wait(STEER_STEP)
    end
    root = Player.root()
    local seconds = os.clock() - started
    if not root then
        return false, "no character"
    end
    local miss = (flat(root.Position - goal)).Magnitude
    Logger.info(("Glide: landed %.0f studs from the goal after %.1f s (%s, %d studs planned)"):format(
        miss, seconds, plan.straight and "straight" or "bent", plan.length))
    return true, { landing = root.Position, seconds = seconds, miss = miss, plan = plan }
end

return Glide
