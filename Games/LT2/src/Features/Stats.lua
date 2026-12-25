--[[
    Features/Stats.lua
    What Home shows: money, what came in and went out since the start, and the player's items by kind.

        Stats.start()    Stats.reset()
        Stats.money() -> number or nil (not there yet)
        Stats.earned, .spent    Stats.uptime()    Stats.perHour()
        Stats.history() -> money earned per PERIOD seconds, oldest first, the last one still growing
        Stats.items -> { total, kinds }

    Loading a save slot sets the money at once: that is nothing earned, so for LOADING seconds after the slot changes the
    money is only taken over.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Items = require("Game/Items")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")

local ITEMS_EVERY = 3 -- s
local LOADING = 15 -- s

local Stats = { PERIOD = 300, PERIODS = 12, earned = 0, spent = 0, items = { total = 0, kinds = {} } }
local startedAt, last, bins = os.clock(), nil, {}
local slot, slotAt = nil, -math.huge

function Stats.money()
    local folder = Players.LocalPlayer:FindFirstChild("leaderstats")
    local value = folder and folder:FindFirstChild("Money")
    return value and value:IsA("ValueBase") and tonumber(value.Value) or nil
end

function Stats.uptime()
    return os.clock() - startedAt
end

-- The first minutes would swing wildly: counted as one minute at least.
function Stats.perHour()
    return Stats.earned / math.max(Stats.uptime(), 60) * 3600
end

function Stats.history()
    local now, list = Stats.uptime() // Stats.PERIOD, {}
    for index = math.max(0, now - Stats.PERIODS + 1), now do
        table.insert(list, bins[index] or 0)
    end
    return list
end

function Stats.reset()
    startedAt, last, bins = os.clock(), Stats.money(), {}
    Stats.earned, Stats.spent = 0, 0
end

local function look()
    local value = Players.LocalPlayer:FindFirstChild("CurrentSaveSlot")
    local current = value and value:IsA("ValueBase") and value.Value or nil
    if current ~= slot then
        slot, slotAt = current, os.clock()
    end
    local money = Stats.money()
    if not money then
        return
    end
    if last and os.clock() - slotAt > LOADING then
        local change = money - last
        if change > 0 then
            Stats.earned += change
            local bin = Stats.uptime() // Stats.PERIOD
            bins[bin] = (bins[bin] or 0) + change
        else
            Stats.spent -= change
        end
    end
    last = money
end

function Stats.start()
    Stats.reset()
    TaskManager:Loop("stats.money", 0.5, look)
    TaskManager:Loop("stats.items", ITEMS_EVERY, function()
        local total, kinds = Items.count()
        Stats.items = { total = total, kinds = kinds }
    end)
end

return Stats
