--[[
    Tabs/Property.lua
    Land: Get Land and Max Land (Features/Land.lua).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Land = require("Features/Land")

return function(window)
    local tab = window:AddTab({ Name = "Property", Split = true })
    local land = tab:AddCard("Land")
    local line = land:AddLabel({ Text = "", Sub = true })
    land:AddButton({
        Text = "Get Land",
        Confirm = "Press again to buy",
        Tooltip = "Buys the free plot nearest to you, at the land shop's price. Load your save slot first",
        Callback = function()
            local ok, why = Land.get()
            window:Notify("Get Land", ok and "The plot is yours" or why, 5)
        end,
    })
    land:AddButton({
        Text = "Max Land",
        Confirm = "Press again to buy it all",
        Tooltip = "Buys every extension your plot does not have yet, one after the other, at the land shop's price. It stops when your money runs out",
        Callback = function()
            local bought, why = Land.max()
            window:Notify("Max Land", ("%d bought. %s"):format(bought, why or "You have all of it now"), 6)
        end,
    })
    tab:Loop("land.count", 1, function()
        local count, all = Land.count()
        line:Set(count > 0 and ("%d of %d squares"):format(count, all) or "No land yet")
    end)
end
