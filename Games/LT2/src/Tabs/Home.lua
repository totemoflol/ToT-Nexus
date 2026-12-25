--[[
    Tabs/Home.lua
    left   Money: what you have, what came in and went out, a chart
    right  Session, My Items
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Stats = require("Features/Stats")
local Util = require("Core/Util")
local Widgets = require("UI/Widgets")

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local KINDS = 6 -- lines under My Items

local function money(value)
    return "$" .. Util.formatNumber(value)
end

local function ping()
    local ok, value = pcall(function()
        return Players.LocalPlayer:GetNetworkPing() * 1000
    end)
    return ok and ("%d ms"):format(value) or "-"
end

local function clock()
    local minutes = math.floor(Lighting.ClockTime * 60)
    return ("%02d:%02d"):format(minutes // 60 % 24, minutes % 60)
end

return function(window)
    local tab = window:AddTab({ Name = "Home", Split = true })

    local cash = tab:AddCard("Money")
    local tiles = Widgets.tiles(cash, { { "Money", "Per Hour" }, { "Earned", "Spent" } })
    local chart = Widgets.columns(cash, {
        Text = "Earned per 5 min",
        Count = Stats.PERIODS,
        From = "1 h ago",
        Empty = "nothing yet",
        Describe = function(ago, text)
            return ago == 0 and "now: " .. text or ("%d min ago: %s"):format(ago * Stats.PERIOD // 60, text)
        end,
    })
    cash:AddButton({ Text = "Start Counting Again", Tooltip = "Sets Earned, Spent, Per Hour, the chart and the session time back to 0", Callback = Stats.reset })

    local session = tab:AddCard("Session", true)
    local now = Widgets.tiles(session, { { "Time Played", "Players" }, { "Ping", "FPS" }, { "Time In Game", "My Items" } })

    local items = tab:AddCard("My Items", true)
    local lines = Widgets.lines(items, KINDS)

    local frames, since = 0, os.clock()
    window.Maid:Give(game:GetService("RunService").Heartbeat:Connect(function()
        frames += 1
    end))

    tab:Loop("ui.home", 1, function()
        local have = Stats.money()
        tiles:Set("Money", have and money(have) or "-")
        tiles:Set("Per Hour", money(Stats.perHour()))
        tiles:Set("Earned", money(Stats.earned))
        tiles:Set("Spent", money(Stats.spent))
        chart:Set(Stats.history(), money)

        local passed = os.clock() - since
        now:Set("Time Played", Util.formatDuration(Stats.uptime()))
        now:Set("Players", ("%d / %d"):format(#Players:GetPlayers(), Players.MaxPlayers))
        now:Set("Ping", ping())
        now:Set("FPS", passed > 0 and tostring(math.floor(frames / passed + 0.5)) or "-")
        now:Set("Time In Game", clock())
        now:Set("My Items", tostring(Stats.items.total))
        frames, since = 0, os.clock()

        local list = {}
        for kind, count in pairs(Stats.items.kinds) do
            table.insert(list, { kind, count })
        end
        table.sort(list, function(a, b)
            return a[2] == b[2] and a[1] < b[1] or a[2] > b[2]
        end)
        for index = KINDS + 1, #list do -- the rest in the last line
            list[KINDS] = { "Everything Else", list[KINDS][2] + list[index][2] }
            list[index] = nil
        end
        for _, line in ipairs(list) do
            line[2] = tostring(line[2])
        end
        lines:Set(#list > 0 and list or { { "Nothing of yours on the map", "" } })
    end)
end
