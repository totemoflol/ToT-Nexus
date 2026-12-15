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
    character up to a top near (14, 250, -85) (measured live: the throw slows
    down on the way, so the top is not where a plain ballistic arc would put it);
    the glider opens there and flies to the goal. The goal is usually closer than
    the slope needs (a field lies ~200-500 studs away, the height is 250), so the
    flight takes a bend: two legs through a waypoint with |start-waypoint| +
    |waypoint-goal| = the length the descent needs, so it ends exactly at the
    goal. Waypoints round that ellipse are checked against the terrain and the
    clearest one is flown.

    Glide.plan(from, goal)        -> plan table (see below) or nil
    Glide.CANNON_APEX             -> top of the Red Cannon's flight (measured)
    Glide.arm()                   -> the first of the two jump presses
    Glide.open()                  -> opens the glider (jump twice) in the air
    Glide.fly(goal, options)      -> ok, info | reason; steers until landing
    Glide.stats()                 -> { name, speed, float } of the equipped glider, or nil
    Glide.shortcuts(start, steps, walkSpeed, yield) -> steps with glides in them, info (a walk that goes downhill)
    Glide.descend(goal, options)  -> jumps if on the ground, opens the glider, flies to goal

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
local BODY = Vector3.new(6, 8, 6) -- the swept box: character, glider and a margin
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

-- Sweeps the body box along one leg (`a` to `b`), leaving out the last `trim`
-- studs of the flight (it ends on the ground there). Returns the distance along
-- the leg to the first thing hit and what it is, or nil when the leg is free.
local function castLeg(a, b, trim)
    local vector = b - a
    local length = vector.Magnitude - (trim or 0)
    if length < 1 then
        return nil
    end
    local hit = workspace:Blockcast(CFrame.new(a), BODY, vector.Unit * length, params())
    if hit then
        return (hit.Position - a).Magnitude, hit.Instance
    end
    return nil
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
        return cached.plan, true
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
        else
            local hit, what = castLeg(from, plan.path[1], LANDING_STRETCH)
            if hit then
                plan.clear = false
                plan.blocker = what and what:GetFullName() or "?"
            end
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
            -- how far the flight gets before it meets something (the whole length when free)
            local flown, blocker = needed, nil
            local hit1, what1 = castLeg(from, waypoint, 0)
            if hit1 then
                flown, blocker = hit1, what1
            else
                local hit2, what2 = castLeg(waypoint, goalPoint, LANDING_STRETCH)
                if hit2 then
                    flown, blocker = (waypoint - from).Magnitude + hit2, what2
                end
            end
            if not best or flown > best.flown then
                best = { flown = flown, blocker = blocker, waypoint = waypoint, degrees = degrees }
            end
            if not blocker then
                break
            end
        end
        plan = {
            reach = true,
            landing = goalPoint,
            path = { best.waypoint, goalPoint },
            length = needed,
            drop = drop,
            clear = best.blocker == nil,
            blocker = best.blocker and best.blocker:GetFullName() or nil,
            angle = best.degrees,
        }
    end
    if cacheCount >= CACHE_LIMIT then
        cache, cacheCount = {}, 0
    end
    cache[key] = { time = os.clock(), plan = plan }
    cacheCount += 1
    return plan, false
end

-- The top of the Red Cannon's flight, measured live (the character leaves the
-- barrel at about (216, 293, -364) studs/s and is slowed on the way up; vertical
-- speed is zero 1.65 s after the throw).
Glide.CANNON_APEX = Vector3.new(14, 250, -85)

-- Opening and flying ----------------------------------------------------------
local function steering()
    local root = Player.root()
    return root and root:FindFirstChild("SteeringVelocity")
end

function Glide.isOpen()
    return steering() ~= nil
end

-- The first jump press: the game counts presses and opens on the second one, so
-- sending this a little before the top of a throw lets open() act at once.
function Glide.arm()
    return Input.pressKey(Enum.KeyCode.Space)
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

-- Gliding down a walk ----------------------------------------------------------
-- A walk that goes downhill (a ledge, a cliff, a field on a lower level) can be
-- flown instead: the descent takes drop / |Float| seconds (24 studs/s down) however
-- far it goes sideways, so a long way down is much quicker than the walk. The
-- planned walk is cut into nodes (the start, its steps and a point every
-- INTERIOR_STEP studs between them); a glide edge joins two nodes when the lower
-- is within the reach of the higher (a bend burns the excess, see plan), the flight
-- between them is clear and it is faster than walking. The fastest chain wins.
local LAUNCH_RISE = 5 -- studs above the root the glider opens (after a jump)
local MIN_DROP = 30
local MIN_SAVING = 1.5 -- seconds a glide has to save to be used
local MIN_SIDEWAYS = 10
local PREP_GROUND = 1.0 -- seconds to jump and open the glider from the ground
local INTERIOR_STEP = 30
local MAX_PLANS = 24 -- flights checked per walk
local SLICE = 0.004 -- seconds of planning before the frame is given back
local SHORTCUT_CACHE_SECONDS = 600
local shortcutCache, shortcutCount = {}, 0
local JUMP_COST = 0.3 -- seconds a jump step costs a walker
local FLIGHT_START = 0.7 -- seconds a recorded flight (jump) takes

local function flatDistance(a, b)
    return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
end

local function planYield(yieldFn)
    if yieldFn and yieldFn() == false then
        return false
    end
    return true
end

--[[
    steps: the planned walk ({ position, jump?, landing?, transport?, route? }).
    Returns a new list with glide steps ({ position = launch, glide = { goal } },
    each followed by a plain step at the landing) and { glides, saved } -- or nil
    when no glide saves enough. A glider has to be equipped.
]]
local function shortcutKey(start, steps, stats)
    local last = steps[#steps].position
    return string.format("%d,%d,%d>%d,%d,%d#%d:%s", start.X // 6, start.Y // 6, start.Z // 6, last.X // 6, last.Y // 6, last.Z // 6, #steps, stats.name)
end

function Glide.shortcuts(start, steps, walkSpeed, yieldFn)
    local stats = Glide.stats()
    if not stats or #steps == 0 or not walkSpeed or walkSpeed <= 0 then
        return nil
    end
    local key = shortcutKey(start, steps, stats)
    local memo = shortcutCache[key]
    if memo and os.clock() - memo.time < SHORTCUT_CACHE_SECONDS then
        if memo.steps then
            return table.clone(memo.steps), memo.info
        end
        return nil
    end
    local result, info = Glide.shortcutsUncached(start, steps, walkSpeed, yieldFn, stats)
    if shortcutCount >= 40 then
        shortcutCache, shortcutCount = {}, 0
    end
    shortcutCache[key] = { time = os.clock(), steps = result and table.clone(result) or nil, info = info }
    shortcutCount += 1
    return result, info
end

function Glide.shortcutsUncached(start, steps, walkSpeed, yieldFn, stats)
    local slope = math.abs(stats.float) / stats.speed

    -- Nodes along the walk -------------------------------------------------------
    local nodes = { { pos = start, nextStep = 1, time = 0, launch = true, land = false } }
    local previousPos, previousStep, clock = start, nil, 0
    for index, step in ipairs(steps) do
        local flightBefore = previousStep ~= nil and (previousStep.jump or previousStep.transport ~= nil)
        local length = (step.position - previousPos).Magnitude
        if step.transport then
            clock += 1e6 -- no glide goes across a trip by cannon
        elseif flightBefore then
            clock += FLIGHT_START + length / walkSpeed
        else
            -- interior nodes on a plain walking segment
            local pieces = math.floor(length / INTERIOR_STEP)
            for piece = 1, pieces do
                local t = piece * INTERIOR_STEP / length
                if t < 0.97 then
                    local x = previousPos.X + (step.position.X - previousPos.X) * t
                    local z = previousPos.Z + (step.position.Z - previousPos.Z) * t
                    local y = previousPos.Y + (step.position.Y - previousPos.Y) * t
                    local floor = surfaceY(x, z, y + 25)
                    if floor and math.abs(floor + ROOT_HEIGHT - y) <= 12 then
                        y = floor + ROOT_HEIGHT
                    end
                    nodes[#nodes + 1] = {
                        pos = Vector3.new(x, y, z), nextStep = index, launch = true, land = true,
                        time = clock + length * t / walkSpeed,
                    }
                end
            end
            clock += length / walkSpeed
        end
        if step.jump then
            clock += JUMP_COST
        end
        nodes[#nodes + 1] = {
            pos = step.position, nextStep = index + 1, time = clock,
            launch = not step.jump and not step.transport and not flightBefore,
            land = not step.jump and not step.transport,
            cannon = step.transport ~= nil,
        }
        previousPos, previousStep = step.position, step
    end

    -- Candidate glide edges, best saving first -----------------------------------
    local candidates = {}
    for a = 1, #nodes - 1 do
        local launch = nodes[a]
        if launch.launch then
            for b = a + 1, #nodes do
                local landing = nodes[b]
                if landing.cannon then
                    break
                end
                if landing.land then
                    local from = launch.pos + Vector3.new(0, LAUNCH_RISE, 0)
                    local drop = from.Y - landing.pos.Y
                    local across = flatDistance(launch.pos, landing.pos)
                    if drop >= MIN_DROP and across >= MIN_SIDEWAYS and across <= drop / slope * 0.97 then
                        local time = drop / math.abs(stats.float) + PREP_GROUND
                        local saving = (landing.time - launch.time) - time
                        if saving >= MIN_SAVING then
                            candidates[#candidates + 1] = { a = a, b = b, saving = saving, time = time, from = from }
                        end
                    end
                end
            end
        end
    end
    if #candidates == 0 then
        return nil
    end
    table.sort(candidates, function(x, y)
        return x.saving > y.saving
    end)

    -- Check the flights (the Blockcast plans), at most MAX_PLANS of them ----------
    local valid = {}
    local sliceStart = os.clock()
    for index = 1, math.min(#candidates, MAX_PLANS) do
        local edge = candidates[index]
        local plan, wasCached = Glide.plan(edge.from, nodes[edge.b].pos, stats.speed, stats.float)
        if plan and plan.reach and plan.clear then
            valid[#valid + 1] = edge
        end
        if not wasCached and os.clock() - sliceStart >= SLICE then
            if not planYield(yieldFn) then
                return nil
            end
            sliceStart = os.clock()
        end
    end
    if #valid == 0 then
        return nil
    end

    -- Fastest chain: walk node to node, or glide along a valid edge ---------------
    local best, via = { [1] = 0 }, {}
    local into = {}
    for _, edge in ipairs(valid) do
        into[edge.b] = into[edge.b] or {}
        table.insert(into[edge.b], edge)
    end
    for b = 2, #nodes do
        best[b] = best[b - 1] + (nodes[b].time - nodes[b - 1].time)
        for _, edge in ipairs(into[b] or {}) do
            local cost = best[edge.a] + edge.time
            if cost < best[b] - 0.05 then
                best[b], via[b] = cost, edge
            end
        end
    end
    local chosen, node = {}, #nodes
    while node > 1 do
        local edge = via[node]
        if edge then
            table.insert(chosen, 1, edge)
            node = edge.a
        else
            node -= 1
        end
    end
    if #chosen == 0 then
        return nil
    end

    -- Rebuild the steps ---------------------------------------------------------
    local out, copied, saved = {}, 1, 0
    for _, edge in ipairs(chosen) do
        local launch, landing = nodes[edge.a], nodes[edge.b]
        for index = copied, launch.nextStep - 1 do
            out[#out + 1] = steps[index]
        end
        out[#out + 1] = { position = launch.pos, jump = false, glide = { goal = landing.pos } }
        out[#out + 1] = { position = landing.pos, jump = false }
        copied = landing.nextStep
        saved += (landing.time - launch.time) - edge.time
    end
    for index = copied, #steps do
        out[#out + 1] = steps[index]
    end
    return out, { glides = #chosen, saved = saved }
end

-- Takes off if needed (a jump) and flies to `goal`: for a glide step of a walk.
function Glide.descend(goal, options)
    local humanoid = Player.humanoid()
    if not humanoid then
        return false, "no character"
    end
    if humanoid.FloorMaterial ~= Enum.Material.Air then
        -- the first jump press (the game counts it) and a little time in the air
        Input.pressKey(Enum.KeyCode.Space)
        local until_ = os.clock() + 1.2
        while os.clock() < until_ do
            task.wait(0.03)
            humanoid = Player.humanoid()
            if not humanoid or humanoid:GetState() == Enum.HumanoidStateType.Freefall then
                break
            end
        end
    end
    return Glide.fly(goal, options)
end

return Glide
