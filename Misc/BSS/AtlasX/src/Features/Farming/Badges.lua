--[[
    Features/Farming/Badges.lua
    Farm Badges: collects finished Badge Bearers Guild badges and farms the
    field whose next badge is closest to done.

    How the game's badges work (read from ReplicatedStorage.Badges, Gui/BadgeMenu
    and ClientScripts/Listeners/BadgeListener):
        Badges.GetSets()            name -> set { Count = 5 tiers, Task, Bonus }
        Badges.GetSetData(name, stats)
            -> { NextTier, CurrentAmount, GoalAmount, Collectible, Task, ... };
               NextTier is nil once all tiers are owned
        A tier is earned by a running stat (pollen collected in one field,
        honey made, quests done, playtime ...). When the stat reaches the goal
        the menu bar becomes clickable ("Press To Collect"), and the click is
        Events.ClientCall("BadgeEvent", "Collect", <set name>). The server
        checks the goal itself, then raises stats.Badges[name] and fires
        BadgeEvent back (BadgeListener updates the stat cache).
        The collect call works from anywhere; nothing has to be walked to.
    Field badges are the sets whose Task is "Collect Pollen" with a Zone (the
    zone name is a workspace.FlowerZones part, e.g. "Stump Field").

    ToT Hub flow (Atlas keeps this logic in its protected part, so this is
    ToT Hub's own design):
      * every UPDATE_INTERVAL seconds: collect every finished badge, then pick
        the field badge with the least pollen still to collect and send
        Autofarm there through FarmState (priority below quests and sprouts);
      * fields the game keeps throwing the character out of (too few bees, see
        Movement) are skipped until the lock ends;
      * with no field badge left the override is cleared and Autofarm returns
        to the Farming tab's fields.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local FarmState = require("Features/Farming/FarmState")
local Fields = require("Game/Fields")
local GameModules = require("Game/GameModules")
local Movement = require("Game/Movement")

local Badges = {}

local SOURCE = "badges"
local OVERRIDE_PRIORITY = 15 -- quests use 20, sprouts 40
local UPDATE_INTERVAL = 8 -- seconds between scans
local COLLECT_SPACING = 0.6 -- seconds between two collect calls
local CONFIRM_WAIT = 1.2 -- seconds to wait for the server to raise the tier
local FAIL_BACKOFF = 120 -- seconds before a badge that did not collect is tried again

local current = nil -- { name, field, remaining } while a field badge is being farmed
local statusText = "Farm Badges is off"
local collecting = false
local retryAt = {} -- badge name -> os.clock() after which it may be collected again

local function stats()
    local cache = GameModules.get("ClientStatCache")
    if not cache or type(cache.Get) ~= "function" then
        return nil
    end
    local ok, value = pcall(cache.Get, cache)
    return ok and type(value) == "table" and value or nil
end

local function tierOf(playerStats, name)
    local owned = playerStats and playerStats.Badges
    return owned and owned[name] or 0
end

-- One entry per badge set that still has a tier to earn.
local function scan(playerStats)
    local badges = GameModules.get("Badges")
    if not badges or type(badges.GetSets) ~= "function" then
        return nil, "Badges module unavailable"
    end
    local found = {}
    for name in pairs(badges.GetSets()) do
        local ok, data = pcall(badges.GetSetData, name, playerStats)
        if ok and type(data) == "table" and data.NextTier then
            found[#found + 1] = { name = name, data = data }
        end
    end
    return found
end

local function collect(name)
    local events = GameModules.get("Events")
    local playerStats = stats()
    if not events or type(events.ClientCall) ~= "function" or not playerStats then
        return false
    end
    local before = tierOf(playerStats, name)
    local ok, err = pcall(events.ClientCall, "BadgeEvent", "Collect", name)
    if not ok then
        Logger.warn("[Badge FAIL] " .. name .. ": " .. tostring(err))
        return false
    end
    task.wait(CONFIRM_WAIT)
    local after = tierOf(stats(), name)
    if after > before then
        Logger.success(("[Badge OK] collected %s badge, tier %d"):format(name, after))
        return true
    end
    Logger.warn(("[Badge FAIL] %s badge was ready but the tier did not rise"):format(name))
    return false
end

local function collectReady(list)
    for _, entry in ipairs(list) do
        if entry.data.Collectible and os.clock() >= (retryAt[entry.name] or 0) then
            if not collect(entry.name) then
                retryAt[entry.name] = os.clock() + FAIL_BACKOFF
            end
            task.wait(COLLECT_SPACING)
        end
    end
end

-- The unfinished field badge with the least pollen still to collect.
local function pickField(list)
    local best
    for _, entry in ipairs(list) do
        local task_ = entry.data.Task
        local zone = task_ and task_.Type == "Collect Pollen" and task_.Zone
        if zone and not entry.data.Collectible and Fields.farmable(zone) then
            local remaining = (entry.data.GoalAmount or 0) - (entry.data.CurrentAmount or 0)
            local center = Fields.center(zone)
            if remaining > 0 and center and not Movement.isBlocked(center) then
                if not best or remaining < best.remaining then
                    best = { name = entry.name, field = zone, remaining = remaining }
                end
            end
        end
    end
    return best
end

local function setCurrent(pick)
    if pick then
        FarmState.setOverride(SOURCE, pick.field, OVERRIDE_PRIORITY, "Badge: " .. pick.name)
    else
        FarmState.clearOverride(SOURCE)
    end
    if (pick and pick.name) ~= (current and current.name) and pick then
        Logger.info(("Farm Badges: %s badge in %s"):format(pick.name, pick.field))
    end
    current = pick
end

function Badges.update()
    if collecting then
        return
    end
    collecting = true
    local ok, err = pcall(function()
        local playerStats = stats()
        if not playerStats then
            statusText = "Badges: player stats unavailable"
            return
        end
        local list, problem = scan(playerStats)
        if not list then
            statusText = "Badges: " .. tostring(problem)
            setCurrent(nil)
            return
        end
        collectReady(list)
        local pick = pickField(list)
        setCurrent(pick)
        if pick then
            statusText = ("%s badge: %s"):format(pick.name, pick.field)
        else
            statusText = "No field badge left to farm"
        end
    end)
    collecting = false
    if not ok then
        Logger.warn("Farm Badges: " .. tostring(err))
    end
end

-- Text for the Farming tab.
function Badges.status()
    if not Config.get("autofarm.farmbadges") then
        return "Farm Badges is off"
    end
    return statusText
end

function Badges.init()
    Binder.toggle("autofarm.farmbadges", function()
        statusText = "Looking for badges"
        Logger.info("Farm Badges started")
        TaskManager:Loop("badges", UPDATE_INTERVAL, Badges.update)
    end, function()
        TaskManager:Cancel("badges")
        collecting = false -- the loop may have been cancelled in the middle of an update
        setCurrent(nil)
        statusText = "Farm Badges is off"
    end)
end

return Badges
