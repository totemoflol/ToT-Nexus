--[[
    Tabs/Toys.lua
    Atlas's Toys tab. Folder order and the open folders (Progression,
    Miscellaneous) are from screenshots of Atlas v1.0; closed folders are
    filled from Atlas's toys.* / dispensers.* / amulet.* config keys and
    handlers. Atlas X's own extras follow Atlas's controls in the same folder.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Pacer = require("Loading/Pacer")
local Config = require("Configuration/ConfigManager")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local GameModules = require("Game/GameModules")
local StickerNames = require("Game/StickerNames")
local Hive = require("Game/Hive")
local MemoryMatch = require("Features/Toys/MemoryMatch")
local Dispensers = require("Features/Toys/Dispensers")
local StickerStacker = require("Features/Toys/StickerStacker")
local WindShrine = require("Features/Toys/WindShrine")
local NectarCondenser = require("Features/Toys/NectarCondenser")
local Amulets = require("Features/Toys/Amulets")
local DapperShop = require("Features/Toys/DapperShop")
local Beequips = require("Features/Hive/Beequips")
local Mutations = require("Features/Hive/Mutations")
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
    toys:AddSwitch({ Text = "Farm Boosted Field", Flag = "toys.farmboosted", Tooltip = "While a field has a boost of yours (boosters, dice), Autofarm works there" })
    toys:AddModal({ Text = "Booster Field Blacklist", Flag = "toys.boosterblacklist", Options = Fields.names, Tooltip = "Boosts of these fields are ignored" })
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
    stickers:AddModal({ Text = "Stickers To Stack", Flag = "toys.stackstickers", Options = StickerNames, Tooltip = "For Stack Method Stickers: the stickers that may be used up. Vouchers, skins and star signs never are" })
    -- Atlas X
    stickers:AddSlider({ Text = "Every", Flag = "toys.stackinterval", Min = 1, Max = 120, Suffix = "m" })
    stickers:AddButton({
        Text = "Activate Now",
        Callback = function()
            local _, message = StickerStacker.activate()
            window:Notify("Sticker Stacker", message)
        end,
    })
    stickers:AddHeading("Deleting (for good)")
    stickers:AddSwitch({ Text = "Auto Delete Stickers", Flag = "toys.autodelete", Tooltip = "Deletes the ticked stickers from your book and keeps Keep Of Each. They cannot be brought back" })
    stickers:AddModal({ Text = "Stickers To Delete", Flag = "toys.deletestickers", Options = StickerNames })
    stickers:AddSlider({ Text = "Keep Of Each", Flag = "toys.deletekeep", Min = 0, Max = 10 })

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
    progression:AddSwitch({ Text = "Show Blender Messages", Flag = "progression.blendermessages", Tooltip = "A message on screen when the Blender takes, finishes or refuses an order" })

    -- Right column -----------------------------------------------------------
    -- [Atlas shot] open, these four
    local misc = tab:AddSection("Miscellaneous", true)
    toySwitch(misc, "Auto Honeystorm", "Honeystorm")
    toySwitch(misc, "Auto Wealth Clock", "Wealth Clock")
    toySwitch(misc, "Auto Sprout Summoner", "Sprout Summoner")
    toySwitch(misc, "Auto Meteor Shower", "Mythic Meteor Shower")

    local dapper = tab:AddSection("Dapper Bear Shop", true, true)
    dapper:AddSwitch({ Text = "Auto Dapper Bear Shop", Flag = "toys.dappershop", Tooltip = "Buys the ticked planters you do not have. Honey stays above Progression > Keep Honey. Wear a mask and boots: the door asks for them" })
    dapper:AddModal({ Text = "Planters To Buy", Flag = "toys.dapperitems", Options = DapperShop.Planters })
    local dapperStatus = dapper:AddLabel({ Text = "Status: Off", Sub = true })

    local nectar = tab:AddSection("Nectar Condenser", true, true)
    nectar:AddSwitch({ Text = "Auto Nectar Condenser", Flag = "toys.nectarcondenser", Tooltip = "Turns 12 hours of a ticked nectar into a vial whenever its buff has that much left (35 bees, 10 vials of a kind at most)" })
    nectar:AddModal({ Text = "Nectars", Flag = "toys.nectars", Options = NectarCondenser.Nectars })
    local nectarStatus = nectar:AddLabel({ Text = "Status: Off", Sub = true })

    local moon = tab:AddSection("Auto Moon Amulet", true, true)
    moon:AddSwitch({ Text = "Auto Moon Amulet", Flag = "amulet.moon", Tooltip = "Rolls (100 Moon Charms each) until an amulet has enough of the ticked stats, then leaves it on screen for you to answer. Others are turned down" })
    moon:AddModal({ Text = "Moon Amulet Stats", Flag = "amulet.moonstats", Options = Amulets.MoonStats })
    moon:AddSlider({ Text = "Stats Needed", Flag = "amulet.moonneed", Min = 1, Max = 4, Tooltip = "How many of the ticked stats the amulet must have" })
    moon:AddSlider({ Text = "Max Rolls", Flag = "amulet.maxrolls", Min = 1, Max = 50, Tooltip = "Most rolls each time a switch is turned on (moon and star alike)" })

    local star = tab:AddSection("Auto Star Amulet", true, true)
    star:AddSwitch({ Text = "Auto Star Amulet", Flag = "amulet.star", Tooltip = "Rolls until an amulet has enough of the ticked stats, then leaves it on screen for you to answer. Per roll: Bronze 25M honey, Silver 50M, Gold 250M, Diamond 1B, Supreme 10B" })
    star:AddDropdown({ Text = "Amulet", Flag = "amulet.startier", Options = Amulets.Tiers })
    star:AddModal({ Text = "Star Amulet Stats", Flag = "amulet.starstats", Options = Amulets.StarStats })
    star:AddSlider({ Text = "Stats Needed", Flag = "amulet.starneed", Min = 1, Max = 8, Tooltip = "How many of the ticked stats the amulet must have" })
    star:AddSlider({ Text = "Max Rolls", Flag = "amulet.maxrolls", Min = 1, Max = 50, Tooltip = "Most rolls each time a switch is turned on (moon and star alike)" })
    star:AddSwitch({ Text = "Roll Double", Flag = "amulet.rolldouble", Tooltip = "Supreme with over 500 billion honey: answer the generator's question with Yes. Off: No" })
    local amuletStatus = star:AddLabel({ Text = "Status: Off", Sub = true })

    -- Atlas hive.* / "Auto Royal Jelly" / "Auto Gifted Basic Bee" / "Auto Mutations"
    local hive = tab:AddSection("Hive", true, true)
    rollerSwitch(hive, "Auto Royal Jelly", "Royal Jelly")
    rollerSwitch(hive, "Auto Gifted Basic Bee", "Gifted Basic")
    hive:AddSwitch({ Text = "Auto Mutations", Flag = "hive.mutate", Tooltip = "Feeds the bee in the cell below until it has a ticked mutation or Max Uses is reached. The bee itself does not change" })
    -- Atlas X
    hive:AddSlider({ Text = "Cell X (column)", Flag = "hive.cellx", Min = 1, Max = 5 })
    hive:AddSlider({ Text = "Cell Y (row)", Flag = "hive.celly", Min = 1, Max = 10 })
    hive:AddModal({ Text = "Targets", Flag = "hive.targets", Options = Data.beeTargetOptions })
    hive:AddSwitch({ Text = "Require Gifted", Flag = "hive.requiregifted" })
    hive:AddSlider({ Text = "Max Uses", Flag = "hive.maxuses", Min = 1, Max = 500 })
    hive:AddModal({ Text = "Mutations", Flag = "hive.mutations", Options = Mutations.Names })
    hive:AddDropdown({ Text = "Mutation Food", Flag = "hive.mutatefood", Options = Mutations.Foods, Tooltip = "Bitterberry: small chance. Atomic Treat: always a random mutation. Neonberry: makes the bee radioactive for a while" })
    hive:AddHeading("Slots and eggs")
    hive:AddSwitch({ Text = "Auto Claim Hive", Flag = "hive.autoclaim" })
    hive:AddSwitch({ Text = "Buy Hive Slots", Flag = "hive.buyslots", Tooltip = "Buys slots until 50 or out of honey" })
    hive:AddSwitch({ Text = "Hatch Into Empty Cells", Flag = "hive.hatch" })
    hive:AddDropdown({ Text = "Egg", Flag = "hive.hatchegg", Options = Data.Eggs })
    local cellsLabel = hive:AddLabel({ Text = "Cells: -", Sub = true })

    hive:AddHeading("Beequips")
    hive:AddSwitch({ Text = "Auto BQ Buy", Flag = "hive.bqbuy", Tooltip = "Buys the ticked beequips when Dapper Bear offers them with enough potential (honey and tickets)" })
    hive:AddModal({ Text = "Beequips To Buy", Flag = "hive.bqbuytypes", Options = Beequips.Names })
    hive:AddSlider({ Text = "Buy From Potential", Flag = "hive.bqbuyquality", Min = 0, Max = 100, Step = 5, Suffix = "%" })
    hive:AddSwitch({ Text = "Auto BQ Delete", Flag = "hive.bqdelete", Tooltip = "Deletes ticked beequips below that potential from storage and inbox, for good. Worn, cased, waxed and permanent ones are kept" })
    hive:AddModal({ Text = "Beequips To Delete", Flag = "hive.bqdeletetypes", Options = Beequips.Names })
    hive:AddSlider({ Text = "Delete Below Potential", Flag = "hive.bqdeletebelow", Min = 5, Max = 100, Step = 5, Suffix = "%" })

    tab:Loop("ui.toys", 2, function()
        dapperStatus:Set("Status: " .. DapperShop.status())
        nectarStatus:Set("Status: " .. NectarCondenser.status())
        amuletStatus:Set("Status: " .. Amulets.status())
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
