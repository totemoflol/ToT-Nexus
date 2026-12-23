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
    ToT Hub's own design), every UPDATE_INTERVAL seconds while Auto Progression
    or Farm Badges is on:
      * every finished badge is collected;
      * a field is picked whose next badge takes the least pollen, and Autofarm is
        sent there through FarmState. Fields the hive has too few bees for, or that
        keep throwing the character out or killing it, are passed over.
          Farm Badges on               always
          Auto Progression, Blender    always, until the Badge Build Gate opens (the tiers of all
          still behind its gate        sets together reach what the gate asks for, 15)
          Auto Progression otherwise   only a badge that is done within QUICK_MINUTES at the pace
                                       pollen comes in now, so the route's fields stay the rule
        and with Auto Progression only while something is being farmed anyway.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Binder = require("Features/Binder")
local FarmState = require("Features/Farming/FarmState")
local Safety = require("Features/Farming/Safety")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Player = require("Game/Player")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Movement = require("Game/Movement")
local Toys = require("Game/Toys")

local Badges = {}

local SOURCE = "badges"
local PRIORITY = 15 -- quests use 20, sprouts 40, the material grinder 12
local GATE = "Badge Build Gate" -- the Blender's
local GATE_TIERS = 15 -- what it asks for, when the game does not say
local UPDATE_INTERVAL = 8 -- seconds between scans
local COLLECT_SPACING = 0.6 -- seconds between two collect calls
local CONFIRM_SECONDS = 4 -- the server raises the tier within this
local FAIL_BACKOFF = 120 -- seconds before a badge that did not collect is tried again
local QUICK_MINUTES = 15 -- a badge "along the way" takes at most this long...
local QUICK_STAY = 30 -- ...and is left when it turns out to need longer than this
local STUMP_BEES = 25 -- its snail is too much for a smaller hive
local CHECK_SECONDS = 40 -- after this long in the field, visits added up, the badge must be coming along...
local STALL_REST = 1800 -- ...or it is left alone for so long
local PACE_KEEP = 0.7 -- how much of the measured pace is carried over to the next scan

local current = nil -- { name, field, remaining } while a field badge is being farmed
local statusText = "Farm Badges is off"
local collecting = false
local retryAt = {} -- badge name -> os.clock() after which it may be collected again
local pace, lastSeen, lastAt = nil, {}, nil -- pollen per second, from the badges' own counts
local onSite = {} -- badge name -> { remaining, seconds in its field since }
local stalled = {} -- badge name -> os.clock() until which it is left alone
local state = nil -- what the last scan found: { tiers, need (nil once the gate is open), left }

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
    local okSets, sets = Env.gameCall(badges.GetSets)
    for name in pairs(okSets and sets or {}) do
        local ok, data = Env.gameCall(badges.GetSetData, name, playerStats)
        if ok and type(data) == "table" and data.NextTier then
            found[#found + 1] = { name = name, data = data }
        end
    end
    return found
end

local function collect(name)
    local events = GameModules.get("Events")
    local playerStats = GameModules.stats()
    if not events or type(events.ClientCall) ~= "function" or not playerStats then
        return false
    end
    local before = tierOf(playerStats, name)
    local ok, err = Env.gameCall(events.ClientCall, "BadgeEvent", "Collect", name)
    if not ok then
        Logger.warn("[Badge FAIL] " .. name .. ": " .. tostring(err))
        return false
    end
    local after = before
    Util.waitFor(function()
        after = tierOf(GameModules.stats(), name)
        return after > before
    end, CONFIRM_SECONDS, 0.2)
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

local function pollenTask(entry)
    local work = entry.data.Task
    return work and work.Type == "Collect Pollen" and work.Zone or nil
end

-- Pollen per second since the last scan, from the counts of the field badges (a finished one stands still).
local function measure(list)
    local now, gained = os.clock(), 0
    for _, entry in ipairs(list) do
        local amount = pollenTask(entry) and tonumber(entry.data.CurrentAmount)
        if amount then
            local before = lastSeen[entry.name]
            -- a count stops at its goal and jumps on once the tier is collected: that is no gain
            if before and before.tier == entry.data.NextTier then
                gained += math.max(amount - before.amount, 0)
            end
            lastSeen[entry.name] = { amount = amount, tier = entry.data.NextTier }
        end
    end
    if lastAt and now > lastAt then
        local rate = gained / (now - lastAt)
        pace = pace and pace * PACE_KEEP + rate * (1 - PACE_KEEP) or rate
    end
    lastAt = now
end

-- The unfinished field badge with the least pollen still to collect; the one being farmed is finished first.
local function pickField(list)
    local bees = Hive.beeCount()
    local best
    for _, entry in ipairs(list) do
        local zone = pollenTask(entry)
        local info = zone and Data.FieldInfo[zone]
        local ready = info and info.bees <= bees and (zone ~= "Stump Field" or bees >= STUMP_BEES)
        if ready and not entry.data.Collectible and Fields.farmable(zone) and not Safety.avoided(zone) then
            local remaining = (entry.data.GoalAmount or 0) - (entry.data.CurrentAmount or 0)
            if remaining > 0 and os.clock() >= (stalled[entry.name] or 0) and not Movement.isBlocked(Fields.center(zone)) then
                local pick = { name = entry.name, field = zone, remaining = remaining }
                if current and current.name == entry.name then
                    return pick
                elseif not best or remaining < best.remaining then
                    best = pick
                end
            end
        end
    end
    return best
end

-- True when `pick`, the badge being farmed, has to be dropped: its field gives (next to) nothing. Seen
-- live: under the Stump Field, whose floor was gone, the pace fell, the farmer left, the pace came back
-- elsewhere and it went there again, every 40 seconds.
local function stalls(pick, need)
    if not (pick and current and current.name == pick.name and Fields.at(Player.position()) == pick.field) then
        return false
    end
    local visit = onSite[pick.name]
    if not visit or pick.remaining > visit.remaining then -- the first look, or its next tier
        onSite[pick.name] = { remaining = pick.remaining, seconds = 0 }
        return false
    end
    visit.seconds += UPDATE_INTERVAL
    if visit.seconds < CHECK_SECONDS then
        return false
    end
    onSite[pick.name] = nil -- looked at again after as long
    local rate = (visit.remaining - pick.remaining) / visit.seconds
    local always = need ~= nil or Config.get("autofarm.farmbadges") == true
    if rate > 0 and (always or pick.remaining / rate <= QUICK_STAY * 60) then
        return false
    end
    stalled[pick.name] = os.clock() + STALL_REST
    Logger.warn(("Badges: %s gives next to nothing towards its badge; leaving it for %d minutes"):format(pick.field, STALL_REST // 60))
    return true
end

local gateNeeds = nil
-- Tiers the Blender's gate asks for, or nil once it is open.
local function gateNeed()
    if not Toys.gateReason(GATE) then
        return nil
    end
    if not gateNeeds then
        local gates = workspace:FindFirstChild("Gates")
        local module = gates and gates:FindFirstChild(GATE) and gates[GATE]:FindFirstChild("Requirements")
        local ok, list = Env.gameCall(require, module)
        for _, requirement in ipairs(ok and type(list) == "table" and list or {}) do
            if type(requirement) == "table" and requirement.Type == "Earn Badges" and not requirement.Set and not requirement.Tier then
                gateNeeds = tonumber(requirement.Amount)
            end
        end
        gateNeeds = gateNeeds or GATE_TIERS
    end
    return gateNeeds
end

-- Whether Autofarm may be sent to `pick` now.
local function wanted(pick, need)
    if Config.get("autofarm.farmbadges") then
        return true
    elseif not (Config.get("autofarm.enabled") or FarmState.override(SOURCE)) then
        return false -- nothing is being farmed: badges do not start it
    elseif need then
        return true
    end
    local limit = current and current.name == pick.name and QUICK_STAY or QUICK_MINUTES
    return pace ~= nil and pace > 0 and pick.remaining / pace <= limit * 60
end

local function setCurrent(pick)
    if pick then
        FarmState.setOverride(SOURCE, pick.field, PRIORITY, "Badge: " .. pick.name)
    else
        FarmState.clearOverride(SOURCE)
    end
    if (pick and pick.name) ~= (current and current.name) and pick then
        Logger.info(("Badges: farming %s for the %s badge"):format(pick.field, pick.name))
    end
    current = pick
end

function Badges.update()
    if collecting then
        return
    end
    collecting = true
    local ok, err = pcall(function()
        local playerStats = GameModules.stats()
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
        measure(list)
        local tiers = 0
        for _, tier in pairs((GameModules.stats() or playerStats).Badges or {}) do
            tiers += tonumber(tier) or 0
        end
        local need = gateNeed()
        local pick = pickField(list)
        if stalls(pick, need) then
            pick = pickField(list)
        end
        if pick and not wanted(pick, need) then
            pick = nil
        end
        setCurrent(pick)
        state = { tiers = tiers, need = need, left = #list }
        statusText = pick and ("%s badge: %s pollen left in %s"):format(pick.name, Util.formatNumber(pick.remaining), pick.field)
            or #list == 0 and "Every badge is collected"
            or "Collecting them as they finish"
    end)
    collecting = false
    if not ok then
        Logger.warn("Badges: " .. tostring(err))
    end
end

local running = {} -- the switches that want it -> true

-- Text for the Farming tab.
function Badges.status()
    return next(running) and statusText or "Farm Badges is off"
end

-- For the Progression tab: "Badges until the Blender opens", "9 of 15" and what is being done, or nil
-- before the first scan.
function Badges.progress()
    if not (next(running) and state) then
        return nil
    end
    if state.need then
        return "Badges until the Blender opens", ("%d of %d"):format(math.min(state.tiers, state.need), state.need), statusText
    end
    return "Badges collected", tostring(state.tiers), statusText
end

function Badges.init()
    for _, flag in ipairs({ "autofarm.farmbadges", "progression.enabled" }) do
        Binder.toggle(flag, function()
            if not next(running) then
                statusText = "Looking for badges"
                pace, lastAt = nil, nil
                table.clear(lastSeen)
                TaskManager:Loop("badges", UPDATE_INTERVAL, Badges.update)
            end
            running[flag] = true
        end, function()
            running[flag] = nil
            if not next(running) then
                TaskManager:Cancel("badges")
                collecting = false -- the loop may have been cancelled in the middle of an update
                setCurrent(nil)
                state = nil
            end
        end)
    end
end

return Badges
