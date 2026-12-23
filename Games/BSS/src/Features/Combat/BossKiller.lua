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
    a boss that did not go down is left alone for RETRY_AFTER seconds, one
    whose place could not be reached a little longer each time (`trips`).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Backoff = require("Core/Backoff")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Bosses = require("Game/Bosses")
local Fields = require("Game/Fields")
local Input = require("Game/Input")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")
local Monsters = require("Game/Monsters")
local TaskManager = require("Core/TaskManager")
local FightItems = require("Features/Combat/FightItems")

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
-- Atlas's platform (watched in the game) is the field's own size (120 x 84 for the Coconut Field),
-- so the platform here is too. Standing right above the crab, or following it along its lane, was
-- tried (2026-12-16) and did not speed the fight up: ~750 hp/s either way (Atlas: 2.4-3.8k hp/s,
-- cause not found). Bees and ability tokens stay on the ground whatever the platform does.
local FOLLOW_EDGE = 4 -- studs kept between the character and the platform's edge
local PLATFORM_TASK = "bossplatform"

local platformFailed = {} -- boss name -> true once the platform fight did not defeat it (the next one is on foot)

local MAX_DEATHS = 3
local retryAt = {}
local deaths = {} -- boss name -> deaths since the last win
local trips = Backoff.new(60, 1800) -- boss name -> its place could not be reached

-- The boss itself while it is there.
local function monsterOf(boss)
    return Monsters.find(boss.Name)[1]
end

-- Another player's fight: the monster stands there although the own timer still counts.
local function helping(boss)
    return boss.Help ~= nil and Config.get(boss.Help) == true and monsterOf(boss) ~= nil
end

local function fightable(boss)
    return (Config.get(boss.Flag) == true and Bosses.isUp(boss)) or helping(boss)
end

-- True while the boss sits in its shell (it takes hardly any damage) and Back Off From Shell is on.
local function hiding(boss)
    if not (boss.Shell and Config.get(boss.Shell) == true) then
        return false
    end
    local monster = monsterOf(boss)
    local emote = monster and monster:FindFirstChild("Emote")
    return emote ~= nil and emote.Value == "Hide"
end

-- The trip to `boss` failed: true when the fight is given up for now.
local function tripFailed(boss, why)
    if why == "cancelled" then
        return false
    end
    Logger.warn(("%s: could not get there (%s); trying again in %d s"):format(boss.Name, tostring(why), trips:Fail(boss.Name)))
    return true
end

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
-- Returns whether it stood there and, when not, whether the place cannot be reached at all.
local function fightOnPlatform(boss, center, continue)
    local height = PLATFORM_HEIGHT
    local ceiling = territoryTop(boss)
    if ceiling then
        -- the character (3 studs above the platform's top) must stay inside the territory
        height = math.min(height, ceiling - TERRITORY_MARGIN - (PLATFORM_SIZE.Y / 2 + 3) - center.Y)
    end
    local top = center + Vector3.new(0, height, 0)
    local size = PLATFORM_SIZE
    local zone = boss.Field and Fields.zone(boss.Field)
    if boss.Platform then
        top, size = boss.Platform.Position, boss.Platform.Size
    elseif zone then
        size = Vector3.new(zone.Size.X, 1, zone.Size.Z) -- the field's own size, like Atlas
    end
    local platform = Instance.new("Part")
    platform.Name = "AtlasXPlatform"
    platform.Anchored = true
    platform.CanCollide = true
    platform.Transparency = 1
    platform.Size = size
    platform.Position = top
    platform.Parent = workspace
    TaskManager:Add(PLATFORM_TASK, platform) -- destroyed on cancel and on unload
    local standY = top.Y + size.Y / 2 + 3

    -- A point on the platform above (x, z), kept FOLLOW_EDGE inside its edge.
    local function onPlatform(x, z)
        local halfX, halfZ = size.X / 2 - FOLLOW_EDGE, size.Z / 2 - FOLLOW_EDGE
        return Vector3.new(
            math.clamp(x, top.X - halfX, top.X + halfX),
            standY,
            math.clamp(z, top.Z - halfZ, top.Z + halfZ)
        )
    end

    local stand = onPlatform(top.X, top.Z) -- the middle of the platform
    local options = { mode = "Tween", tolerance = 3, label = boss.Name .. " platform", shouldContinue = continue }
    local legs = { stand }
    if not boss.Platform then
        table.insert(legs, 1, Vector3.new(stand.X, center.Y + 3, stand.Z)) -- on the field under it, then up onto it
    end
    local aside = boss.Aside and onPlatform(stand.X + boss.Aside.X, stand.Z + boss.Aside.Z)
    for _, leg in ipairs(legs) do
        local arrived, why = Movement.to(leg, options)
        if not arrived then
            if why == "zone locked" or why == "sent back by the game" then
                return false, tripFailed(boss, why)
            elseif why ~= "cancelled" then
                Logger.warn(boss.Name .. ": could not get onto the platform (" .. tostring(why) .. ")")
            end
            return false
        end
    end
    trips:Clear(boss.Name)
    Logger.info(boss.Name .. ": standing on the platform")
    FightItems.begin(boss.Name, BossKiller.MAX_FIGHT)
    local started = os.clock()
    while continue() and os.clock() - started < BossKiller.MAX_FIGHT do
        local root, humanoid = Player.root(), Player.humanoid()
        if root and humanoid then
            if root.Position.Y < top.Y - 8 or math.abs(root.Position.X - top.X) > size.X / 2 + 6 or math.abs(root.Position.Z - top.Z) > size.Z / 2 + 6 then
                -- fell off or was thrown off: back up
                Movement.to(stand, { mode = "Tween", tolerance = 3, shouldContinue = continue })
            elseif aside then
                local spot = hiding(boss) and aside or stand
                if Movement.distanceTo(spot) > 6 then
                    Movement.to(spot, { mode = "Tween", tolerance = 3, quiet = true, shouldContinue = continue })
                end
            end
        end
        task.wait(0.5)
    end
    return true
end

local function wanted(boss)
    return not trips:Waiting(boss.Name) and os.clock() >= (retryAt[boss.Name] or 0) and fightable(boss)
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
        return Runner.shouldContinue(job) and fightable(boss)
    end
    local angle = 0
    -- Tween method: on a platform above the field. A fight that cannot start, or ends
    -- with the boss still up, makes the next one on foot (the platform is a guess).
    local onPlatform = boss.Method ~= nil and Config.get(boss.Method) == "Tween" and not platformFailed[boss.Name]
    local gaveUp = false
    if onPlatform then
        local okPlatform, stood, unreachable = pcall(fightOnPlatform, boss, center, continue)
        gaveUp = okPlatform and unreachable == true
        TaskManager:Cancel(PLATFORM_TASK)
        if not okPlatform then
            Logger.warn(boss.Name .. ": platform fight failed (" .. tostring(stood) .. ")")
        end
        if not gaveUp and (not okPlatform or not stood or fightable(boss)) and Runner.shouldContinue(job) then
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
        local aside = boss.Aside and hiding(boss)
        if aside then
            target = center + boss.Aside
        end
        if not aside and Movement.distanceTo(center) > 60 then
            local arrived, why = Movement.to(target, { tolerance = 6, label = boss.Name, shouldContinue = continue })
            if not arrived and tripFailed(boss, why) then
                gaveUp = true
                break
            end
        else
            trips:Clear(boss.Name)
            FightItems.begin(boss.Name, BossKiller.MAX_FIGHT) -- once it is near: a Stinger lasts 30 s
            Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 3, shouldContinue = continue })
        end
        Input.jump()
        task.wait(0.3)
    end

    FightItems.finish()
    if not fightable(boss) then
        deaths[boss.Name] = nil
        Logger.success("Defeated " .. boss.Name)
    elseif not gaveUp and not Player.alive() then
        deaths[boss.Name] = (deaths[boss.Name] or 0) + 1
        if deaths[boss.Name] >= MAX_DEATHS then
            deaths[boss.Name] = nil
            retryAt[boss.Name] = os.clock() + BossKiller.RETRY_AFTER
            Logger.warn(("%s: died %d times; leaving it for %d min"):format(boss.Name, MAX_DEATHS, BossKiller.RETRY_AFTER // 60))
        end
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
        TripPauseMax = 0, -- each boss waits by itself (trips)
        Ready = function()
            return BossKiller.next() ~= nil
        end,
        Run = BossKiller.run,
    })
end

return BossKiller
