--[[
    Features/Home/Stats.lua
    Session statistics shown on the Home tab and sent by the webhook
    (Atlas tracked honey at start / honey per hour the same way).

    Honey gained adds up every rise of the honey count, checked once a
    second, so honey spent (Auto Progression, toys, hive slots, crafting)
    does not count against it as "now minus start" did.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Player = require("Game/Player")
local Util = require("Core/Util")
local TaskManager = require("Core/TaskManager")

local Stats = {}

local SAMPLE_INTERVAL = 1 -- seconds between honey checks

local startClock = os.clock()
local lastHoney = nil -- honey at the previous check
local gained = 0
local counters = {}

local function sample()
    local honey = Player.honey()
    if type(honey) ~= "number" then
        return
    end
    if lastHoney and honey > lastHoney then
        gained += honey - lastHoney
    end
    lastHoney = honey
end

local function ensureSampling()
    if not TaskManager:Has("stats.honey") then
        TaskManager:Loop("stats.honey", SAMPLE_INTERVAL, sample)
    end
end

function Stats.reset()
    startClock = os.clock()
    lastHoney = nil
    gained = 0
    table.clear(counters)
    sample()
end

function Stats.increment(name, amount)
    counters[name] = (counters[name] or 0) + (amount or 1)
end

function Stats.get(name)
    return counters[name] or 0
end

function Stats.uptime()
    return os.clock() - startClock
end

function Stats.honeyGained()
    ensureSampling()
    sample()
    return gained
end

function Stats.honeyPerHour()
    local hours = Stats.uptime() / 3600
    if hours < 1 / 120 then
        return 0
    end
    sample()
ensureSampling()

return Stats.honeyGained() / hours
end

-- Lines for the Home tab / webhook.
function Stats.summary()
    return {
        { "Honey", Util.formatNumber(Player.honey()) },
        { "Gained", Util.formatNumber(Stats.honeyGained()) },
        { "Honey / hour", Util.formatNumber(Stats.honeyPerHour()) },
        { "Pollen", ("%s / %s (%d%%)"):format(
            Util.formatNumber(Player.pollen()),
            Util.formatNumber(Player.capacity()),
            math.floor(Player.pollenPercent())
        ) },
        { "Conversions", tostring(Stats.get("conversions")) },
        { "Uptime", Util.formatDuration(Stats.uptime()) },
    }
end

sample()
ensureSampling()

return Stats
