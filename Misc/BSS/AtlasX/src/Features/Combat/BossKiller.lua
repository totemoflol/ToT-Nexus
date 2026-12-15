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
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")
local TaskManager = require("Core/TaskManager")

local BossKiller = {}

BossKiller.MAX_FIGHT = 360
BossKiller.RETRY_AFTER = 600
local CIRCLE_RADIUS = 12

-- Kill method "Tween" (Atlas's Coconut Crab kill method): an invisible platform is put
-- above the field, the character is flown onto it and stands there while the bees fight;
-- the crab cannot get to it. How Atlas builds it is in its protected part; these numbers
-- were measured in the game (2026-12-15, Coconut Field): the crab only spawns for a player
-- INSIDE its territory (workspace.Territories.CoconutTerritory, a 120 x 53 x 89 box whose
-- top is 47.5 studs above the field's surface), so the character has to stay below the
-- box's top; at 38 studs above the surface the crab spawned, never hurt the character in
-- 48 s (on the ground it took 80 hp in 10 s) and lost about 700 hp/s to the bees.
local PLATFORM_HEIGHT = 38 -- studs above the field's surface
local TERRITORY_MARGIN = 4 -- studs kept between the character's head height and the territory's top
local PLATFORM_SIZE = Vector3.new(40, 1, 40)
-- The flight there must not cross the territory low: the crab spawns for anyone inside the box
-- and killed the character on its way in (a flight at ground height from the hive, first try).
-- So the way in is high: first to a spot APPROACH_DISTANCE studs out from the field's centre, at
-- APPROACH_ABOVE studs over the territory's top, then straight over the platform, then down.
local APPROACH_DISTANCE = 150
local APPROACH_ABOVE = 10
local PLATFORM_TASK = "bossplatform"
local HOLD_DRIFT = 6 -- studs of drift from the spot before the character is flown back

local platformFailed = {} -- boss name -> true once the platform fight did not defeat it (the next one is on foot)

local retryAt = {}

-- Top of the boss's territory box (the part named boss.Territory under workspace.Territories), or nil.
local function territoryTop(boss)
    if not boss.Territory then
        return nil
    end
    local folder = workspace:FindFirstChild("Territories")
    local node = folder and folder:FindFirstChild(boss.Territory)
    local part = node and (node:IsA("BasePart") and node or node:FindFirstChildWhichIsA("BasePart", true))
    return part and (part.Position.Y + part.Size.Y / 2) or nil
end

-- Stands on an invisible platform above `center` until the boss is gone (`continue`
-- returns false), the fight time is over, or the character cannot get there.
local function fightOnPlatform(boss, center, continue)
    local height = PLATFORM_HEIGHT
    local ceiling = territoryTop(boss)
    if ceiling then
        -- the character (3 studs above the platform's top) must stay inside the territory
        height = math.min(height, ceiling - TERRITORY_MARGIN - (PLATFORM_SIZE.Y / 2 + 3) - center.Y)
    end
    local top = center + Vector3.new(0, height, 0)
    local platform = Instance.new("Part")
    platform.Name = "AtlasXPlatform"
    platform.Anchored = true
    platform.CanCollide = true
    platform.Transparency = 1
    platform.Size = PLATFORM_SIZE
    platform.Position = top
    platform.Parent = workspace
    TaskManager:Add(PLATFORM_TASK, platform) -- destroyed on cancel and on unload
    local stand = top + Vector3.new(0, PLATFORM_SIZE.Y / 2 + 3, 0)
    local altitude = (ceiling or (stand.Y + 8)) + APPROACH_ABOVE
    local options = { mode = "Tween", tolerance = 3, label = boss.Name .. " platform", shouldContinue = continue }
    local legs = {}
    local root = Player.root()
    if root then
        local away = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z)
        if away.Magnitude > APPROACH_DISTANCE + 10 then
            legs[#legs + 1] = Vector3.new(center.X, altitude, center.Z) + away.Unit * APPROACH_DISTANCE
        end
    end
    legs[#legs + 1] = Vector3.new(stand.X, altitude, stand.Z)
    legs[#legs + 1] = stand
    for _, leg in ipairs(legs) do
        local arrived, why = Movement.to(leg, options)
        if not arrived then
            if why ~= "cancelled" then
                Logger.warn(boss.Name .. ": could not get onto the platform (" .. tostring(why) .. ")")
            end
            return false
        end
    end
    Logger.info(boss.Name .. ": standing on the platform")
    local started = os.clock()
    while continue() and os.clock() - started < BossKiller.MAX_FIGHT do
        local root = Player.root()
        if root then
            local drift = Vector3.new(root.Position.X - stand.X, 0, root.Position.Z - stand.Z).Magnitude
            if drift > HOLD_DRIFT or root.Position.Y < top.Y - 8 then
                Movement.to(stand, { mode = "Tween", tolerance = 3, shouldContinue = continue })
            end
        end
        task.wait(0.5)
    end
    return true
end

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
    -- Tween method: on a platform above the field. A fight that cannot start, or ends
    -- with the boss still up, makes the next one on foot (the platform is a guess).
    local onPlatform = boss.Method ~= nil and Config.get(boss.Method) == "Tween" and not platformFailed[boss.Name]
    if onPlatform then
        local okPlatform, stood = pcall(fightOnPlatform, boss, center, continue)
        TaskManager:Cancel(PLATFORM_TASK)
        if not okPlatform then
            Logger.warn(boss.Name .. ": platform fight failed (" .. tostring(stood) .. ")")
        end
        if (not okPlatform or not stood or Bosses.isUp(boss)) and Runner.shouldContinue(job) then
            platformFailed[boss.Name] = true
            Logger.warn(boss.Name .. " was not defeated from the platform; the next fight is on foot")
        end
    end
    while not onPlatform and continue() and os.clock() - started < BossKiller.MAX_FIGHT do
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
