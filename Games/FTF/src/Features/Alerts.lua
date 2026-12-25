--[[
    Features/Alerts.lua
    The beast reading (owner, 2026-12-25: "add more beast readings like height and do they have a way to get down, just
    because they are close doesnt mean the user is in danger, and more accurate readings"), and Beast Alert on it.

    Every READ_EVERY s: straight distance, distance across the ground, height (your feet against its feet), how fast it
    comes closer, and whether it can see you (a ray between the heads through anything solid). In the background, while
    it is within PLAN_RANGE across the ground, the route its own body can walk to the floor under you (NavGrid with its
    collision group BEAST_BODY, which the vent blocks stop too, read live): its length and the time it takes at its walk
    speed. No route = it cannot get to you at all (you are up where it cannot climb, or in a vent). Your feet more than
    REACH_UP over that floor (flying, lifted) = it cannot hit you even standing under you.

        Alerts.reading -> nil or {
            name, distance, across, height (+ you are above it), closing (studs/s, + it comes closer), sees,
            walk (studs by its route, nil when not known), eta (s), canReach (true / false / nil unknown),
            above (your feet out of its reach), danger ("Danger" / "Close" / "Safe" / "Can't reach" / "Checking": its
            first route is being planned), text, short }
        Alerts.threat() -> studs the beast really is from the floor under you (its route; across the ground while that
            is not known; math.huge when it has no way there), for the Autofarm's lift
        Alerts.beastDistance -> straight studs or nil (older users)

    Beast Alert: a message when its route to you is within `alert.range` studs (across the ground until a route is
    known), again only after it was 15 studs further. Nothing while it cannot reach you.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local NavGrid = require("Game/NavGrid")
local NavLinks = require("Game/NavLinks")
local Notify = require("UI/Notify")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")

local HYSTERESIS = 15 -- studs
local READ_EVERY = 0.1 -- s
local PLAN_RANGE = 160 -- studs across the ground: no route planned farther away
local PLAN_EVERY = 0.6 -- s between routes while it is within PLAN_RANGE
local ROUTE_STALE = 3 -- s a route counts after it was planned
local KEEP_WHILE_PLANNING = 8 -- s it still counts while the next one is being searched
local REACH_UP = 13 -- studs from a floor to your feet it can still hit: its double jump (about 6.6) + body + hammer; a guess
local DANGER_ETA, CLOSE_ETA = 3, 8 -- s by its route
local TOUCHING = 8 -- studs: this close on the same level is danger, whatever the route says
local CLOSE_ACROSS, CLOSE_LEVEL = 30, 8 -- studs across / up or down: for the lift that is close, whatever its route says (20 until
-- 2026-12-25: the beast came round a corner and was 20 studs away, 1 s, when the lift began)

local Alerts = { beastDistance = nil, beastName = nil, reading = nil }
local warned = false
local route = { at = 0, walk = nil, canReach = nil, floorY = nil, beast = nil, noWay = 0, wayAt = 0 }
local WAY_HOLDS = 5 -- s after a way was found in which "no way" is not believed (seen live: a no-way between two ways)
local NO_WAY_TIMES = 2 -- searches in a row that find no way before it counts (seen live: one alone, then a way again)
local planning = false
local lastAcross, lastAt = nil, nil

local function rayParams(group)
    local skip = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(skip, player.Character)
        end
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = skip
    params.RespectCanCollide = true
    params.CollisionGroup = group
    return params
end

-- The floor under a position (what you would land on), or nil.
local function floorUnder(position)
    local hit = workspace:Raycast(position, Vector3.new(0, -200, 0), rayParams("PLAYERS_BODIES"))
    return hit and hit.Position.Y or nil
end

local function feetOf(character, root)
    local human = character and character:FindFirstChildOfClass("Humanoid")
    -- R6 (both sides, read live): the root's middle is 3 studs over the feet
    return root.Position.Y - (human and human.HipHeight > 0 and human.HipHeight + root.Size.Y / 2 or 3)
end

-- Where you would stand: set by the Autofarm to the flight's spot on its route without the lift. Lifted over a ceiling,
-- the floor under the character is the roof, which the beast never gets onto: asking its way to the roof made the lift
-- end with the beast right below (seen live 2026-12-25, caught at the next computer).
Alerts.landing = nil

local function planRoute(beastRoot, mine, beast)
    planning = true
    local ground = Alerts.landing and Alerts.landing()
    local from, at = beastRoot.Position, ground or mine.Position
    task.spawn(function()
        local floorY = floorUnder(at)
        local walk, canReach = nil, nil
        if floorY then
            NavLinks.ensure(Facility.map())
            local ok, steps, second, cost = pcall(NavGrid.plan, from, Vector3.new(at.X, floorY + 3, at.Z),
                { group = "BEAST_BODY", noVents = true })
            if ok and steps then
                -- its real length (the planner's cost counts a closed door as 24 studs more, a window 16: the beast
                -- gets through them quickly, and the lift waited too long by the cost, seen live)
                local length, last = 0, from
                for _, step in ipairs(steps) do
                    length += (step.position - last).Magnitude
                    last = step.position
                end
                walk, canReach = math.min(length, cost or length), true
            elseif ok and second == "no way there" then
                canReach = false -- searched every place it can walk to: yours is not one of them
            end -- "too far to plan" or an error: not known
        end
        local same = route.beast == beast
        local noWay = canReach == false and (same and route.noWay or 0) + 1 or 0
        local wayAt = canReach and os.clock() or (same and route.wayAt or 0)
        if canReach == false and (noWay < NO_WAY_TIMES or os.clock() - wayAt < WAY_HOLDS) then
            canReach = nil -- not sure yet: the straight distance counts meanwhile
        end
        route = { at = os.clock(), walk = walk, canReach = canReach, floorY = floorY, beast = beast, noWay = noWay,
            wayAt = wayAt }
        planning = false
    end)
end

local function describe(r)
    local where = r.height > 3 and (" %d above it"):format(math.floor(r.height + 0.5))
        or r.height < -3 and (" %d below it"):format(math.floor(-r.height + 0.5)) or ""
    local moving = r.closing > 4 and ", coming" or r.closing < -4 and ", going away" or ""
    local seen = r.sees and ", sees you" or ""
    if r.danger == "Can't reach" then
        local why = r.above and "you are out of its reach" or "no way to you"
        return ("Can't reach you: %s (%d studs%s)"):format(why, math.floor(r.distance), where ~= "" and "," .. where or ""),
            "can't reach"
    end
    if r.danger == "Checking" then
        return ("Checking its way to you (%d studs%s)"):format(math.floor(r.distance), where ~= "" and "," .. where or ""),
            "checking"
    end
    local route = r.walk and ("%d s by its way (%d studs)"):format(math.ceil(r.eta), math.floor(r.walk))
        or ("%d studs across"):format(math.floor(r.across))
    return ("%s: %s%s%s%s"):format(r.danger, route, where ~= "" and "," .. where or "", moving, seen),
        r.walk and ("%d s, %d studs"):format(math.ceil(r.eta), math.floor(r.walk))
            or ("%d studs"):format(math.floor(r.distance))
end

local function read()
    local me = Players.LocalPlayer
    local beast = Facility.beast()
    local mine = Facility.root(me)
    local theirs = beast and Facility.root(beast)
    if not beast or beast == me or not mine or not theirs then
        Alerts.beastDistance, Alerts.beastName, Alerts.reading = nil, beast and beast.DisplayName or nil, nil
        lastAcross, lastAt = nil, nil
        return nil
    end
    local now = os.clock()
    local offset = theirs.Position - mine.Position
    local across = Vector3.new(offset.X, 0, offset.Z).Magnitude
    local closing = 0
    if lastAcross and lastAt and now > lastAt then
        closing = (lastAcross - across) / (now - lastAt)
    end
    lastAcross, lastAt = across, now
    local myFeet, itsFeet = feetOf(me.Character, mine), feetOf(beast.Character, theirs)
    local eyes = theirs.Position + Vector3.new(0, 1.5, 0)
    local sees = workspace:Raycast(eyes, mine.Position + Vector3.new(0, 1.5, 0) - eyes, rayParams("BEAST_BODY")) == nil

    if across <= PLAN_RANGE and not planning and (now - route.at > PLAN_EVERY or route.beast ~= beast) then
        planRoute(theirs, mine, beast)
    end
    -- the last route counts while a new one is searched (a long one takes seconds at a low frame rate), up to KEEP_WHILE_PLANNING
    local age = now - route.at
    local fresh = route.beast == beast and across <= PLAN_RANGE
        and (age < ROUTE_STALE or (planning and age < KEEP_WHILE_PLANNING))
    local walk = fresh and route.walk or nil
    local canReach = fresh and route.canReach
    if not fresh then
        canReach = nil
    end
    local floorY = fresh and route.floorY or nil
    local above = floorY ~= nil and myFeet - floorY > REACH_UP
    local speed = math.max(beast.Character:FindFirstChildOfClass("Humanoid")
        and beast.Character:FindFirstChildOfClass("Humanoid").WalkSpeed or 16, 8)
    local reading = {
        name = beast.DisplayName,
        distance = offset.Magnitude,
        across = across,
        height = myFeet - itsFeet,
        closing = closing,
        sees = sees,
        walk = walk,
        eta = walk and walk / speed or across / speed,
        canReach = canReach,
        above = above,
    }
    local level = math.abs(reading.height) < 4
    local touching = across < TOUCHING and level
    if not fresh and planning and across <= PLAN_RANGE and not touching then
        reading.danger = "Checking" -- its first route is being planned: the straight distance alone says nothing
    elseif (canReach == false or above) and not touching then
        reading.danger = "Can't reach"
    elseif (across < TOUCHING and level) or reading.eta <= DANGER_ETA then
        reading.danger = "Danger"
    elseif reading.eta <= CLOSE_ETA then
        reading.danger = "Close"
    else
        reading.danger = "Safe"
    end
    reading.text, reading.short = describe(reading)
    Alerts.reading = reading
    Alerts.beastDistance, Alerts.beastName = reading.distance, beast.DisplayName
    return reading
end

-- Studs the beast really is from the floor under you, for the lift (see the head of this file).
function Alerts.threat()
    local r = Alerts.reading
    if not r then
        return math.huge
    end
    if r.across < CLOSE_ACROSS and math.abs(r.height) < CLOSE_LEVEL then
        return r.across -- a route can be wrong; this close on about your level is too close
    elseif r.canReach == false then
        return math.huge
    end
    return r.walk or r.across
end

local function step()
    local reading = read()
    local me = Players.LocalPlayer
    if not reading or not Config.get("alert.beast") or Facility.stat(me, "Escaped") == true then
        warned = false
        return
    end
    if reading.danger == "Checking" then
        return -- no alert on the straight distance alone
    end
    local range = Config.get("alert.range")
    local distance = Alerts.threat()
    if not warned and distance <= range then
        warned = true
        Notify.show("Beast nearby", reading.text, 3)
    elseif warned and distance > range + HYSTERESIS then
        warned = false
    end
end

function Alerts.start()
    TaskManager:Loop("alerts", READ_EVERY, step)
end

return Alerts
