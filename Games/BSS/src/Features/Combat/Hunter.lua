--[[
    Features/Combat/Hunter.lua
    Fights Vicious Bee, Gifted Vicious Bee, Windy Bee and Mondo Chick
    (Atlas combat.killvicious / giftedvicious / killwindy / killmondochick,
    viciousmin/max, windymin/max).

    The player's bees attack monsters near the player, so "fighting" means
    staying close to the monster while dodging: the character circles the
    monster at a short distance and jumps. Optional Stingers / Star Saw
    (Features/Combat/FightItems) and Demon Mask while the fight lasts.

    Gifted Vicious Only: Atlas goes through the types "vicious" and
    "giftedvicious" and skips the plain one when the option is on (handler 33).
    Mondo Chick (Lvl 8) stands on Mountain Top Field; Atlas hunts it only with
    25 or more bees. The character travels there like to any fight and keeps
    moving and jumping to stay out of its attacks.

    A monster the character cannot get to, that is still up after the time for
    a fight, or that killed the player MAX_DEATHS times is left alone for a
    while (`left`), so one Vicious Bee never keeps the farm waiting.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Backoff = require("Core/Backoff")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local Data = require("Game/Data")
local Player = require("Game/Player")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")
local Input = require("Game/Input")
local Hive = require("Game/Hive")
local FightItems = require("Features/Combat/FightItems")

local Hunter = {}

local FIGHT_TIMEOUT = 240
local CIRCLE_RADIUS = 9
local MONDO_TIMEOUT = 900 -- Atlas default "mondochicktime" is 15 (minutes)
local MONDO_RADIUS = 14 -- the chick is big; stay a little further out than for bees
local MONDO_MIN_BEES = 25
local MAX_DEATHS = 3
local FIGHT_NAMES = { Vicious = "Vicious Bee", Windy = "Windy Bee", Mondo = "Mondo Chick" }

-- Bees in the hive, read at most every 30 s (it walks every hive cell).
local beeCache, beeCacheAt = 0, -math.huge

local function beeCount()
    if os.clock() - beeCacheAt > 30 then
        beeCache, beeCacheAt = Hive.beeCount(), os.clock()
    end
    return beeCache
end

local left = Backoff.new(60, 900) -- monster -> left alone for a while
local deaths = Util.instanceMap() -- monster -> deaths while fighting it

-- The first monster called `name` that is worth going for.
local function firstOf(name, minLevel, maxLevel)
    for _, monster in ipairs(Monsters.find(name, minLevel, maxLevel)) do
        if not left:Waiting(monster) then
            return monster
        end
    end
    return nil
end

local function findTarget()
    if Config.get("combat.killvicious") then
        -- Gifted ones are always fought; the plain ones unless Gifted Vicious Only is on.
        local lowest, highest = Config.get("combat.viciousmin"), Config.get("combat.viciousmax")
        local found = firstOf(Data.Monsters.GiftedVicious, lowest, highest)
        if not found and not Config.get("combat.giftedvicious") then
            found = firstOf(Data.Monsters.Vicious, lowest, highest)
        end
        if found then
            return found, "Vicious"
        end
    end
    if Config.get("combat.killmondochick") and beeCount() >= MONDO_MIN_BEES then
        local found = firstOf(Data.Monsters.Mondo)
        if found then
            return found, "Mondo"
        end
    end
    if Config.get("combat.killwindy") then
        local found = firstOf(Data.Monsters.Windy, Config.get("combat.windymin"), Config.get("combat.windymax"))
        if found then
            return found, "Windy"
        end
    end
    return nil
end

local function leave(monster, why)
    Logger.warn(("%s: %s; leaving it for %d s"):format(monster.Name, why, left:Fail(monster)))
end

function Hunter.run(job)
    local monster, kind = findTarget()
    if not monster then
        return
    end
    Logger.info("Fighting " .. monster.Name)
    Runner.setStatus("Fighting " .. monster.Name)

    if Config.get("combat.demonmask") then
        Remotes.equip("Demon Mask", "Accessory")
    end
    local timeout = kind == "Mondo" and MONDO_TIMEOUT or FIGHT_TIMEOUT
    local radius = kind == "Mondo" and MONDO_RADIUS or CIRCLE_RADIUS

    local started = os.clock()
    local angle = 0
    local continue = function()
        return Runner.shouldContinue(job) and Monsters.alive(monster)
    end

    while continue() and os.clock() - started < timeout do
        local center = Monsters.position(monster)
        if not center then
            break
        end
        angle += math.pi / 3
        local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
        local groundY = kind == "Windy" and (Player.position() or center).Y or center.Y
        local target = Vector3.new(center.X + offset.X, groundY, center.Z + offset.Z)
        if Movement.distanceTo(center) > 40 then
            local arrived, why = Movement.to(target, { tolerance = 6, label = monster.Name, shouldContinue = continue })
            if not arrived and why ~= "cancelled" then
                leave(monster, "could not get there (" .. tostring(why) .. ")")
                break
            end
        else
            FightItems.begin(FIGHT_NAMES[kind], timeout) -- once it is near: a Stinger lasts 30 s
            Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 2, shouldContinue = continue })
        end
        Input.jump()
        task.wait(0.2)
    end

    FightItems.finish()
    if not Monsters.alive(monster) then
        Logger.success("Defeated " .. monster.Name)
    elseif not Player.alive() then
        deaths[monster] = (deaths[monster] or 0) + 1
        if deaths[monster] >= MAX_DEATHS then
            deaths[monster] = nil
            leave(monster, ("died %d times"):format(MAX_DEATHS))
        end
    elseif os.clock() - started >= timeout then
        leave(monster, "still up after " .. timeout .. " s")
    end
    if Config.get("combat.demonmask") then
        local mask = Config.get("convert.defaultMask")
        if mask and mask ~= "None" then
            Remotes.equip(mask, "Accessory")
        end
    end
end

function Hunter.init()
    Runner.register({
        Name = "Hunting",
        Priority = 70,
        TripPauseMax = 0, -- each monster waits by itself (left)
        Ready = function()
            return findTarget() ~= nil
        end,
        Run = Hunter.run,
    })
end

return Hunter
