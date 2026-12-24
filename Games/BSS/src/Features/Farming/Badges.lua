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
      * the field badges are put in order: the one that is finished soonest first, worked out from
        the pollen still to collect and the speed MEASURED in that field (a field not farmed yet gets
        a guess from its bee gate). Left out: fields the hive has too few bees for, that keep
        throwing the character out, and those with their boss up (the Stump Snail
        makes the Stump Field slow and deadly);
      * Autofarm is sent to the first one through FarmState:
          Farm Badges on               always
          Auto Progression, Blender    always, until the Badge Build Gate opens (the tiers of all
          still behind its gate        sets together reach what the gate asks for, 15)
          Auto Progression otherwise   only a badge done within QUICK_MINUTES that costs no more than
                                       LOST_MINUTES against farming the usual field meanwhile
        and with Auto Progression only while something is being farmed anyway. A badge is finished
        before the next one, unless its field turns out much slower than another.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Binder = require("Features/Binder")
local FarmState = require("Features/Farming/FarmState")
local Autofarm = require("Features/Farming/Autofarm")
local Safety = require("Features/Farming/Safety")
local Runner = require("Features/Runner")
local Bosses = require("Game/Bosses")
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
local QUICK_MINUTES, QUICK_STAY = 15, 30 -- a badge "along the way" takes at most this long; left past the second
local LOST_MINUTES, LOST_STAY = 5, 10 -- ...and may cost this much of the usual field's farming
local SWITCH_SHARE = 0.5 -- another badge done in half the time goes before the one being farmed
local STUMP_BEES = 25 -- its snail is too much for a smaller hive
local REST = 1800 -- seconds a badge is left alone when its field adds nothing to it
local SAMPLES = 5 -- scans in a field before its measured speed counts
local SPEED_KEEP = 0.8 -- how much of a field's speed is carried over from scan to scan
local SPEED_TTL = 3600 -- a measured speed is forgotten after this, or when the hive grew by NEW_BEES
local NEW_BEES = 3
local GUESS = { [0] = 0.3, [5] = 0.5, [10] = 0.5, [15] = 0.8, [25] = 1, [35] = 1.1 } -- a field's speed by its bee gate
local CAREFUL = 0.7 -- a guess is taken as this much of itself: a wrong one is a trip for nothing

local current = nil -- { name, field, remaining, minutes, lost } while a field badge is being farmed
local statusText = "Farm Badges is off"
local collecting = false
local retryAt = {} -- badge name -> os.clock() after which it may be collected again
local speeds = {} -- field -> { rate (pollen per second), samples, bees, at }
local lastSeen = nil -- { field, at, tier, amount } at the last scan, while a field was farmed
local restUntil = {} -- badge name -> os.clock() until which it is left alone
local bossNoted = {} -- field -> true once the log said that its boss keeps the badge out
local state = nil -- what the last scan found: { tiers, need (nil once the gate is open), left, order, bosses }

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

-- How fast the field stood in gives pollen: from its badge's own count, or from the bag when all its
-- badges are earned. Fights in the field count: they cost time too.
local function measure(list, bees)
    local now, position = os.clock(), Player.position()
    local field = position and Fields.at(position) or nil
    local job = Runner.current()
    if not (field and job and job.Name == "Autofarm") then
        lastSeen = nil
        return
    end
    local seen = { field = field, at = now, tier = 0, amount = Player.pollen() }
    for _, entry in ipairs(list) do
        if pollenTask(entry) == field then
            seen.tier, seen.amount = entry.data.NextTier, tonumber(entry.data.CurrentAmount) or 0
        end
    end
    local before = lastSeen
    lastSeen = seen
    -- a count jumps when its tier is collected, a bag empties at the hive and stands still when it is full
    local comparable = before and before.field == field and before.tier == seen.tier and seen.amount >= before.amount
    if not comparable or Player.pollenPercent() >= 98 then
        return
    end
    local rate = (seen.amount - before.amount) / math.max(now - before.at, 0.1)
    local speed = speeds[field]
    if not speed or bees - speed.bees >= NEW_BEES or now - speed.at > SPEED_TTL then
        speed = { rate = rate, samples = 0, bees = bees }
        speeds[field] = speed
    end
    local keep = math.min(speed.samples / (speed.samples + 1), SPEED_KEEP)
    speed.rate = speed.rate * keep + rate * (1 - keep)
    speed.samples += 1
    speed.at = now
end

local function guess(field)
    local info = Data.FieldInfo[field]
    return info and GUESS[info.bees] or 0.5
end

-- Pollen per second in `field`: measured, else worked out from the fields measured so far; nil before that.
local function speedOf(field)
    local speed = speeds[field]
    if speed and speed.samples >= SAMPLES and os.clock() - speed.at <= SPEED_TTL then
        return math.max(speed.rate, 1)
    end
    local whole, count = 0, 0 -- what a field with GUESS 1 would give
    for name, other in pairs(speeds) do
        if other.samples >= SAMPLES then
            whole += other.rate / guess(name)
            count += 1
        end
    end
    return count > 0 and math.max(whole / count * guess(field) * CAREFUL, 1) or nil
end

-- Name of the boss that is up in `field`, or nil.
local function bossIn(field)
    for _, boss in ipairs(Bosses.List) do
        if boss.Field == field and Bosses.isUp(boss) then
            return boss.Name
        end
    end
    return nil
end

-- The field badges that can be farmed now, soonest done first, and the fields their boss keeps out
-- ("Stump Field (Stump Snail)").
local function order(list, bees)
    local found, bosses = {}, {}
    local usual = Autofarm.chosenField(SOURCE)
    local usualSpeed = usual and speedOf(usual)
    for _, entry in ipairs(list) do
        local zone = pollenTask(entry)
        local info = zone and Data.FieldInfo[zone]
        local remaining = (entry.data.GoalAmount or 0) - (entry.data.CurrentAmount or 0)
        local ready = info and info.bees <= bees and (zone ~= "Stump Field" or bees >= STUMP_BEES)
        if ready and remaining > 0 and not entry.data.Collectible and Fields.farmable(zone) and not Safety.avoided(zone)
            and os.clock() >= (restUntil[entry.name] or 0) and not Movement.isBlocked(Fields.center(zone)) then
            local boss = bossIn(zone)
            if boss then
                table.insert(bosses, ("%s (%s)"):format(zone, boss))
                if not bossNoted[zone] then
                    Logger.info(("Badges: leaving out %s while the %s is up"):format(zone, boss))
                end
                bossNoted[zone] = true
            else
                bossNoted[zone] = nil
                local speed = speedOf(zone)
                local minutes = speed and remaining / speed / 60
                table.insert(found, {
                    name = entry.name,
                    field = zone,
                    remaining = remaining,
                    minutes = minutes,
                    lost = minutes and (usualSpeed and minutes - remaining / usualSpeed / 60 or 0),
                    usual = zone == usual,
                    weight = minutes or remaining / guess(zone), -- no speed known yet: all of them lack it
                })
            end
        end
    end
    table.sort(found, function(a, b)
        if a.weight ~= b.weight then
            return a.weight < b.weight
        end
        return a.name < b.name
    end)
    return found, bosses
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

-- Whether a badge along the way is worth its trip.
local function quick(pick, staying)
    if not pick.minutes or pick.usual then
        return false -- the usual field's own badge comes along by itself
    end
    return pick.minutes <= (staying and QUICK_STAY or QUICK_MINUTES) and pick.lost <= (staying and LOST_STAY or LOST_MINUTES)
end

-- The badge to farm now out of the ordered `found`, or nil.
local function choose(found, need)
    local always = Config.get("autofarm.farmbadges") == true
    if not always and not (Config.get("autofarm.enabled") or FarmState.override(SOURCE)) then
        return nil -- nothing is being farmed: badges do not start it
    end
    always = always or need ~= nil
    local first, staying = nil, nil
    for _, pick in ipairs(found) do
        local same = current ~= nil and current.name == pick.name
        if always or quick(pick, same) then
            first = first or pick
            staying = same and pick or staying
        end
    end
    if staying and first.weight >= staying.weight * SWITCH_SHARE then
        return staying
    end
    return first
end

-- A field that adds nothing to its badge (seen live: the player stood under the Stump Field).
local function noteStandstill()
    local speed = current and speeds[current.field]
    if speed and speed.samples >= SAMPLES and speed.rate < 1 then
        speeds[current.field] = nil
        restUntil[current.name] = os.clock() + REST
        Logger.warn(("Badges: %s gives next to nothing towards its badge; leaving it for %d minutes"):format(current.field, REST // 60))
    end
end

local function about(minutes)
    if not minutes then
        return ""
    end
    return minutes >= 90 and (", about %d h"):format(math.floor(minutes / 60 + 0.5)) or (", about %d min"):format(math.max(math.floor(minutes + 0.5), 1))
end

local function setCurrent(pick)
    if pick then
        FarmState.setOverride(SOURCE, pick.field, PRIORITY, "Badge: " .. pick.name)
    else
        FarmState.clearOverride(SOURCE)
    end
    if (pick and pick.name) ~= (current and current.name) and pick then
        Logger.info(("Badges: farming %s for the %s badge%s"):format(pick.field, pick.name, about(pick.minutes)))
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
        local tiers = 0
        for _, tier in pairs((GameModules.stats() or playerStats).Badges or {}) do
            tiers += tonumber(tier) or 0
        end
        local need = gateNeed()
        local bees = Hive.beeCount()
        measure(list, bees)
        noteStandstill()
        local found, bosses = order(list, bees)
        local pick = choose(found, need)
        setCurrent(pick)
        state = { tiers = tiers, need = need, left = #list, order = found, bosses = bosses }
        if pick then
            statusText = ("%s badge: %s pollen left in %s%s"):format(pick.name, Util.formatNumber(pick.remaining), pick.field, about(pick.minutes))
        elseif #list == 0 then
            statusText = "Every badge is collected"
        elseif found[1] and found[1].minutes then
            statusText = ("No badge is worth a trip now. Closest: %s%s"):format(found[1].field, about(found[1].minutes))
        else
            statusText = "Collecting them as they finish"
        end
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

-- The next badges in the order they are gone for, and what is left out, for the Farming tab.
function Badges.order()
    if not (next(running) and state) then
        return ""
    end
    local lines = {}
    for index = 1, math.min(#state.order, 3) do
        local pick = state.order[index]
        lines[index] = ("%d. %s: %s left%s"):format(index, pick.field, Util.formatNumber(pick.remaining), about(pick.minutes))
    end
    if #state.bosses > 0 then
        table.insert(lines, "Boss is up: " .. table.concat(state.bosses, ", "))
    end
    return table.concat(lines, "\n")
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
                lastSeen = nil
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
