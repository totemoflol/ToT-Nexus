--[[
    Features/Progression/AutoProgression.lua
    Buys collectors, bags and hive slots in route order (Atlas "Auto
    Progression").

    Recovered Atlas behaviour kept here:
      * a route (list of purchases) that can be exported to the clipboard
        and imported back as JSON, with the same messages ("Exported route
        to clipboard", "Route imported", "Invalid route data", "Failed to
        import route");
      * costs read from the game's ItemPackages.GetCost and the player's
        stats from ClientStatCache (Game/GameModules.lua);
      * the farm field chosen from the bee count ("progfield").
    Atlas's Beesmas present delivery and blender crafting for missing
    materials are not included; a step that needs more than honey is skipped
    after a few failed attempts.

    Route step formats (see Data.DefaultRoute):
      { Type = "Rake", Category = "Collector", Honey = 800 }
      { Type = "Hive Slot", Category = "HiveSlot", Until = 25 }
    Finished steps are remembered in AtlasX/cache/progression-<player>.json.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local FileSystem = require("Core/FileSystem")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local FarmState = require("Features/Farming/FarmState")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local AutoProgression = {}

local MAX_ATTEMPTS = 3
local FIELD_PRIORITY = 10 -- below quest farming

local progress = { done = {}, skipped = {}, attempts = {} }
local statusText = "Off"
local lastWaitingFor = nil

-- Route helpers ----------------------------------------------------------

function AutoProgression.route()
    local custom = Config.get("progression.route")
    if type(custom) == "table" and #custom > 0 then
        return custom
    end
    return Data.DefaultRoute
end

local function stepKey(index, step)
    if step.Category == "HiveSlot" then
        return ("%d:HiveSlot:%s"):format(index, tostring(step.Until))
    end
    return tostring(step.Category) .. ":" .. tostring(step.Type)
end

local function stepLabel(step)
    if step.Category == "HiveSlot" then
        return "Hive slots to " .. tostring(step.Until)
    end
    return tostring(step.Type)
end

-- Checks one route step. Returns nil when fine, or an error message.
function AutoProgression.validateStep(step)
    if type(step) ~= "table" then
        return "step is not an object"
    end
    if type(step.Type) ~= "string" or step.Type == "" then
        return "step has no Type"
    end
    if type(step.Category) ~= "string" or step.Category == "" then
        return "step " .. step.Type .. " has no Category"
    end
    if step.Category == "HiveSlot" and type(step.Until) ~= "number" then
        return "hive slot step needs Until (number of slots)"
    end
    if step.Honey ~= nil and type(step.Honey) ~= "number" then
        return "Honey must be a number"
    end
    return nil
end

-- Atlas handler 61: validate and import a route from JSON text.
-- Returns ok, message.
function AutoProgression.importRoute(text)
    text = Util.trim(text or "")
    if text == "" or not string.find(text, "[%[{]") or not string.find(text, "[%]}]") then
        return false, "Invalid route data"
    end
    local decoded = Util.jsonDecode(text)
    if type(decoded) ~= "table" then
        return false, "Failed to import route"
    end
    if decoded.route ~= nil then
        decoded = decoded.route -- accept { "route": [ ... ] }
    end
    if type(decoded) ~= "table" or #decoded == 0 then
        return false, "Invalid route data"
    end
    for index, step in ipairs(decoded) do
        local problem = AutoProgression.validateStep(step)
        if problem then
            return false, ("Invalid route data (step %d: %s)"):format(index, problem)
        end
    end
    Config.set("progression.route", decoded)
    Logger.info("Auto Progression: route imported (" .. #decoded .. " steps)")
    return true, "Route imported"
end

-- Atlas handler 60: route as JSON (for the clipboard).
function AutoProgression.exportRoute()
    return Util.jsonEncode(AutoProgression.route())
end

function AutoProgression.resetRoute()
    Config.set("progression.route", {})
end

-- Saved progress -------------------------------------------------------------

local function progressPath()
    return Info.Folder .. "/cache/progression-" .. Player.get().Name .. ".json"
end

local function saveProgress()
    local json = Util.jsonEncode(progress)
    if json then
        FileSystem.write(progressPath(), json, false)
    end
end

local function loadProgress()
    local ok, content = FileSystem.read(progressPath())
    local decoded = ok and Util.jsonDecode(content) or nil
    progress = { done = {}, skipped = {}, attempts = {} }
    if type(decoded) == "table" then
        for key in pairs(progress) do
            if type(decoded[key]) == "table" then
                progress[key] = decoded[key]
            end
        end
    end
end

function AutoProgression.resetProgress()
    progress = { done = {}, skipped = {}, attempts = {} }
    saveProgress()
    Logger.info("Auto Progression: progress reset")
end

-- Ownership --------------------------------------------------------------

-- True when the stats say the player owns the item. Unknown -> nil.
local function ownsFromStats(stats, step)
    if type(stats) ~= "table" then
        return nil
    end
    local lists = { stats[step.Category .. "s"], stats.Accessories, stats.Collectors }
    for _, list in ipairs(lists) do
        if type(list) == "table" then
            if list[step.Type] then
                return true
            end
            for _, value in pairs(list) do
                if value == step.Type or (type(value) == "table" and value.Type == step.Type) then
                    return true
                end
            end
        end
    end
    return nil
end

-- Steps ----------------------------------------------------------------------

local function honeyBudget()
    return Player.honey() - math.max(Config.get("progression.keephoney") or 0, 0)
end

local function setStatus(text)
    statusText = text
end

-- Buys one hive slot. Returns "done" (route target reached), "bought",
-- "wait" (not enough honey) or "failed".
local function hiveSlotStep(step)
    local owned = Hive.unlockedCount()
    if owned >= step.Until then
        return "done"
    end
    local cost = GameModules.cost("Hive Slot", "HiveSlot")
    if cost and honeyBudget() < cost then
        setStatus(("Saving for hive slot %d (%s honey)"):format(owned + 1, Util.formatNumber(cost)))
        return "wait"
    end
    Logger.info("Purchasing hive slot (" .. owned .. " owned)")
    Remotes.purchase("Hive Slot", "HiveSlot", 1)
    task.wait(1.5)
    if Hive.unlockedCount() > owned then
        Logger.success("Auto Progression: bought hive slot " .. (owned + 1))
        return Hive.unlockedCount() >= step.Until and "done" or "bought"
    end
    if not cost then
        setStatus("Waiting for honey for hive slot " .. (owned + 1))
        return "wait"
    end
    return "failed"
end

-- Buys a collector or accessory. Returns "done", "wait" or "failed".
local function itemStep(step)
    local stats = GameModules.stats()
    if ownsFromStats(stats, step) then
        return "done"
    end
    local cost, otherCost = GameModules.cost(step.Type, step.Category)
    cost = cost or step.Honey
    if otherCost then
        Logger.debug("Auto Progression: " .. step.Type .. " costs more than honey")
    end
    local honey = Player.honey()
    if cost and honeyBudget() < cost then
        setStatus(("Saving for %s (%s / %s honey)"):format(step.Type, Util.formatNumber(honey), Util.formatNumber(cost)))
        return "wait"
    end

    Logger.info("Auto Progression: buying " .. step.Type)
    local ok, err = Remotes.purchase(step.Type, step.Category, 1)
    if not ok then
        Logger.warn("Auto Progression: purchase of " .. step.Type .. " failed: " .. tostring(err))
        return "failed"
    end
    task.wait(1.5)
    local spent = honey - Player.honey()
    local bought = ownsFromStats(GameModules.stats(), step) or (spent > 0 and (not cost or spent >= cost * 0.5))
    if not bought then
        return "failed"
    end
    Logger.success("Auto Progression: bought " .. step.Type)
    if Config.get("progression.equip") and (step.Category == "Collector" or step.Category == "Accessory") then
        Remotes.equip(step.Type, step.Category)
    end
    return "done"
end

-- Index and step of the next unfinished route step (nil when finished).
function AutoProgression.nextStep()
    for index, step in ipairs(AutoProgression.route()) do
        local key = stepKey(index, step)
        if not progress.done[key] and not progress.skipped[key] then
            return index, step, key
        end
    end
    return nil
end

-- Works on the route: finished steps are skipped straight away, so one
-- call can complete several steps. Stops at the first step that has to wait.
function AutoProgression.cycle()
    for _ = 1, 10 do
        local index, step, key = AutoProgression.nextStep()
        if not index then
            setStatus("Route complete")
            return
        end
        local result
        if step.Category == "HiveSlot" then
            result = hiveSlotStep(step)
        else
            result = itemStep(step)
        end

        if result == "done" then
            progress.done[key] = true
            progress.attempts[key] = nil
            saveProgress()
            lastWaitingFor = nil
            setStatus("Finished " .. stepLabel(step))
        elseif result == "bought" then
            setStatus("Buying " .. stepLabel(step))
        else
            if result == "wait" then
                if lastWaitingFor ~= key then
                    lastWaitingFor = key
                    Logger.info("Auto Progression: " .. statusText)
                end
            elseif result == "failed" then
                local attempts = (progress.attempts[key] or 0) + 1
                progress.attempts[key] = attempts
                if attempts >= MAX_ATTEMPTS then
                    progress.skipped[key] = true
                    Logger.warn(("Auto Progression: skipped %s after %d failed purchases (needs more than honey, or the name is wrong)"):format(stepLabel(step), attempts))
                else
                    setStatus(("Purchase of %s failed (%d/%d)"):format(stepLabel(step), attempts, MAX_ATTEMPTS))
                end
                saveProgress()
            end
            return -- "wait" or "failed": try again next cycle
        end
    end
end

-- Farm field from the bee count ----------------------------------------------

local function updateField()
    if not (Config.get("progression.enabled") and Config.get("progression.bestfield")) then
        FarmState.clearOverride("progression")
        return
    end
    local color = Config.get("progression.fieldcolor")
    local bees = Hive.beeCount()
    local field = Data.bestField(color ~= "Any" and color or nil, bees) or Data.bestField(nil, bees)
    if field then
        FarmState.setOverride("progression", field, FIELD_PRIORITY, ("best field for %d bees"):format(bees))
    end
end

function AutoProgression.status()
    if not Config.get("progression.enabled") then
        return "Off"
    end
    local index, step = AutoProgression.nextStep()
    local route = AutoProgression.route()
    local position = index and ("Step %d/%d: %s"):format(index, #route, stepLabel(step)) or "Route complete"
    return position .. "\n" .. statusText
end

function AutoProgression.init()
    loadProgress()
    Binder.toggle("progression.enabled", function()
        Logger.info("Auto Progression started")
        TaskManager:Loop("progression", function()
            return math.max(Config.get("progression.interval"), 5)
        end, function()
            updateField()
            AutoProgression.cycle()
        end)
    end, function()
        TaskManager:Cancel("progression")
        FarmState.clearOverride("progression")
        setStatus("Off")
    end)
    Config.onChanged("progression.bestfield", updateField)
    Config.onChanged("progression.fieldcolor", updateField)
    Config.onChanged("progression.route", function()
        lastWaitingFor = nil
    end)
end

return AutoProgression
