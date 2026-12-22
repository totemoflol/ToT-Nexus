--[[
    Tabs/Toys.lua
    Atlas's Toys tab. Folder order and the open folders (Progression,
    Miscellaneous) are from screenshots of Atlas v1.0; closed folders are
    filled from Atlas's toys.* / dispensers.* / amulet.* config keys and
    handlers. " !" marks Atlas features Atlas X does not have yet; Atlas X's
    own extras follow Atlas's controls in the same folder.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Pacer = require("Loading/Pacer")
local Config = require("Configuration/ConfigManager")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local MemoryMatch = require("Features/Toys/MemoryMatch")
local Dispensers = require("Features/Toys/Dispensers")
local StickerStacker = require("Features/Toys/StickerStacker")
local WindShrine = require("Features/Toys/WindShrine")
local AutoProgression = require("Features/Progression/AutoProgression")

-- Atlas has one switch per toy; each is one entry of Atlas X's toys.list.
local function toySwitch(section, text, toy)
    section:AddSwitch({
        Text = text,
        Flag = "toys.list",
        Member = toy,
        Callback = function(on)
            if on and not Config.get("toys.enabled") then
                Config.set("toys.enabled", true) -- the master switch follows
            end
        end,
    })
end

-- Atlas's Memory Match switches work on their own; Atlas X's master switch
-- follows when one is turned on.
local function gameSwitch(section, text, flag)
    section:AddSwitch({
        Text = text,
        Flag = flag,
        Callback = function(on)
            if on and not Config.get("memorymatch.enabled") then
                Config.set("memorymatch.enabled", true)
            end
        end,
    })
end

-- Atlas's "Auto Royal Jelly" / "Auto Gifted Basic Bee" are Atlas X's bee
-- roller in that mode.
local function rollerSwitch(section, text, mode)
    section:AddSwitch({
        Text = text,
        Tooltip = "Rolls the cell set under Bee Roller until a target is rolled",
        Compute = {
            Flags = { "hive.roller", "hive.rollermode" },
            Get = function()
                return Config.get("hive.roller") == true and Config.get("hive.rollermode") == mode
            end,
            Set = function(on)
                if on then
                    Config.set("hive.rollermode", mode)
                    Config.set("hive.roller", true)
                elseif Config.get("hive.rollermode") == mode then
                    Config.set("hive.roller", false)
                end
            end,
        },
    })
end

return function(window)
    local tab = window:AddTab({ Name = "Toys", Split = true })

    -- Left column ------------------------------------------------------------
    local toys = tab:AddSection("Dispensers", false, true)
    toys:AddSwitch({ Text = "Auto Dispensers", Flag = "toys.enabled", Tooltip = "Master switch for every toy, dispenser and booster on this tab" })
    toys:AddSwitch({
        Text = "Only What Progression Needs",
        Flag = "toys.onlyneeded",
        Tooltip = "With Auto Progression on, skip dispensers the route has no use for. Ones you cannot use or reach are always skipped",
    })
    toys:AddHeading("Claim")
    toySwitch(toys, "Treat Dispenser", "Treat Dispenser")
    toySwitch(toys, "Strawberry Dispenser", "Strawberry Dispenser")
    toySwitch(toys, "Coconut Dispenser", "Coconut Dispenser")
    toySwitch(toys, "Glue Dispenser", "Glue Dispenser")
    toySwitch(toys, "Royal Jelly Dispenser", "Free Royal Jelly Dispenser")
    toySwitch(toys, "Ant Pass Dispenser", "Free Ant Pass Dispenser")
    toySwitch(toys, "Robo Pass Dispenser", "Free Robo Pass Dispenser")
    -- Atlas X
    toySwitch(toys, "Honey Dispenser", "Honey Dispenser")
    toySwitch(toys, "Blueberry Dispenser", "Blueberry Dispenser")
    toys:AddHeading("Boosters")
    toys:AddSwitch({ Text = "Use Field Boosters", Flag = "toys.usebooster" })
    toys:AddModal({ Text = "Boosters", Flag = "toys.boosters", Options = Data.toyNames(Data.Boosters) })
    toys:AddMissing("Dropdown", "Booster Field Blacklist")
    toys:AddHeading("Timers")
    local timers = toys:AddLabel({ Text = Dispensers.describe(), Sub = true })
    toys:AddButton({ Text = "Reset Timers", Callback = Dispensers.resetTimers })

    local memory = tab:AddSection("Memory Match", false, true)
    memory:AddSwitch({ Text = "Auto Memory Match", Flag = "memorymatch.enabled", Tooltip = "Master switch: play the games switched on below when they are ready" })
    memory:AddHeading("Games")
    gameSwitch(memory, "Memory Match", "memorymatch.basic")
    gameSwitch(memory, "Mega Memory Match", "memorymatch.mega")
    gameSwitch(memory, "Extreme Memory Match", "memorymatch.extreme")
    gameSwitch(memory, "Winter Memory Match", "memorymatch.winter")
    -- Atlas X
    gameSwitch(memory, "Night Memory Match", "memorymatch.night")
    local memoryStatus = memory:AddLabel({ Text = MemoryMatch.status(), Sub = true })
    memory:AddButton({ Text = "Reset Timers", Callback = MemoryMatch.resetTimers })

    local shrine = tab:AddSection("Wind Shrine", false, true)
    shrine:AddSwitch({ Text = "Auto Wind Shrine", Flag = "toys.windshrine" })
    shrine:AddDropdown({ Text = "Item", Flag = "toys.windshrineitem", Options = Data.WindShrineItems })
    shrine:AddSlider({ Text = "Amount", Flag = "toys.windshrineamount", Min = 1, Max = 100 })
    -- Atlas handler 66 displays the player's cached Wind Shrine favour.
    local favour = shrine:AddLabel({ Text = "Favour: -", Sub = true })
    local warnedFavour = false
    tab:Loop("ui.toys.favour", 5, function()
        if shrine.Collapsed or not Pacer.isComplete() then
            return
        end
        local stats = GameModules.stats()
        local wind = stats and stats.WindShrine
        local value = type(wind) == "table" and tonumber(wind.WindyFavor)
        if value then
            favour:Set("Favour: " .. Util.formatNumber(value))
        else
            favour:Set("Favour: Unavailable")
            if not warnedFavour then
                warnedFavour = true
                Logger.warn("[Wind Shrine Favour FAIL] Favour is unavailable in player stats")
            end
        end
    end)
    -- Atlas X
    shrine:AddSlider({ Text = "Every", Flag = "toys.windshrineinterval", Min = 5, Max = 240, Step = 5, Suffix = "m" })
    shrine:AddButton({
        Text = "Donate Now",
        Kind = "primary",
        Callback = function()
            WindShrine.donate(nil)
        end,
    })

    -- Atlas toys.materials (Atlas logs "Using material:"); Atlas X uses items on a timer
    local materials = tab:AddSection("Materials", false, true)
    materials:AddSwitch({ Text = "Auto Use Materials", Flag = "items.autouse" })
    materials:AddModal({ Text = "Materials", Flag = "items.list", Options = Data.UsableItems })
    materials:AddSlider({ Text = "Use Every", Flag = "items.interval", Min = 5, Max = 600, Step = 5, Suffix = "s" })

    local stickers = tab:AddSection("Stickers", false, true)
    stickers:AddSwitch({ Text = "Auto Sticker Stacker", Flag = "toys.stickerstacker" })
    stickers:AddDropdown({ Text = "Stack Method", Flag = "toys.stackselect", Options = Data.StickerStackItems })
    stickers:AddMissing("Dropdown", "Stickers To Stack")
    stickers:AddMissing("Switch", "Auto Delete Stickers")
    stickers:AddMissing("Dropdown", "Stickers To Delete")
    -- Atlas X
    stickers:AddSlider({ Text = "Every", Flag = "toys.stackinterval", Min = 1, Max = 120, Suffix = "m" })
    stickers:AddButton({ Text = "Activate Now", Callback = StickerStacker.activate })

    -- [Atlas shot] status lines, Auto Progression, Show Blender Messages, an
    -- "Import Route" box and Export / Reset Route buttons.
    local progression = tab:AddSection("Progression")
    progression:AddSwitch({
        Text = "Auto Progression",
        Flag = "progression.enabled",
        Tooltip = "Works through the route in order: purchases, bees (hive slots + basic eggs), fields, codes. A route is built in; paste your own under Route",
    })
    local progressionStatus = progression:AddLabel({ Text = AutoProgression.status(), Sub = true })
    progression:AddSwitch({ Text = "Equip After Buying", Flag = "progression.equip", Tooltip = "Put on a bought collector or accessory when it beats what you wear in that slot" })
    progression:AddSwitch({
        Text = "Farm Best Field",
        Flag = "progression.bestfield",
        Tooltip = "Send Autofarm to the best field your bee count allows (quest farming comes first)",
    })
    progression:AddDropdown({ Text = "Field Colour", Flag = "progression.fieldcolor", Options = { "Any", "White", "Red", "Blue" } })
    progression:AddTextbox({ Text = "Keep Honey", Flag = "progression.keephoney", Numeric = true, Min = 0, Placeholder = "0" })
    progression:AddSlider({ Text = "Check Every", Flag = "progression.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
    progression:AddHeading("Bees")
    progression:AddSwitch({ Text = "No Basic Bees", Flag = "progression.nobasic", Tooltip = "A Royal Jelly on every plain Basic Bee, bought when the honey is there (250k each). Gifted Basic Bees are left alone" })
    progression:AddSwitch({ Text = "Roll Gifted Basic Bee", Flag = "progression.giftedbasic", Tooltip = "Alternates Basic eggs and Royal Jelly on one low bee until a Gifted Basic Bee comes out. Uses what you own, and buys only with honey above 10M" })
    progression:AddSlider({ Text = "Gifted Basic From Bees", Flag = "progression.giftedbasicbees", Min = 10, Max = 50, Step = 1 })
    progression:AddHeading("Route")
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
    local routeButtons = progression:AddRow()
    routeButtons:AddButton({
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
    routeButtons:AddButton({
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
    progression:AddMissing("Switch", "Show Blender Messages", { Note = "Not available." })

    -- Right column -----------------------------------------------------------
    -- [Atlas shot] open, these four
    local misc = tab:AddSection("Miscellaneous", true)
    toySwitch(misc, "Auto Honeystorm", "Honeystorm")
    toySwitch(misc, "Auto Wealth Clock", "Wealth Clock")
    toySwitch(misc, "Auto Sprout Summoner", "Sprout Summoner")
    toySwitch(misc, "Auto Meteor Shower", "Mythic Meteor Shower")

    local dapper = tab:AddSection("Dapper Bear Shop", true, true, { Missing = true })
    dapper:AddMissing("Switch", "Auto Dapper Bear Shop")

    local nectar = tab:AddSection("Nectar Condenser", true, true, { Missing = true })
    nectar:AddMissing("Switch", "Auto Nectar Condenser")
    nectar:AddMissing("Dropdown", "Nectars")

    local moon = tab:AddSection("Auto Moon Amulet", true, true, { Missing = true })
    moon:AddMissing("Switch", "Auto Moon Amulet")
    moon:AddMissing("Dropdown", "Moon Amulet Stats")

    local star = tab:AddSection("Auto Star Amulet", true, true, { Missing = true })
    star:AddMissing("Switch", "Auto Star Amulet")
    star:AddMissing("Dropdown", "Star Amulet Stats")

    -- Atlas hive.* / "Auto Royal Jelly" / "Auto Gifted Basic Bee" / "Auto Mutations"
    local hive = tab:AddSection("Hive", true, true)
    rollerSwitch(hive, "Auto Royal Jelly", "Royal Jelly")
    rollerSwitch(hive, "Auto Gifted Basic Bee", "Gifted Basic")
    hive:AddMissing("Switch", "Auto Mutations")
    hive:AddMissing("Switch", "Roll Double")
    hive:AddMissing("Switch", "Auto BQ Delete")
    hive:AddMissing("Switch", "Auto BQ Buy")
    -- Atlas X
    hive:AddSlider({ Text = "Cell X (column)", Flag = "hive.cellx", Min = 1, Max = 5 })
    hive:AddSlider({ Text = "Cell Y (row)", Flag = "hive.celly", Min = 1, Max = 10 })
    hive:AddModal({ Text = "Targets", Flag = "hive.targets", Options = Data.beeTargetOptions })
    hive:AddSwitch({ Text = "Require Gifted", Flag = "hive.requiregifted" })
    hive:AddSlider({ Text = "Max Uses", Flag = "hive.maxuses", Min = 1, Max = 500 })
    hive:AddSwitch({ Text = "Auto Claim Hive", Flag = "hive.autoclaim" })
    hive:AddSwitch({ Text = "Buy Hive Slots", Flag = "hive.buyslots", Tooltip = "Buys slots until 50 or out of honey" })
    hive:AddSwitch({ Text = "Hatch Into Empty Cells", Flag = "hive.hatch" })
    hive:AddDropdown({ Text = "Egg", Flag = "hive.hatchegg", Options = Data.Eggs })
    local cellsLabel = hive:AddLabel({ Text = "Cells: -", Sub = true })

    tab:Loop("ui.toys", 2, function()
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
