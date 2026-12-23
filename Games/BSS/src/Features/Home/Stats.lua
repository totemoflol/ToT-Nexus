--[[
    Features/Home/Stats.lua
    Session statistics shown on the Home tab and sent by the webhook
    (Atlas tracked honey at start / honey per hour the same way).

    Gained is honey now minus honey at the start: spending more than was
    earned makes it negative, and it climbs back as honey comes in.
    Honey / hour uses honey earned instead (every rise of the honey count,
    checked once a second), so spending does not lower it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Player = require("Game/Player")
local Util = require("Core/Util")
local TaskManager = require("Core/TaskManager")

local Stats = {}

local SAMPLE_INTERVAL = 1 -- seconds between honey checks
local HISTORY_LENGTH = 18 -- pieces kept by Stats.history (three hours)
Stats.HISTORY_SECONDS = 600

local startClock = os.clock()
local lastHoney = nil -- honey at the previous check
local startHoney = nil
local earned = 0
local history = {} -- piece number since the start -> honey earned in it
local counters = {}

local function currentPiece()
    return math.floor((os.clock() - startClock) / Stats.HISTORY_SECONDS) + 1
end

local function sample()
    local honey = Player.honey()
    if type(honey) ~= "number" then
        return
    end
    startHoney = startHoney or honey
    if lastHoney and honey > lastHoney then
        earned += honey - lastHoney
        local piece = currentPiece()
        history[piece] = (history[piece] or 0) + (honey - lastHoney)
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
    startHoney = nil
    earned = 0
    table.clear(history)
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

-- Net change since the start (negative after spending more than earned).
function Stats.honeyGained()
    ensureSampling()
    sample()
    return startHoney and (Player.honey() - startHoney) or 0
end

-- Honey earned since the start, ignoring spending.
function Stats.honeyEarned()
    ensureSampling()
    sample()
    return earned
end

function Stats.honeyPerHour()
    local hours = Stats.uptime() / 3600
    if hours < 1 / 120 then
        return 0
    end
    return Stats.honeyEarned() / hours
end

-- Honey earned in each HISTORY_SECONDS since the start, oldest first (the last one still running).
function Stats.history()
    ensureSampling()
    sample()
    local list = {}
    for piece = math.max(1, currentPiece() - HISTORY_LENGTH + 1), currentPiece() do
        table.insert(list, history[piece] or 0)
    end
    return list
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
