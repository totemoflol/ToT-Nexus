--[[
    Tabs/Toys.lua (Extras)
    left   Machines: dispensers, boosters, Memory Match, the Wind Shrine, the Nectar Condenser
    right  Items: what is used up by itself; Amulets
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Config = require("Configuration/ConfigManager")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local GameModules = require("Game/GameModules")
local StickerNames = require("Game/StickerNames")
local MemoryMatch = require("Features/Toys/MemoryMatch")
local Dispensers = require("Features/Toys/Dispensers")
local StickerStacker = require("Features/Toys/StickerStacker")
local WindShrine = require("Features/Toys/WindShrine")
local NectarCondenser = require("Features/Toys/NectarCondenser")
local Amulets = require("Features/Toys/Amulets")
local DapperShop = require("Features/Toys/DapperShop")
local Notes = require("Tabs/Notes")

-- { shown, toys.list }: each toy is one member of ToT Hub's list
local DISPENSERS = {
    { "Honey", "Honey Dispenser" },
    { "Treat", "Treat Dispenser" },
    { "Royal Jelly", "Free Royal Jelly Dispenser" },
    { "Blueberry", "Blueberry Dispenser" },
    { "Strawberry", "Strawberry Dispenser" },
    { "Coconut", "Coconut Dispenser" },
    { "Glue", "Glue Dispenser" },
    { "Ant Pass", "Free Ant Pass Dispenser" },
    { "Robo Pass", "Free Robo Pass Dispenser" },
}
local MACHINES = {
    { "Wealth Clock", "Wealth Clock" },
    { "Honeystorm", "Honeystorm" },
    { "Sprout Summoner", "Sprout Summoner" },
    { "Meteor Shower", "Mythic Meteor Shower" },
}
local GAMES = {
    { "Normal", "memorymatch.basic" },
    { "Mega", "memorymatch.mega" },
    { "Extreme", "memorymatch.extreme" },
    { "Winter", "memorymatch.winter" },
    { "Night", "memorymatch.night" },
}

-- chips for a list above; ticking one also switches `master` on
local function chips(list, master, flag)
    local items = {}
    for _, entry in ipairs(list) do
        table.insert(items, {
            Text = entry[1],
            Flag = flag or entry[2],
            Member = flag and entry[2] or nil,
            Callback = function(on)
                if on and not Config.get(master) then
                    Config.set(master, true)
                end
            end,
        })
    end
    return items
end
local DISPENSER_CHIPS = chips(DISPENSERS, "toys.enabled", "toys.list")
local MACHINE_CHIPS = chips(MACHINES, "toys.enabled", "toys.list")
local GAME_CHIPS = chips(GAMES, "memorymatch.enabled")
local ALL_TOYS = table.clone(DISPENSER_CHIPS)
for _, item in ipairs(MACHINE_CHIPS) do
    table.insert(ALL_TOYS, item)
end

-- a line with what a feature is doing
local function statusLine(page, name, status)
    local label = page:AddLabel({ Text = "Status: -", Sub = true })
    page:Loop("ui.toys." .. name, 2, function()
        label:Set("Status: " .. status())
    end)
end

return function(window)
    local tab = window:AddTab({ Name = "Toys", Split = true })

    -- Left column ------------------------------------------------------------
    local machines = tab:AddCard("Machines")
    machines:AddFeature({
        Text = "Dispensers",
        Flag = "toys.enabled",
        Tooltip = "Goes to the ticked machines whenever they are ready",
        Detail = Notes.on(ALL_TOYS),
        Settings = function(page)
            page:AddSwitch({
                Text = "Only What Progression Needs",
                Flag = "toys.onlyneeded",
                Tooltip = "With Auto Progression on, skip dispensers the route has no use for. Ones you cannot use or reach are always skipped",
            })
            page:AddChips({ Text = "Dispensers", Items = DISPENSER_CHIPS })
            page:AddChips({ Text = "Map Machines", Columns = 2, Items = MACHINE_CHIPS })
            page:AddHeading("Timers")
            local timers = page:AddLabel({ Text = Dispensers.describe(), Sub = true })
            page:Loop("ui.toys.timers", 2, function()
                timers:Set(Dispensers.describe())
            end)
            page:AddButton({ Text = "Reset Timers", Callback = Dispensers.resetTimers })
        end,
    })
    machines:AddFeature({
        Text = "Field Boosters",
        Flag = "toys.usebooster",
        Tooltip = "Uses the field boosters on the map whenever they are ready (needs Dispensers to be on)",
        Settings = function(page)
            page:AddModal({ Text = "Boosters", Flag = "toys.boosters", Options = Data.toyNames(Data.Boosters) })
            page:AddSwitch({ Text = "Farm Boosted Field", Flag = "toys.farmboosted", Tooltip = "While a field has a boost of yours (boosters, dice), Autofarm works there. It goes before quests and badges, they can wait 15 minutes" })
            page:AddModal({ Text = "Ignore Boosts In", Flag = "toys.boosterblacklist", Options = Fields.names, Tooltip = "Boosts of these fields are ignored" })
        end,
    })
    machines:AddFeature({
        Text = "Memory Match",
        Flag = "memorymatch.enabled",
        Tooltip = "Plays the ticked games when they are ready",
        Detail = Notes.on(GAME_CHIPS),
        Settings = function(page)
            page:AddChips({ Text = "Games", Items = GAME_CHIPS })
            local status = page:AddLabel({ Text = MemoryMatch.status(), Sub = true })
            page:Loop("ui.toys.memory", 2, function()
                status:Set(MemoryMatch.status())
            end)
            page:AddButton({ Text = "Reset Timers", Callback = MemoryMatch.resetTimers })
        end,
    })
    machines:AddFeature({
        Text = "Wind Shrine",
        Flag = "toys.windshrine",
        Tooltip = "Donates the chosen item again and again. The shrine takes one donation an hour",
        Detail = Notes.value("toys.windshrineitem"),
        Settings = function(page)
            page:AddDropdown({ Text = "Item", Flag = "toys.windshrineitem", Options = Data.WindShrineItems })
            page:AddSlider({ Text = "Amount", Flag = "toys.windshrineamount", Min = 1, Max = 100 })
            page:AddSlider({ Text = "Every", Flag = "toys.windshrineinterval", Min = 5, Max = 240, Step = 5, Suffix = "m" })
            page:AddSwitch({ Text = "Give Cloud Vials", Flag = "combat.donatevials", Tooltip = "With 3 or more Cloud Vials, give them all to the Wind Shrine. Works with the switch above off too" })
            -- the player's favour, as the game keeps it
            local favour = page:AddLabel({ Text = "Favour: -", Sub = true })
            local warned = false
            page:Loop("ui.toys.favour", 5, function()
                local stats = GameModules.stats()
                local wind = stats and stats.WindShrine
                local value = type(wind) == "table" and tonumber(wind.WindyFavor)
                favour:Set("Favour: " .. (value and Util.formatNumber(value) or "Unavailable"))
                if not value and not warned then
                    warned = true
                    Logger.warn("[Wind Shrine Favour FAIL] Favour is unavailable in player stats")
                end
            end)
            page:AddButton({
                Text = "Donate Now",
                Kind = "primary",
                Callback = function()
                    WindShrine.donate(nil)
                end,
            })
        end,
    })
    machines:AddFeature({
        Text = "Nectar Condenser",
        Flag = "toys.nectarcondenser",
        Tooltip = "Turns 12 hours of a ticked nectar into a vial whenever its buff has that much left (35 bees, 10 vials of a kind at most)",
        Detail = Notes.names("toys.nectars", "no nectar ticked"),
        Settings = function(page)
            page:AddModal({ Text = "Nectars", Flag = "toys.nectars", Options = NectarCondenser.Nectars })
            statusLine(page, "nectar", NectarCondenser.status)
        end,
    })

    -- Right column -----------------------------------------------------------
    local items = tab:AddCard("Items", true)
    items:AddFeature({
        Text = "Use Materials",
        Flag = "items.autouse",
        Tooltip = "Uses the ticked items by itself. One that gives a buff for a time is used again when the buff has run out, and not while a stronger drink covers it",
        Detail = Notes.names("items.list", "nothing ticked"),
        Settings = function(page)
            page:AddModal({ Text = "Materials", Flag = "items.list", Options = Data.UsableItems })
            page:AddSlider({ Text = "Use Every", Flag = "items.interval", Min = 5, Max = 600, Step = 5, Suffix = "s", Tooltip = "The shortest time between two uses of the same item" })
        end,
    })
    items:AddFeature({
        Text = "Sticker Stack",
        Flag = "toys.stickerstacker",
        Tooltip = "Boosts at the Sticker Stack",
        Detail = Notes.value("toys.stackselect", function(value)
            return "with " .. string.lower(tostring(value))
        end),
        Settings = function(page)
            page:AddDropdown({ Text = "Pay With", Flag = "toys.stackselect", Options = Data.StickerStackItems })
            page:AddModal({ Text = "Stickers To Stack", Flag = "toys.stackstickers", Options = StickerNames, Tooltip = "For Pay With Stickers: the stickers that may be used up. Vouchers, skins and star signs never are" })
            page:AddSlider({ Text = "Every", Flag = "toys.stackinterval", Min = 1, Max = 120, Suffix = "m" })
            page:AddButton({
                Text = "Activate Now",
                Callback = function()
                    local _, message = StickerStacker.activate()
                    window:Notify("Sticker Stack", message)
                end,
            })
        end,
    })
    items:AddFeature({
        Text = "Delete Stickers",
        Flag = "toys.autodelete",
        Tooltip = "Deletes the ticked stickers from your book and keeps Keep Of Each. They cannot be brought back",
        Settings = function(page)
            page:AddModal({ Text = "Stickers To Delete", Flag = "toys.deletestickers", Options = StickerNames })
            page:AddSlider({ Text = "Keep Of Each", Flag = "toys.deletekeep", Min = 0, Max = 10 })
        end,
    })
    items:AddFeature({
        Text = "Dapper Bear Shop",
        Flag = "toys.dappershop",
        Tooltip = "Buys the ticked planters you do not have. Honey stays above Progression > Keep Honey. Wear a mask and boots: the door asks for them",
        Settings = function(page)
            page:AddModal({ Text = "Planters To Buy", Flag = "toys.dapperitems", Options = DapperShop.Planters })
            statusLine(page, "dapper", DapperShop.status)
        end,
    })

    local amulets = tab:AddCard("Amulets", true)
    amulets:AddFeature({
        Text = "Roll Moon Amulets",
        Flag = "amulet.moon",
        Tooltip = "Rolls (100 Moon Charms each) until an amulet has enough of the ticked stats, then leaves it on screen for you to answer. Others are turned down",
        Settings = function(page)
            page:AddModal({ Text = "Moon Amulet Stats", Flag = "amulet.moonstats", Options = Amulets.MoonStats })
            page:AddSlider({ Text = "Stats Needed", Flag = "amulet.moonneed", Min = 1, Max = 4, Tooltip = "How many of the ticked stats the amulet must have" })
            page:AddSlider({ Text = "Max Rolls", Flag = "amulet.maxrolls", Min = 1, Max = 50, Tooltip = "Most rolls each time a switch is turned on (moon and star alike)" })
            statusLine(page, "moon", Amulets.status)
        end,
    })
    amulets:AddFeature({
        Text = "Roll Star Amulets",
        Flag = "amulet.star",
        Tooltip = "Rolls until an amulet has enough of the ticked stats, then leaves it on screen for you to answer. Per roll: Bronze 25M honey, Silver 50M, Gold 250M, Diamond 1B, Supreme 10B",
        Detail = Notes.value("amulet.startier"),
        Settings = function(page)
            page:AddDropdown({ Text = "Amulet", Flag = "amulet.startier", Options = Amulets.Tiers })
            page:AddModal({ Text = "Star Amulet Stats", Flag = "amulet.starstats", Options = Amulets.StarStats })
            page:AddSlider({ Text = "Stats Needed", Flag = "amulet.starneed", Min = 1, Max = 8, Tooltip = "How many of the ticked stats the amulet must have" })
            page:AddSlider({ Text = "Max Rolls", Flag = "amulet.maxrolls", Min = 1, Max = 50, Tooltip = "Most rolls each time a switch is turned on (moon and star alike)" })
            page:AddSwitch({ Text = "Roll Double", Flag = "amulet.rolldouble", Tooltip = "Supreme with over 500 billion honey: answer the generator's question with Yes. Off: No" })
            statusLine(page, "star", Amulets.status)
        end,
    })

    return tab
end
