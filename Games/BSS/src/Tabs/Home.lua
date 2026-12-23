--[[
    Tabs/Home.lua
    What ToT Hub is doing, this session's numbers, quick switches, the balance between collecting
    and converting, and what comes next. There is no screenshot of Atlas's Home tab, so this is
    ToT Hub's own.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Autofarm = require("Features/Farming/Autofarm")
local Balance = require("Features/Home/Balance")
local Bosses = require("Game/Bosses")
local Convert = require("Features/Farming/Convert")
local Player = require("Game/Player")
local Runner = require("Features/Runner")
local Stats = require("Features/Home/Stats")
local UpNext = require("Features/Home/UpNext")
local Util = require("Core/Util")
local Widgets = require("UI/Widgets")

local UP_NEXT = 6 -- lines
local HISTORY = 18 -- pieces of 10 minutes (Stats.history)

local VERDICT_COLORS = {
    ["Balanced"] = "Good",
    ["Low conversion rate"] = "Caution",
    ["Bag full"] = "Bad",
}

return function(window)
    local tab = window:AddTab({ Name = "Home", Split = true })
    local number = Util.formatNumber

    local status = tab:AddSection("Status")
    local now = Widgets.headline(status)
    local tiles = Widgets.tiles(status, { { "Honey / hour", "Honey" }, { "Gained", "Conversions", "Uptime" } })
    local bag = Widgets.meter(status, "Bag")
    local chart = Widgets.columns(status, {
        Text = "Honey per 10 min",
        Count = HISTORY,
        From = "3 h ago",
        Empty = "nothing yet",
        Describe = function(piecesAgo, value)
            return (piecesAgo == 0 and "now: " or ("%d min ago: "):format(piecesAgo * 10)) .. value
        end,
    })

    -- what comes next: dispensers, planters, Memory Match games and bosses that are switched on
    local upNext = tab:AddSection("Up Next")
    local lines = Widgets.lines(upNext, UP_NEXT)

    -- Quick Actions ------------------------------------------------------------------------------
    local quick = tab:AddSection("Quick Actions", true)
    -- [Atlas] "Stop Everything" is a switch (runtimeFlags.stop): it pauses everything while on and
    -- leaves every setting as it is.
    local stopSwitch = quick:AddSwitch({
        Text = "Stop Everything",
        Default = Runner.isPaused(),
        Tooltip = "Pauses everything while on: nothing moves the character and automation stops. Your settings stay as they are; turn it off to carry on.",
        Callback = Runner.setPaused,
    })
    Runner.onPause(function(paused)
        if stopSwitch:Get() ~= paused then
            stopSwitch:Set(paused)
        end
    end)
    -- [QoL] Config > Interface > Stop Everything Key
    window.OnStopKey = function()
        Runner.setPaused(not Runner.isPaused())
        window:Notify("Stop Everything", Runner.isPaused() and "Paused" or "Resumed", 2)
    end
    quick:AddSwitch({ Text = "Autofarm", Flag = "autofarm.enabled", Tooltip = "Same switch as Farming > Autofarm" })
    quick:AddSwitch({ Text = "Auto Dispensers", Flag = "toys.enabled" })
    quick:AddSwitch({ Text = "Auto Quest", Flag = "autoquest.enabled" })
    local refresh
    local buttons = quick:AddRow()
    buttons:AddButton({
        Text = "Convert Now",
        Kind = "primary",
        Tooltip = "Go to the hive and start making honey",
        Callback = function()
            local ok, err = Convert.convertNow()
            window:Notify("Convert", ok and "Converting" or ("Failed: " .. tostring(err)))
        end,
    })
    buttons:AddButton({
        Text = "Reset Stats",
        Tooltip = "Starts this session's numbers again from zero",
        Callback = function()
            Stats.reset()
            Balance.reset()
            refresh()
        end,
    })

    -- Balance: do the bees convert as fast as the bag fills? (Features/Home/Balance.lua)
    local balance = tab:AddSection("Balance", true)
    local verdict = Widgets.headline(balance)
    local reason = balance:AddLabel({ Text = " ", Sub = true })
    local collecting = Widgets.meter(balance, "Collecting")
    local converting = Widgets.meter(balance, "Converting")

    refresh = function()
        local text = Runner.status()
        local field = tostring(Autofarm.currentField() or "")
        local known = field ~= "" and string.find(text, field, 1, true) ~= nil
        now:Set(text, Runner.isPaused() and "Caution" or Runner.current() and "Good" or "Disabled", not known and field or "")
        tiles:Set("Honey", number(Player.honey()))
        tiles:Set("Honey / hour", number(Stats.honeyPerHour()))
        tiles:Set("Gained", number(Stats.honeyGained()))
        tiles:Set("Conversions", Stats.get("conversions"))
        tiles:Set("Uptime", Util.formatDuration(Stats.uptime()))
        local percent = Player.pollenPercent()
        bag:Set(percent / 100, ("%s / %s  (%d%%)"):format(number(Player.pollen()), number(Player.capacity()), math.floor(percent)))
        chart:Set(Stats.history(), number)

        local result = Balance.status()
        verdict:Set(result.verdict, VERDICT_COLORS[result.verdict] or "Disabled", ("%d%% at the hive"):format(result.share * 100 + 0.5))
        reason:Set(result.reason or (result.collect and "Needs one conversion to compare" or "Needs a few seconds in the field"))
        local fastest = math.max(result.collect or 0, result.convert or 0, 1)
        collecting:Set((result.collect or 0) / fastest, result.collect and (number(result.collect) .. " pollen / s") or "-")
        converting:Set((result.convert or 0) / fastest, result.convert and (number(result.convert) .. " pollen / s") or "-")

        local list = {}
        for index, entry in ipairs(UpNext.list(UP_NEXT)) do
            local ready = entry.Seconds <= 0
            list[index] = { entry.Name, ready and "ready" or Bosses.formatSeconds(entry.Seconds), ready and "Good" or nil }
        end
        if #list == 0 then
            list[1] = { "Nothing with a timer is on", "" }
        end
        lines:Set(list)
    end
    tab:Loop("ui.home", 1, refresh)

    return tab
end
