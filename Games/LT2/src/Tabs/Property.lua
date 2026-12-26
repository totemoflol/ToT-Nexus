--[[
    Tabs/Property.lua
    Land (Features/Land.lua). Without a plot: Get Land, a button. With one: Expand Land, a switch that opens the view from above
    (UI/ExpandView.lua), and Max Land. Only what fits is shown.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local ExpandView = require("UI/ExpandView")
local Land = require("Features/Land")

return function(window)
    local tab = window:AddTab({ Name = "Property", Split = true })
    local land = tab:AddCard("Land")
    local line = land:AddLabel({ Text = "", Sub = true })
    local get = land:AddButton({
        Text = "Get Land",
        Confirm = "Press again to buy",
        Tooltip = "Buys the free plot nearest to you, at the land shop's price. Load your save slot first",
        Callback = function()
            local ok, why = Land.get()
            window:Notify("Get Land", ok and "The plot is yours" or why, 5)
        end,
    })
    local expand = land:AddSwitch({
        Text = "Expand Land",
        Flag = "land.expand",
        Tooltip = "Shows your plot from above with the squares you can still buy around it, each with its price. Press one to buy it. Done, or this switch, takes you back",
    })
    local max = land:AddButton({
        Text = "Max Land",
        Confirm = "Press again to buy it all",
        Tooltip = "Buys every square you do not have yet, one after the other. It stops when your money runs out",
        Callback = function()
            local bought, why = Land.max()
            window:Notify("Max Land", ("%d bought. %s"):format(bought, why or "You have all of it now"), 6)
        end,
    })

    Config.onChanged("land.expand", function(on)
        if not on then
            ExpandView.close()
            return
        end
        local why = Land.plot() and #Land.open() == 0 and "You have all 25 squares already" or nil
        local ok = false
        if not why then
            ok, why = ExpandView.open(window, function()
                Config.set("land.expand", false)
            end)
        end
        if not ok then
            window:Notify("Expand Land", why, 4)
            Config.set("land.expand", false)
        end
    end)

    local function refresh()
        local count, all = Land.count()
        get.Frame.Visible = count == 0
        expand.Frame.Visible = count > 0
        max.Frame.Visible = count > 0
        if count == 0 then
            line:Set("No land yet")
        elseif count >= all then
            line:Set(("%d of %d squares, all yours"):format(count, all))
        else
            line:Set(("%d of %d squares, next %s, all the rest %s"):format(count, all, ExpandView.money(Land.price(count)), ExpandView.money(Land.priceOfAll())))
        end
    end
    refresh()
    tab:Loop("land.count", 0.5, refresh)
end
