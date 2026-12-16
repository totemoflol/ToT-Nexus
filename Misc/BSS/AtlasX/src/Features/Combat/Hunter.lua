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
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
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
local FIGHT_NAMES = { Vicious = "Vicious Bee", Windy = "Windy Bee", Mondo = "Mondo Chick" }

-- Bees in the hive, read at most every 30 s (it walks every hive cell).
local beeCache, beeCacheAt = 0, -math.huge

local function beeCount()
    if os.clock() - beeCacheAt > 30 then
        beeCache, beeCacheAt = Hive.beeCount(), os.clock()
    end
    return beeCache
end

local function findTarget()
    if Config.get("combat.killvicious") then
        -- Gifted ones are always fought; the plain ones unless Gifted Vicious Only is on.
        local gifted = Monsters.find(Data.Monsters.GiftedVicious, Config.get("combat.viciousmin"), Config.get("combat.viciousmax"))
        if gifted[1] then
            return gifted[1], "Vicious"
        end
        if not Config.get("combat.giftedvicious") then
            local found = Monsters.find(Data.Monsters.Vicious, Config.get("combat.viciousmin"), Config.get("combat.viciousmax"))
            if found[1] then
                return found[1], "Vicious"
            end
        end
    end
    if Config.get("combat.killmondochick") and beeCount() >= MONDO_MIN_BEES then
        local found = Monsters.find(Data.Monsters.Mondo)
        if found[1] then
            return found[1], "Mondo"
        end
    end
    if Config.get("combat.killwindy") then
        local found = Monsters.find(Data.Monsters.Windy, Config.get("combat.windymin"), Config.get("combat.windymax"))
        if found[1] then
            return found[1], "Windy"
        end
    end
    return nil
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
    FightItems.begin(FIGHT_NAMES[kind], timeout)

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
            Movement.to(target, { tolerance = 6, shouldContinue = continue })
        else
            Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 2, shouldContinue = continue })
        end
        Input.jump()
        task.wait(0.2)
    end

    FightItems.finish()
    if not Monsters.alive(monster) then
        Logger.success("Defeated " .. monster.Name)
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
        Ready = function()
            return findTarget() ~= nil
        end,
        Run = Hunter.run,
    })
end

return Hunter
