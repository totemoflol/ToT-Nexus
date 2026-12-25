--[[
    Features/Combat/Hunter.lua
    Fights Vicious Bee, Gifted Vicious Bee, Windy Bee and Mondo Chick
    (Atlas combat.killvicious / giftedvicious / killwindy / killmondochick,
    viciousmin/max, windymin/max).

    The player's bees attack monsters near the player, so "fighting" means
    staying close to the monster while dodging. Windy Bee and Mondo Chick: the
    character circles the monster at a short distance and jumps. Optional
    Stingers / Star Saw (Features/Combat/FightItems) and Demon Mask while the
    fight lasts.

    Vicious Bee (huntBee; the fight itself: Features/Combat/ThornFight): dying
    empties the bag, so a bag of BAG % or more is converted first. A fight
    begins with HEALTH_START of the health; when the thorns are winning the
    character flies to another field and comes back once it has healed. A bee
    it cannot get anywhere with is left for a while, longer each time.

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
local BugRun = require("Features/Combat/BugRun")
local ThornFight = require("Features/Combat/ThornFight")
local Convert = require("Features/Farming/Convert")
local FarmState = require("Features/Farming/FarmState")
local Safety = require("Features/Farming/Safety")
local Fields = require("Game/Fields")

local Hunter = {}

local FIGHT_TIMEOUT = 240
local CIRCLE_RADIUS = 9
local MONDO_TIMEOUT = 900 -- Atlas default "mondochicktime" is 15 (minutes)
local MONDO_RADIUS = 14 -- the chick is big; stay a little further out than for bees
local MONDO_MIN_BEES = 25
local MAX_DEATHS = 3
local BAG = 20
local BAG_AGAIN = 300 -- s: asked for once; when it could not be emptied the fight goes on with it
local HEALTH_START = 0.9
local GAIN = 0.05 -- a visit that costs the bee less of its health than this was for nothing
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
local emptied = Util.instanceMap() -- Vicious Bee -> os.clock() the bag was sent home before it
local busy = false -- a Vicious Bee is being fought: neither its health nor ours may call the job off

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
        if found and (busy or Player.healthShare() >= HEALTH_START) then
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

local function healthOf(monster)
    local humanoid = monster:FindFirstChildOfClass("Humanoid")
    return humanoid and humanoid.Health or 0, humanoid and humanoid.MaxHealth or 1
end

local function leaveBee(monster, why)
    local seconds = left:Fail(monster)
    Safety.leaveBee(monster, seconds)
    Logger.warn(("%s: %s; leaving it for %d s"):format(monster.Name, why, seconds))
end

local function huntBee(job, monster)
    local continue = function()
        return Runner.shouldContinue(job) and Config.get("combat.killvicious") == true
    end
    if Player.pollenPercent() >= BAG and Config.get("convert.convertHoney") ~= false
        and os.clock() - (emptied[monster] or -math.huge) > BAG_AGAIN and Convert.convertNow() then
        emptied[monster] = os.clock()
        Logger.info(("%s: converting the bag first, dying would empty it"):format(monster.Name))
        return
    end
    Logger.info("Fighting " .. monster.Name)
    Runner.setStatus("Fighting " .. monster.Name)
    FarmState.setNoConvert("vicious", true)
    local before, full = healthOf(monster)
    local at = Monsters.position(monster)
    local field = ThornFight.field(monster)
    local result, why = ThornFight.run(monster, continue, function()
        FightItems.begin(FIGHT_NAMES.Vicious, MONDO_TIMEOUT) -- a Stinger lasts 30 s
    end)
    local dealt = (before - healthOf(monster)) / full
    if result == "down" then
        Logger.success("Defeated " .. monster.Name)
        if Config.get("combat.bugloot") == true and at then
            Runner.setStatus("Picking up what the Vicious Bee dropped")
            BugRun.collectDrops(job, at)
        end
    elseif result == "hurt" then
        if field then
            Safety.flee(field)
        end
        if dealt < GAIN then
            leaveBee(monster, "its thorns are winning")
        else
            Logger.info(("%s: healing, then on with it (%d%% of its health left)"):format(monster.Name, math.ceil(healthOf(monster) / full * 100)))
        end
        local away = field and Safety.substitute(field)
        local goal = away and away ~= field and Fields.center(away) or Player.hivePosition()
        if goal then
            Movement.to(goal + Vector3.new(0, 3, 0), { mode = "Tween", tolerance = 8, label = "safety", shouldContinue = continue })
        end
    elseif result == "died" then
        leaveBee(monster, "died fighting it")
    elseif result == "no progress" then
        leaveBee(monster, "your bees do it no harm")
    elseif result == "trip" then
        leaveBee(monster, "could not get there (" .. tostring(why) .. ")")
    end
end

function Hunter.run(job)
    local monster, kind = findTarget()
    if not monster then
        return
    end
    if kind == "Vicious" then
        if Config.get("combat.demonmask") then
            Remotes.equip("Demon Mask", "Accessory")
        end
        busy = true
        local ok, err = pcall(huntBee, job, monster)
        busy = false
        FarmState.setNoConvert("vicious", false)
        FightItems.finish()
        local mask = Config.get("combat.demonmask") and Config.get("convert.defaultMask")
        if mask and mask ~= "None" then
            Remotes.equip(mask, "Accessory")
        end
        if not ok then
            error(err, 0)
        end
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
            return busy or findTarget() ~= nil
        end,
        Run = Hunter.run,
    })
end

return Hunter
