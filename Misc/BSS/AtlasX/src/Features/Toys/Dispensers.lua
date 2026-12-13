--[[
    Features/Toys/Dispensers.lua
    Uses the selected toys, dispensers and field boosters when their
    cooldown is over (Atlas "Sticker Printer/Stacker + Royal Jelly Dispenser
    visits", "dispenser farming", "dice boosters").

    Each toy is claimed by walking to its platform and pressing E
    (Game/Toys.lua). Next-use times are stored in
    AtlasX/cache/toys-<player>.json so a rejoin does not re-visit toys that
    were just used.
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

local Dispensers = {}

local NOT_READY_RETRY = 5 * 60
local MISSING_RETRY = 30 * 60

local nextUse = {} -- toy name -> os.time()
local failures = {} -- toy name -> trips that failed in a row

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
    if Config.get("toys.usebooster") then
        for _, name in ipairs(Util.setToList(Config.get("toys.boosters"))) do
            table.insert(list, name)
        end
    end
    return list
end

local function nextDueToy()
    local now = os.time()
    for _, name in ipairs(selectedToys()) do
        if (nextUse[name] or 0) <= now then
            return name
        end
    end
    return nil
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
        nextUse[name] = now + Data.toyCooldown(name)
        Logger.info("Used " .. name)
    elseif reason == "could not reach" then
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

-- "Wealth Clock: ready" style lines for the Toys tab.
function Dispensers.describe()
    local lines = {}
    local now = os.time()
    for _, name in ipairs(selectedToys()) do
        local remaining = (nextUse[name] or 0) - now
        table.insert(lines, name .. ": " .. (remaining > 0 and Util.formatDuration(remaining) or "ready"))
    end
    if #lines == 0 then
        return "No toys selected (or Toys is off)"
    end
    return table.concat(lines, "\n")
end

function Dispensers.init()
    load()
    Runner.register({
        Name = "Toys",
        Priority = 90,
        StuckWatch = true,
        Flag = "toys.enabled",
        Ready = function()
            return nextDueToy() ~= nil
        end,
        Run = Dispensers.run,
    })
end

return Dispensers
