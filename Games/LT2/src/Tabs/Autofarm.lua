--[[
    Tabs/Autofarm.lua
    left   Wood Farm: which trees, with or without a truck, Start / Stop, a bar
    right  This Run: money, money an hour, trees, time.   Best Trees Now: the best of each kind that stands in the game
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bar = require("UI/Bar")
local Create = require("UI/Create")
local Shop = require("Game/Shop")
local Trees = require("Game/Trees")
local Util = require("Core/Util")
local Widgets = require("UI/Widgets")
local WoodFarm = require("Features/WoodFarm")

local OFFERS = 6 -- lines
local LOOK = 5 -- s between two looks at them

return function(window)
    local tab = window:AddTab({ Name = "Autofarm", Split = true })
    local card = tab:AddCard("Wood Farm")
    local options = { WoodFarm.BEST }
    for _, name in ipairs(Trees.NAMES) do
        table.insert(options, name)
    end
    card:AddDropdown({
        Text = "Tree",
        Flag = "farm.tree",
        Options = options,
        Wide = true,
        Tooltip = "Best Money takes whatever pays the most for the time it needs: big trees with a thin trunk and dear wood first",
    })
    card:AddSwitch({
        Text = "Use My Truck",
        Flag = "farm.fast",
        Tooltip = "Much faster. Your character gets into an empty truck of yours that stands free, and with it holds all the wood at once. It goes back to its place at the end. Without one it works on foot",
    })
    card:AddSwitch({
        Text = "Use Axes From My Land",
        Flag = "farm.axes",
        Tooltip = "Many axes are made for one kind of tree. When one that lies on your land is clearly faster than those you carry, your character fetches it first and lays it back at the end. Axes in your trucks stay there",
    })
    local axes = card:AddLabel({ Text = "", Sub = true })
    local button = card:AddButton({
        Text = "Start Farming",
        Kind = "primary",
        Tooltip = "Cuts trees and sells the wood at Wood R Us, one after the other, until you press Stop. You walk on as a phantom meanwhile. Wood that you had before is left alone, but for what lies at the dropoff",
        Callback = function()
            if WoodFarm.running() then
                WoodFarm.stop()
                return
            end
            local ok, why = WoodFarm.start()
            if not ok then
                window:Notify("Autofarm", why, 4)
            end
        end,
    })
    local bar = Bar.new(card.Box, Create.nextOrder(), 90)

    local result = tab:AddCard("This Run", true)
    local tiles = Widgets.tiles(result, { { "Made", "Per Hour" }, { "Trees", "Time" } })
    local chart = Widgets.columns(result, {
        Text = "Made per minute",
        Count = WoodFarm.BARS,
        From = "12 min ago",
        Empty = "nothing yet",
        Describe = function(ago, text)
            return ago == 0 and "now: " .. text or ("%d min ago: %s"):format(ago, text)
        end,
    })
    local offers = tab:AddCard("Best Trees Now", true)
    local lines = Widgets.lines(offers, OFFERS)

    local function money(value)
        return "$" .. Util.formatNumber(value)
    end
    local looked = -math.huge
    local function refresh()
        local running, state = WoodFarm.running(), WoodFarm.state
        button:SetText(running and "Stop" or "Start Farming")
        bar.Frame.Visible = running or state.text ~= ""
        if state.text ~= "" then
            bar:Set(running and state.doing or state.text, "$" .. Shop.commas(state.spent), running and state.share or 0, false)
        end
        tiles:Set("Made", money(state.spent))
        tiles:Set("Per Hour", money(WoodFarm.perHour()))
        tiles:Set("Trees", tostring(state.done))
        tiles:Set("Time", Util.formatDuration(WoodFarm.uptime()))
        chart:Set(WoodFarm.history(), money)
        if os.clock() - looked > LOOK then
            looked = os.clock()
            local list = {}
            for index, one in ipairs(WoodFarm.offers()) do
                if index <= OFFERS then
                    table.insert(list, { one.name, ("$%s, %d s"):format(Util.formatNumber(one.worth), math.ceil(one.seconds)) })
                end
            end
            if #list == 0 then
                looked = os.clock() - LOOK + 1
                list = { { Trees.axe("Oak") and "Looking for trees" or "You need an axe", "" } }
            end
            lines:Set(list)
            axes:Set(WoodFarm.axes())
        end
    end
    tab:Loop("farm.state", 0.2, refresh)
end
