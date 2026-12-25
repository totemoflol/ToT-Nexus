--[[
    Features/Combat/ThornFight.lua
    The fight with a Vicious Bee. It chases nobody: it sends thorns up all over its field, and each takes a third of the
    health. Seen live (level 6): about 20 at a time on a grid of 4 studs; a red circle on the ground (Particles
    "WarningDisk", 10 studs wide) for 2 seconds, then the "Thorn" stands there for about 1.5 more (22 studs high, not
    drawn while it is still below). The game's own numbers: hit within 4.5 studs. So the character stands still beside the
    bee, inside the field, and steps out of every circle it stands in, not through a thorn that is up.

        local result = ThornFight.run(monster, continue, arrived)      -- arrived(): called once, beside the bee
            "down"          the bee is gone
            "hurt"          under FLEE of the health: the caller takes the character away
            "died"
            "no progress"   the bees did it no harm for STALLED seconds
            "cancelled"     something else wants the character
            "trip", why     could not get there
        ThornFight.on()     one is going on: the game's effects have to be drawn, the circles come with them

    Seen live 2026-12-25 (28 bees, 5 FPS, level 6): walking round the bee in short legs, as before, got stuck again and
    again and died with a bag of 712k.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Pace = require("Core/Pace")
local Data = require("Game/Data")
local Dodge = require("Game/Dodge")
local Fields = require("Game/Fields")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Player = require("Game/Player")

local ThornFight = {}

local WIDEST = 12 -- a circle wider than this is no thorn (a coconut's)
local ROOM = 7 -- studs from the middle of a circle that are safe: 4.5 and half a body, and a little for a late position
local FAR = 24 -- the bees hardly reach what is farther from the player than this
local LAND = 14 -- the flight ends this far from the bee
local THROUGH = 4.5
local ARRIVED = 1.5
local FLEE = 0.6 -- of full health: seen live, a level 6 took 27, then 60 within a second
local STALLED = 60
local DIRECTIONS = 16
local RINGS = { 4, 7, 10, 14, 18, 24 }

local fighting = false

function ThornFight.on()
    return fighting
end

local function flat(ax, az, bx, bz)
    return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

-- Where a thorn is about to come up or stands: list of positions, and of those that are up already.
local function circles()
    local list, up = {}, {}
    local folder = workspace:FindFirstChild("Particles")
    for _, child in ipairs(folder and folder:GetChildren() or {}) do
        local thorn = child.Name == "Thorn"
        if (thorn or child.Name == "WarningDisk") and child:IsA("BasePart") and child.Size.X <= WIDEST then
            table.insert(list, child.Position)
            if thorn and child.Transparency < 0.5 then
                table.insert(up, child.Position)
            end
        end
    end
    return list, up
end

local function room(x, z, list)
    local least = math.huge
    for _, position in ipairs(list) do
        least = math.min(least, flat(x, z, position.X, position.Z))
    end
    return least
end

-- True when the straight way from (x, z) to (sx, sz) runs into a thorn that is up.
local function blocked(x, z, sx, sz, up)
    for step = 1, 3 do
        local share = step / 4
        if room(x + (sx - x) * share, z + (sz - z) * share, up) < THROUGH then
            return true
        end
    end
    return false
end

-- The nearest safe spot in `area` beside the bee, or the one farthest from all circles.
local function safeSpot(x, z, bee, area, list, up)
    local bestX, bestZ, bestRoom = nil, nil, -1
    for _, radius in ipairs(RINGS) do
        local ringX, ringZ, ringRoom = nil, nil, -1
        for index = 0, DIRECTIONS - 1 do
            local angle = index / DIRECTIONS * 2 * math.pi
            local sx, sz = x + math.cos(angle) * radius, z + math.sin(angle) * radius
            if area.outside(sx, sz) <= 0 and flat(sx, sz, bee.X, bee.Z) <= FAR then
                local free = room(sx, sz, list)
                if free > ringRoom and not blocked(x, z, sx, sz, up) then
                    ringX, ringZ, ringRoom = sx, sz, free
                end
            end
        end
        if ringRoom >= ROOM then
            return ringX, ringZ
        elseif ringRoom > bestRoom then
            bestX, bestZ, bestRoom = ringX, ringZ, ringRoom
        end
    end
    return bestX, bestZ
end

-- The field the bee is in, the ground to stay on and its height.
local function groundOf(bee)
    for _, field in ipairs(Data.Fields) do
        if Fields.contains(field, bee, 10) then
            local area, centre = Dodge.fieldArea(field), Fields.center(field)
            if area and centre then
                return field, area, centre.Y
            end
        end
    end
    return nil, Dodge.circleArea(bee, FAR), bee.Y
end

function ThornFight.field(monster)
    local bee = Monsters.position(monster)
    return bee and (groundOf(bee)) or nil
end

local function healthOf(monster)
    local humanoid = monster:FindFirstChildOfClass("Humanoid")
    return humanoid and humanoid.Health or 0
end

local function approach(monster, bee, area, height, continue)
    -- from the bee towards the middle of the field
    local dx, dz = area.x - bee.X, area.z - bee.Z
    local length = math.max(math.sqrt(dx * dx + dz * dz), 0.01)
    local x, z = bee.X + dx / length * LAND, bee.Z + dz / length * LAND
    local arrived, why = Movement.to(Vector3.new(x, height + 3, z), {
        mode = "Tween",
        tolerance = 6,
        label = monster.Name,
        shouldContinue = continue,
    })
    return arrived, why
end

local function fight(monster, continue, arrived)
    local bee = Monsters.position(monster)
    if not bee then
        return "down"
    end
    local _, area, height = groundOf(bee)
    local moving = false
    local goalX, goalZ
    local least, progressAt = healthOf(monster), Pace.clock()
    local function halt(humanoid, root)
        if moving and humanoid and root then
            humanoid:MoveTo(root.Position)
        end
        moving = false
    end
    while true do
        local humanoid, root = Player.humanoid(), Player.root()
        if not Monsters.alive(monster) then
            halt(humanoid, root)
            return "down"
        elseif not Player.alive() then
            return "died"
        elseif not continue() then
            halt(humanoid, root)
            return "cancelled"
        elseif Player.healthShare() < FLEE then
            halt(humanoid, root)
            return "hurt"
        end
        if healthOf(monster) < least then
            least, progressAt = healthOf(monster), Pace.clock()
        elseif Pace.clock() - progressAt > STALLED then
            halt(humanoid, root)
            return "no progress"
        end
        bee = Monsters.position(monster) or bee
        if humanoid and root then
            local here = root.Position
            if flat(here.X, here.Z, bee.X, bee.Z) > FAR + 25 then -- the first flight, or thrown out
                halt(humanoid, root)
                local there, why = approach(monster, bee, area, height, continue)
                if not there and why ~= "cancelled" and Player.alive() then
                    return "trip", why
                end
            else
                if arrived then
                    arrived()
                    arrived = nil
                end
                local list, up = circles()
                if moving and (room(goalX, goalZ, list) < ROOM or flat(goalX, goalZ, bee.X, bee.Z) > FAR) then
                    goalX = nil -- a new circle where it is going
                end
                if moving and goalX and flat(here.X, here.Z, goalX, goalZ) <= ARRIVED then
                    halt(humanoid, root)
                elseif not (moving and goalX) and (room(here.X, here.Z, list) < ROOM or area.outside(here.X, here.Z) > 0 or flat(here.X, here.Z, bee.X, bee.Z) > FAR) then
                    goalX, goalZ = safeSpot(here.X, here.Z, bee, area, list, up)
                    if not goalX then -- outside the field or far off
                        goalX, goalZ = bee.X, bee.Z
                    end
                    moving = true
                end
                if moving and goalX then
                    humanoid:MoveTo(Vector3.new(goalX, here.Y, goalZ))
                end
            end
        end
        task.wait()
    end
end

function ThornFight.run(monster, continue, arrived)
    fighting = true
    local ok, result, why = pcall(fight, monster, continue, arrived)
    fighting = false
    if not ok then
        error(result, 0)
    end
    return result, why
end

return ThornFight
