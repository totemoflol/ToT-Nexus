--[[
    Features/Combat/BossKiller.lua
    Fights the timed bosses (Combat tab): Stump Snail, Coconut Crab, Tunnel
    Bear, King Beetle and Commando Chick.

    Follows the outline of Atlas's readable boss handlers (Stump Snail
    handler 108, Tunnel Bear 106): skip a boss while its spawner's timer is
    counting (Game/Bosses.lua), put on the Demon Mask when "Auto Demon Mask"
    is on and the boss is in the Demon Mask Whitelist (an empty whitelist
    means every boss), go to where it spawns and stay there, moving around
    and jumping, while the bees fight it. The fight ends when the timer
    starts counting again (the boss is down) or after MAX_FIGHT seconds;
    a boss that did not go down is left alone for RETRY_AFTER seconds.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Bosses = require("Game/Bosses")
local Fields = require("Game/Fields")
local Input = require("Game/Input")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")

local BossKiller = {}

BossKiller.MAX_FIGHT = 360
BossKiller.RETRY_AFTER = 600
local CIRCLE_RADIUS = 12

local retryAt = {}

local function wanted(boss)
    return Config.get(boss.Flag) == true and Bosses.isUp(boss) and os.clock() >= (retryAt[boss.Name] or 0)
end

function BossKiller.next()
    for _, boss in ipairs(Bosses.List) do
        if wanted(boss) then
            return boss
        end
    end
    return nil
end

local function wearDemonMask(boss)
    if not Config.get("combat.demonmask") then
        return false
    end
    local whitelist = Config.get("combat.dmwhitelist")
    local listed = type(whitelist) ~= "table" or next(whitelist) == nil or whitelist[boss.Name] == true
    if listed then
        Remotes.equip("Demon Mask", "Accessory")
    end
    return listed
end

local function arena(boss)
    if boss.Field and Fields.zone(boss.Field) then
        return Fields.center(boss.Field), boss.Field
    end
    return Bosses.spawnerPosition(boss), nil
end

function BossKiller.run(job)
    local boss = BossKiller.next()
    if not boss then
        return
    end
    local center, field = arena(boss)
    if not center then
        Logger.warn(boss.Name .. ": spawner not found")
        retryAt[boss.Name] = os.clock() + BossKiller.RETRY_AFTER
        return
    end
    Logger.info("Fighting " .. boss.Name)
    Runner.setStatus("Fighting " .. boss.Name)
    local masked = wearDemonMask(boss)

    local started = os.clock()
    local continue = function()
        return Runner.shouldContinue(job) and Bosses.isUp(boss)
    end
    local angle = 0
    while continue() and os.clock() - started < BossKiller.MAX_FIGHT do
        local target
        if field then
            target = Fields.randomPoint(field, 6) or center
        else
            angle += math.pi / 3
            target = center + Vector3.new(math.cos(angle) * CIRCLE_RADIUS, 0, math.sin(angle) * CIRCLE_RADIUS)
        end
        if Movement.distanceTo(center) > 60 then
            Movement.to(target, { tolerance = 6, shouldContinue = continue })
        else
            Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 3, shouldContinue = continue })
        end
        Input.jump()
        task.wait(0.3)
    end

    if not Bosses.isUp(boss) then
        Logger.success("Defeated " .. boss.Name)
    elseif os.clock() - started >= BossKiller.MAX_FIGHT then
        Logger.warn(boss.Name .. " was not defeated; trying again later")
        retryAt[boss.Name] = os.clock() + BossKiller.RETRY_AFTER
    end
    if masked then
        local mask = Config.get("convert.defaultMask")
        if mask and mask ~= "None" then
            Remotes.equip(mask, "Accessory")
        end
    end
end

function BossKiller.init()
    Runner.register({
        Name = "Boss",
        Priority = 68,
        Ready = function()
            return BossKiller.next() ~= nil
        end,
        Run = BossKiller.run,
    })
end

return BossKiller
