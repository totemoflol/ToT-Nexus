--[[
    Tabs/Toys.lua
    Laid out like Atlas's Toys tab: dispensers, Memory Match, Wind Shrine,
    stickers and Auto Progression on the left; items, boosters and the hive
    on the right.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Data = require("Game/Data")
local TaskManager = require("Core/TaskManager")
local Hive = require("Game/Hive")
local MemoryMatch = require("Features/Toys/MemoryMatch")
local Dispensers = require("Features/Toys/Dispensers")
local StickerStacker = require("Features/Toys/StickerStacker")
local WindShrine = require("Features/Toys/WindShrine")
local AutoProgression = require("Features/Progression/AutoProgression")

return function(window)
    local tab = window:AddTab({ Name = "Toys", Icon = "T", Split = true })

    -- Left ---------------------------------------------------------------------
    local toys = tab:AddSection("Dispensers", false, true)
    toys:AddSwitch({ Text = "Auto Dispensers", Flag = "toys.enabled", Tooltip = "Walk to toys and claim them when ready" })
    toys:AddModal({ Text = "Toys", Flag = "toys.list", Options = Data.toyNames() })
    local timers = toys:AddLabel({ Text = Dispensers.describe(), Sub = true })
    toys:AddButton({ Text = "Reset Timers", Callback = Dispensers.resetTimers })

    local memory = tab:AddSection("Memory Match", false, true)
    memory:AddSwitch({ Text = "Auto Memory Match", Flag = "memorymatch.enabled", Tooltip = "Play the selected Memory Match games when they are ready" })
    memory:AddSwitch({ Text = "Memory Match", Flag = "memorymatch.basic" })
    memory:AddSwitch({ Text = "Mega Memory Match", Flag = "memorymatch.mega" })
    memory:AddSwitch({ Text = "Night Memory Match", Flag = "memorymatch.night" })
    memory:AddSwitch({ Text = "Extreme Memory Match", Flag = "memorymatch.extreme" })
    memory:AddSwitch({ Text = "Winter Memory Match", Flag = "memorymatch.winter" })
    local memoryStatus = memory:AddLabel({ Text = MemoryMatch.status(), Sub = true })
    memory:AddButton({ Text = "Reset Memory Match Timers", Callback = MemoryMatch.resetTimers })

    local shrine = tab:AddSection("Wind Shrine", false, true)
    shrine:AddSwitch({ Text = "Auto Wind Shrine", Flag = "toys.windshrine" })
    shrine:AddDropdown({ Text = "Item", Flag = "toys.windshrineitem", Options = Data.WindShrineItems })
    shrine:AddSlider({ Text = "Amount", Flag = "toys.windshrineamount", Min = 1, Max = 100 })
    shrine:AddSlider({ Text = "Every", Flag = "toys.windshrineinterval", Min = 5, Max = 240, Step = 5, Suffix = "m" })
    shrine:AddButton({
        Text = "Donate Now",
        Callback = function()
            WindShrine.donate(nil)
        end,
    })

    local stacker = tab:AddSection("Stickers", false, true)
    stacker:AddSwitch({ Text = "Auto Sticker Stacker", Flag = "toys.stickerstacker" })
    stacker:AddDropdown({ Text = "Item", Flag = "toys.stackselect", Options = Data.StickerStackItems })
    stacker:AddSlider({ Text = "Every", Flag = "toys.stackinterval", Min = 1, Max = 120, Suffix = "m" })
    stacker:AddButton({ Text = "Activate Now", Callback = StickerStacker.activate })

    -- [Atlas shot] Atlas keeps Auto Progression here: status lines, the
    -- switch, an "Import Route" box and Export / Reset Route buttons.
    local progression = tab:AddSection("Progression")
    progression:AddLabel("Route format: Atlas's (config toys.route).")
    local progressionStatus = progression:AddLabel(AutoProgression.status())
    progression:AddSwitch({
        Text = "Auto Progression",
        Flag = "progression.enabled",
        Tooltip = "Works through the route in order: purchases, bees (hive slots + basic eggs), fields, codes",
    })
    progression:AddSwitch({ Text = "Equip After Buying", Flag = "progression.equip" })
    progression:AddSwitch({
        Text = "Farm Best Field",
        Flag = "progression.bestfield",
        Tooltip = "Send Autofarm to the best field your bee count allows (quest farming comes first)",
    })
    progression:AddDropdown({ Text = "Field Colour", Flag = "progression.fieldcolor", Options = { "Any", "White", "Red", "Blue" } })
    progression:AddTextbox({ Text = "Keep Honey", Flag = "progression.keephoney", Numeric = true, Min = 0, Placeholder = "0" })
    progression:AddSlider({ Text = "Check Every", Flag = "progression.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
    local routeBox
    routeBox = progression:AddTextbox({
        Placeholder = "Import Route",
        Tooltip = "Paste a route (JSON) and press Enter",
        Callback = function(text)
            if type(text) ~= "string" or text == "" then
                return
            end
            local _, message = AutoProgression.importRoute(text)
            window:Notify("Auto Progression", message)
            routeBox:Set("")
        end,
    })
    progression:AddButton({
        Text = "Export Route",
        Callback = function()
            local json = AutoProgression.exportRoute()
            if Env.setclipboard and json then
                Env.setclipboard(json)
                window:Notify("Auto Progression", "Exported route to clipboard")
            else
                window:Notify("Auto Progression", "Clipboard is not available in this executor")
            end
        end,
    })
    progression:AddButton({
        Text = "Reset Route",
        Callback = function()
            AutoProgression.resetRoute()
            window:Notify("Auto Progression", "Using the built-in route")
        end,
    })
    progression:AddButton({
        Text = "Reset Progress",
        Callback = function()
            AutoProgression.resetProgress()
            window:Notify("Auto Progression", "Route progress reset")
        end,
    })

    -- Right --------------------------------------------------------------------
    local misc = tab:AddSection("Miscellaneous", true)
    misc:AddSwitch({ Text = "Auto Use Items", Flag = "items.autouse" })
    misc:AddModal({ Text = "Items", Flag = "items.list", Options = Data.UsableItems })
    misc:AddSlider({ Text = "Use Every", Flag = "items.interval", Min = 5, Max = 600, Step = 5, Suffix = "s" })
    misc:AddSwitch({ Text = "Use Field Boosters", Flag = "toys.usebooster" })
    misc:AddModal({ Text = "Boosters", Flag = "toys.boosters", Options = Data.toyNames(Data.Boosters) })

    local hive = tab:AddSection("Hive", true, true)
    hive:AddSwitch({ Text = "Auto Claim Hive", Flag = "hive.autoclaim" })
    hive:AddSwitch({ Text = "Buy Hive Slots", Flag = "hive.buyslots", Tooltip = "Buys slots until 50 or out of honey" })
    hive:AddSwitch({ Text = "Hatch Into Empty Cells", Flag = "hive.hatch" })
    hive:AddDropdown({ Text = "Egg", Flag = "hive.hatchegg", Options = Data.Eggs })
    local cellsLabel = hive:AddLabel({ Text = "Cells: -", Sub = true })

    local roller = tab:AddSection("Bee Roller", true, true)
    roller:AddSwitch({ Text = "Auto Roll", Flag = "hive.roller", Tooltip = "Stops by itself when a target is rolled" })
    roller:AddDropdown({ Text = "Mode", Flag = "hive.rollermode", Options = Data.RollerModes })
    roller:AddSlider({ Text = "Cell X (column)", Flag = "hive.cellx", Min = 1, Max = 5 })
    roller:AddSlider({ Text = "Cell Y (row)", Flag = "hive.celly", Min = 1, Max = 10 })
    roller:AddModal({ Text = "Targets", Flag = "hive.targets", Options = Data.beeTargetOptions })
    roller:AddSwitch({ Text = "Require Gifted", Flag = "hive.requiregifted" })
    roller:AddSlider({ Text = "Max Uses", Flag = "hive.maxuses", Min = 1, Max = 500 })
    roller:AddLabel({
        Text = "Royal Jelly mode rolls until a target bee. Gifted Basic mode uses Basic Eggs until the cell holds a gifted Basic Bee.",
        Sub = true,
    })

    TaskManager:Loop("ui.toys", 2, function()
        timers:Set(Dispensers.describe())
        memoryStatus:Set(MemoryMatch.status())
        progressionStatus:Set(AutoProgression.status())
        if Hive.owned() then
            cellsLabel:Set(("Cells unlocked: %d, empty: %d"):format(Hive.unlockedCount(), #Hive.emptyCells()))
        else
            cellsLabel:Set("No hive claimed")
        end
    end)

    return tab
end
