--[[
    Features/Home/Stats.lua
    Session statistics shown on the Home tab and sent by the webhook
    (Atlas tracked honey at start / honey per hour the same way).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Player = require("Game/Player")
local Util = require("Core/Util")

local Stats = {}

local startClock = os.clock()
local startHoney = nil
local counters = {}

function Stats.reset()
    startClock = os.clock()
    startHoney = Player.honey()
    table.clear(counters)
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
    if not startHoney then
        startHoney = Player.honey()
    end
    return math.max(Player.honey() - startHoney, 0)
end

function Stats.honeyPerHour()
    local hours = Stats.uptime() / 3600
    if hours < 1 / 120 then
        return 0
    end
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

return Stats
