--[[
    Tabs/Hive.lua
    Hive claiming, hive slots, egg hatching and the bee roller.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local TaskManager = require("Core/TaskManager")
local Hive = require("Game/Hive")

return function(window)
    local tab = window:AddTab({ Name = "Hive", Icon = "B", Split = true })

    local hive = tab:AddSection("Hive")
    hive:AddSwitch({ Text = "Auto claim hive", Flag = "hive.autoclaim" })
    hive:AddSwitch({ Text = "Buy hive slots", Flag = "hive.buyslots", Tooltip = "Buys slots until 50 or out of honey" })
    local cellsLabel = hive:AddLabel({ Text = "Cells: -", Sub = true })
    TaskManager:Loop("ui.hive", 3, function()
        local owned = Hive.owned()
        if owned then
            cellsLabel:Set(("Cells unlocked: %d, empty: %d"):format(Hive.unlockedCount(), #Hive.emptyCells()))
        else
            cellsLabel:Set("No hive claimed")
        end
    end)

    local eggs = tab:AddSection("Eggs")
    eggs:AddSwitch({ Text = "Hatch into empty cells", Flag = "hive.hatch" })
    eggs:AddDropdown({ Text = "Egg", Flag = "hive.hatchegg", Options = Data.Eggs })

    local roller = tab:AddSection("Bee Roller", true)
    roller:AddSwitch({ Text = "Enabled", Flag = "hive.roller", Tooltip = "Stops by itself when a target is rolled" })
    roller:AddDropdown({ Text = "Mode", Flag = "hive.rollermode", Options = Data.RollerModes })
    roller:AddSlider({ Text = "Cell X (column)", Flag = "hive.cellx", Min = 1, Max = 5 })
    roller:AddSlider({ Text = "Cell Y (row)", Flag = "hive.celly", Min = 1, Max = 10 })
    roller:AddModal({ Text = "Targets", Flag = "hive.targets", Options = Data.beeTargetOptions })
    roller:AddSwitch({ Text = "Require gifted", Flag = "hive.requiregifted" })
    roller:AddSlider({ Text = "Max uses", Flag = "hive.maxuses", Min = 1, Max = 500 })
    roller:AddLabel({
        Text = "Royal Jelly mode rolls until a target bee. Gifted Basic mode uses Basic Eggs until the cell holds a gifted Basic Bee.",
        Sub = true,
    })

    return tab
end
