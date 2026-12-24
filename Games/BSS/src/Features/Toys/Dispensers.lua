--[[
    Features/Toys/Dispensers.lua
    Uses the selected toys, dispensers and field boosters when their
    cooldown is over (Atlas "Sticker Printer/Stacker + Royal Jelly Dispenser
    visits", "dispenser farming", "dice boosters").

    Each toy is claimed by walking to its platform and pressing E
    (Game/Toys.lua). Next-use times are stored in
    AtlasX/cache/toys-<player>.json so a rejoin does not re-visit toys that
    were just used.

    Left out: toys the player cannot use or reach (Toys.blockedReason), ones
    the game keeps sending the character back from, and with Auto Progression
    (and toys.onlyneeded) the ones the route has no use for.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local FileSystem = require("Core/FileSystem")
local Runner = require("Features/Runner")
local Data = require("Game/Data")
local Player = require("Game/Player")
local Toys = require("Game/Toys")
local Hive = require("Game/Hive")
local AutoProgression = require("Features/Progression/AutoProgression")
local Grind = require("Features/Progression/Grind")
local QuestFeeding = require("Features/Quests/QuestFeeding")

local Dispensers = {}

local NOT_READY_RETRY = 5 * 60
local MISSING_RETRY = 30 * 60
local SKIP_SECONDS = 10 -- a skip decision is kept this long (Ready is asked many times a second)
local SENT_BACK_SECONDS = 3600 -- after two "sent back"s, unless the hive grows first

local TREATS = "Treat Dispenser"
-- What the item dispensers give: claimed for Auto Progression only while the route is short of it.
local GIVES = {
    [TREATS] = "Treat",
    ["Blueberry Dispenser"] = "Blueberry",
    ["Strawberry Dispenser"] = "Strawberry",
    ["Coconut Dispenser"] = "Coconut",
}

local nextUse = {} -- toy name -> os.time()
local failures = {} -- toy name -> trips that failed in a row
local sentBack = {} -- toy name -> { count, bees, at }
local skipped = {} -- toy name -> { at, reason }

-- Seconds to leave a toy alone after `count` failed trips in a row.
local function retryDelay(count)
    return math.min(120 * 2 ^ (count - 1), 1800)
end

local function cachePath()
    return Info.Folder .. "/cache/toys-" .. Player.get().Name .. ".json"
end

local function save()
    local json = Util.jsonEncode(nextUse)
    if json then
        FileSystem.write(cachePath(), json, false)
    end
end

local function load()
    local ok, content = FileSystem.read(cachePath())
    local decoded = ok and Util.jsonDecode(content) or nil
    nextUse = type(decoded) == "table" and decoded or {}
end

local function selectedToys()
    local list = {}
    if not Config.get("toys.enabled") then
        return list
    end
    for _, name in ipairs(Util.setToList(Config.get("toys.list"))) do
        table.insert(list, name)
    end
    for name in pairs(Grind.dispensers) do -- Farm Missing Materials needs what they give
        if not table.find(list, name) then
            table.insert(list, name)
        end
    end
    if QuestFeeding.needs.Treat and not table.find(list, TREATS) then -- a quest wants bees fed
        table.insert(list, TREATS)
    end
    if Config.get("toys.usebooster") then
        for _, name in ipairs(Util.setToList(Config.get("toys.boosters"))) do
            table.insert(list, name)
        end
    end
    return list
end

local function sentBackReason(name)
    local entry = sentBack[name]
    if not entry or entry.count < 2 then
        return nil
    end
    if Hive.beeCount() > entry.bees or os.time() - entry.at > SENT_BACK_SECONDS then
        sentBack[name] = nil
        return nil
    end
    return "the game sends you back from there"
end

local function unneededReason(name)
    if not (Config.get("progression.enabled") and Config.get("toys.onlyneeded")) then
        return nil
    end
    if name == "Free Robo Pass Dispenser" then
        return not (Config.get("rbc.enabled") and Config.get("rbc.autostart")) and "Robo Bear > Start By Itself is off" or nil
    elseif name == "Free Ant Pass Dispenser" then
        return Config.get("ant.enabled") ~= true and "the Ant Challenge is off" or nil
    end
    local item = GIVES[name]
    if item and QuestFeeding.needs[item] then
        return nil
    end
    local short = item and AutoProgression.materialsNeeded()
    if short and not short[item] then
        return "nothing left in the route needs " .. item
    end
    return nil
end

-- Why `name` is not claimed now, or nil. From the job only (it reads game modules).
local function skipReason(name)
    local entry = skipped[name]
    if entry and os.clock() - entry.at < SKIP_SECONDS then
        return entry.reason
    end
    local reason = Toys.blockedReason(name) or sentBackReason(name) or unneededReason(name)
    if reason and not (entry and entry.reason == reason) then
        Logger.info(("Toys: leaving out %s (%s)"):format(name, reason))
    end
    skipped[name] = { at = os.clock(), reason = reason }
    return reason
end

local function nextDueToy()
    local now = os.time()
    local due = nil
    for _, name in ipairs(selectedToys()) do
        -- every selected toy is checked, so the tab can say why one is left out
        if not skipReason(name) and not due and (nextUse[name] or 0) <= now then
            due = name
        end
    end
    return due
end

function Dispensers.run(job)
    local name = nextDueToy()
    if not name then
        return
    end
    Runner.setStatus("Claiming " .. name)
    local ok, reason, why = Toys.activate(name, function()
        return Runner.shouldContinue(job)
    end)
    local now = os.time()
    if ok then
        failures[name] = nil
        sentBack[name] = nil
        nextUse[name] = now + Data.toyCooldown(name)
        Logger.info("Used " .. name)
    elseif reason == "could not reach" then
        if string.find(tostring(why), "sent back", 1, true) or why == "zone locked" then
            local entry = sentBack[name] or { count = 0 }
            entry.count, entry.bees, entry.at = entry.count + 1, Hive.beeCount(), now
            sentBack[name], skipped[name] = entry, nil
        end
        failures[name] = (failures[name] or 0) + 1
        local wait = retryDelay(failures[name])
        nextUse[name] = now + wait
        Logger.warn(("%s: the trip failed (%s); trying again in %d s"):format(name, tostring(why), wait))
    elseif reason == "not found" then
        nextUse[name] = now + MISSING_RETRY
        Logger.debug(name .. " is not in this server")
    elseif reason == "not ready" then
        nextUse[name] = now + NOT_READY_RETRY
        Logger.debug(name .. " is on cooldown")
    else
        return -- interrupted (higher-priority job); try again later
    end
    save()
end

function Dispensers.resetTimers()
    nextUse = {}
    save()
end

-- { { Name, Seconds (<= 0: ready), Skipped = why it is left out or nil }, ... } of the selected toys.
function Dispensers.timers()
    local list = {}
    local now = os.time()
    for _, name in ipairs(selectedToys()) do
        local skip = skipped[name] -- what the job found; nothing is read from the game here
        table.insert(list, { Name = name, Seconds = (nextUse[name] or 0) - now, Skipped = skip and skip.reason or nil })
    end
    return list
end

-- "Wealth Clock: ready" style lines for the Dispensers window.
function Dispensers.describe()
    local lines = {}
    for _, toy in ipairs(Dispensers.timers()) do
        local state = toy.Skipped and ("skipped, " .. toy.Skipped) or toy.Seconds > 0 and Util.formatDuration(toy.Seconds) or "ready"
        table.insert(lines, toy.Name .. ": " .. state)
    end
    if #lines == 0 then
        return "Nothing is ticked, or Dispensers is off"
    end
    return table.concat(lines, "\n")
end

function Dispensers.init()
    load()
    Runner.register({
        Name = "Toys",
        Priority = 90,
        StuckWatch = true,
        TripPauseMax = 0, -- each toy waits by itself (retryDelay)
        Ready = function()
            return nextDueToy() ~= nil
        end,
        Run = Dispensers.run,
    })
end

return Dispensers
