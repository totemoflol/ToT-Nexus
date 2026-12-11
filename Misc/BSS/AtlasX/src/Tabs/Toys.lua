--[[
    Tabs/Toys.lua
    Dispensers, boosters, Sticker Stacker, Wind Shrine and item use.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local TaskManager = require("Core/TaskManager")
local Dispensers = require("Features/Toys/Dispensers")
local StickerStacker = require("Features/Toys/StickerStacker")
local WindShrine = require("Features/Toys/WindShrine")

return function(window)
    local tab = window:AddTab({ Name = "Toys", Icon = "T", Split = true })

    local toys = tab:AddSection("Dispensers & Toys")
    toys:AddSwitch({ Text = "Enabled", Flag = "toys.enabled", Tooltip = "Walk to toys and claim them when ready" })
    toys:AddModal({ Text = "Toys", Flag = "toys.list", Options = Data.toyNames() })
    local timers = toys:AddLabel({ Text = Dispensers.describe(), Sub = true })
    TaskManager:Loop("ui.toys", 2, function()
        timers:Set(Dispensers.describe())
    end)
    toys:AddButton({ Text = "Reset Timers", Callback = Dispensers.resetTimers })

    local boosters = tab:AddSection("Field Boosters")
    boosters:AddSwitch({ Text = "Use boosters", Flag = "toys.usebooster" })
    boosters:AddModal({ Text = "Boosters", Flag = "toys.boosters", Options = Data.toyNames(Data.Boosters) })

    local stacker = tab:AddSection("Sticker Stacker", true)
    stacker:AddSwitch({ Text = "Enabled", Flag = "toys.stickerstacker" })
    stacker:AddDropdown({ Text = "Item", Flag = "toys.stackselect", Options = Data.StickerStackItems })
    stacker:AddSlider({ Text = "Every", Flag = "toys.stackinterval", Min = 1, Max = 120, Suffix = "m" })
    stacker:AddButton({ Text = "Activate Now", Callback = StickerStacker.activate })

    local shrine = tab:AddSection("Wind Shrine", true)
    shrine:AddSwitch({ Text = "Enabled", Flag = "toys.windshrine" })
    shrine:AddDropdown({ Text = "Item", Flag = "toys.windshrineitem", Options = Data.WindShrineItems })
    shrine:AddSlider({ Text = "Amount", Flag = "toys.windshrineamount", Min = 1, Max = 100 })
    shrine:AddSlider({ Text = "Every", Flag = "toys.windshrineinterval", Min = 5, Max = 240, Step = 5, Suffix = "m" })
    shrine:AddButton({
        Text = "Donate Now",
        Callback = function()
            WindShrine.donate(nil)
        end,
    })

    local items = tab:AddSection("Use Items", true)
    items:AddSwitch({ Text = "Auto use items", Flag = "items.autouse" })
    items:AddModal({ Text = "Items", Flag = "items.list", Options = Data.UsableItems })
    items:AddSlider({ Text = "Use every", Flag = "items.interval", Min = 5, Max = 600, Step = 5, Suffix = "s" })

    return tab
end
