--[[
    Game/Data.lua
    Static Bee Swarm Simulator data used by the dropdowns and features.

    Names come from the strings in the recovered Atlas source (field, toy,
    planter, item and bee names). Edit these lists to add or remove options;
    every dropdown reads them from here.

    Cooldowns are ToT Hub defaults, not values recovered from Atlas. A toy
    that is still on cooldown simply fails to activate and is retried later,
    so a wrong cooldown only costs a wasted trip.
]]

local Data = {}

Data.Fields = {
    "Sunflower Field",
    "Dandelion Field",
    "Mushroom Field",
    "Blue Flower Field",
    "Clover Field",
    "Strawberry Field",
    "Spider Field",
    "Bamboo Field",
    "Pineapple Patch",
    "Stump Field",
    "Cactus Field",
    "Pumpkin Patch",
    "Pine Tree Forest",
    "Rose Field",
    "Mountain Top Field",
    "Coconut Field",
    "Pepper Patch",
}

-- Fields where bugs spawn (Bug Run).
Data.BugFields = {
    "Sunflower Field",
    "Dandelion Field",
    "Mushroom Field",
    "Blue Flower Field",
    "Clover Field",
    "Strawberry Field",
    "Spider Field",
    "Bamboo Field",
    "Pineapple Patch",
    "Cactus Field",
    "Pumpkin Patch",
    "Pine Tree Forest",
    "Rose Field",
}

-- Farming patterns (see Features/Farming/Patterns.lua).
Data.Patterns = { "Snake", "Circle", "Square", "Diamond", "CornerXSnake", "Spiral", "Random", "Stationary" }

Data.Sprinklers = {
    ["Basic Sprinkler"] = 1,
    ["Silver Soakers"] = 2,
    ["Golden Gushers"] = 3,
    ["Diamond Drenchers"] = 4,
    ["The Supreme Saturator"] = 1,
}
Data.SprinklerNames = {
    "Basic Sprinkler",
    "Silver Soakers",
    "Golden Gushers",
    "Diamond Drenchers",
    "The Supreme Saturator",
}

-- Toys activated by walking to their platform and pressing E.
-- cooldown = seconds before ToT Hub tries again after a successful use.
Data.Toys = {
    { name = "Wealth Clock", cooldown = 3600 },
    { name = "Honey Dispenser", cooldown = 3600 },
    { name = "Treat Dispenser", cooldown = 3600 },
    { name = "Blueberry Dispenser", cooldown = 14400 },
    { name = "Strawberry Dispenser", cooldown = 14400 },
    { name = "Coconut Dispenser", cooldown = 14400 },
    { name = "Glue Dispenser", cooldown = 79200 },
    { name = "Free Royal Jelly Dispenser", cooldown = 79200 },
    { name = "Free Ant Pass Dispenser", cooldown = 7200 },
    { name = "Free Robo Pass Dispenser", cooldown = 79200 },
    { name = "Sprout Summoner", cooldown = 79200 },
    { name = "Honeystorm", cooldown = 14400 },
    { name = "Mythic Meteor Shower", cooldown = 79200 },
    -- Beesmas toys (only present during the event; skipped when missing).
    { name = "Stockings", cooldown = 3600 },
    { name = "Samovar", cooldown = 21600 },
    { name = "Snow Machine", cooldown = 7200 },
    { name = "Honeyday Candles", cooldown = 14400 },
    { name = "Beesmas Feast", cooldown = 5400 },
    { name = "Gingerbread House", cooldown = 7200 },
}

Data.Boosters = {
    { name = "Blue Field Booster", cooldown = 2700 },
    { name = "Red Field Booster", cooldown = 2700 },
    { name = "Field Booster", cooldown = 2700 },
}

function Data.toyNames(list)
    local names = {}
    for _, toy in ipairs(list or Data.Toys) do
        table.insert(names, toy.name)
    end
    return names
end

function Data.toyCooldown(name)
    for _, list in ipairs({ Data.Toys, Data.Boosters }) do
        for _, toy in ipairs(list) do
            if toy.name == name then
                return toy.cooldown
            end
        end
    end
    return 3600
end

-- Items that can be used from the inventory (PlayerActivesCommand).
Data.UsableItems = {
    "Gumdrops",
    "Glitter",
    "Stinger",
    "Snowflake",
    "Enzymes",
    "Oil",
    "Jelly Beans",
    "Red Extract",
    "Blue Extract",
    "Tropical Drink",
    "Purple Potion",
    "Super Smoothie",
    "Field Dice",
    "Loaded Dice",
    "Glue",
    "Coconut",
    "Cloud Vial",
    "Magic Bean",
    "Moon Charm",
}

Data.ConverterMachines = { "Instant Converter", "Instant Converter B", "Instant Converter C" } -- workspace.Toys
Data.NEAREST_CONVERTER = "Nearest On The Map"
Data.InstantConverters = { "Micro-Converter", Data.NEAREST_CONVERTER, table.unpack(Data.ConverterMachines) }

Data.Masks = { "None", "Honey Mask", "Demon Mask", "Diamond Mask", "Gummy Mask", "Fire Mask", "Bubble Mask" }

Data.Planters = {
    "Paper Planter",
    "Ticket Planter",
    "Festive Planter",
    "Plastic Planter",
    "Candy Planter",
    "Red Clay Planter",
    "Blue Clay Planter",
    "Tacky Planter",
    "Pesticide Planter",
    "Heat-Treated Planter",
    "Hydroponic Planter",
    "Petal Planter",
    "The Planter Of Plenty",
}

Data.QuestGivers = {
    "Black Bear",
    "Brown Bear",
    "Mother Bear",
    "Panda Bear",
    "Science Bear",
    "Polar Bear",
    "Spirit Bear",
    "Bucko Bee",
    "Riley Bee",
    "Honey Bee",
    "Onett",
    "Dapper Bear",
}

Data.StickerStackItems = { "Tickets", "Stickers" }

Data.WindShrineItems = { "Cloud Vial", "Snowflake", "Gumdrops", "Blueberry", "Strawberry", "Pineapple", "Sunflower Seed", "Treat" }

Data.Eggs = { "Basic", "Silver", "Gold", "Diamond", "Mythic" }

Data.RollerModes = { "Royal Jelly", "Gifted Basic" }

-- Bee types by rarity (CellType values seen in the recovered source).
Data.BeesByRarity = {
    Common = { "BasicBee" },
    Rare = { "BomberBee", "BraveBee", "BumbleBee", "CoolBee", "HastyBee", "LookerBee", "RadBee", "RascalBee", "StubbornBee" },
    Epic = {
        "BubbleBee", "BuckoBee", "CommanderBee", "DemoBee", "ExhaustedBee",
        "FireBee", "FrostyBee", "HoneyBee", "RageBee", "RileyBee", "ShockedBee",
    },
    Legendary = { "BabyBee", "CarpenterBee", "DemonBee", "DiamondBee", "LionBee", "MusicBee", "NinjaBee", "ShyBee" },
    Mythic = { "BuoyantBee", "FuzzyBee", "PreciseBee", "SpicyBee", "TadpoleBee", "VectorBee" },
}
Data.RarityOrder = { "Common", "Rare", "Epic", "Legendary", "Mythic" }

-- Options for the bee roller target picker: "Any <rarity>" plus each bee.
function Data.beeTargetOptions()
    local options = {}
    for _, rarity in ipairs(Data.RarityOrder) do
        table.insert(options, "Any " .. rarity)
    end
    for _, rarity in ipairs(Data.RarityOrder) do
        for _, bee in ipairs(Data.BeesByRarity[rarity]) do
            table.insert(options, bee)
        end
    end
    return options
end

-- Every bee type in the lists above, rarest last (for the Hive tab's pickers).
function Data.allBeeTypes()
    local list = {}
    for _, rarity in ipairs(Data.RarityOrder) do
        for _, bee in ipairs(Data.BeesByRarity[rarity]) do
            table.insert(list, bee)
        end
    end
    return list
end

function Data.rarityOf(beeType)
    for rarity, bees in pairs(Data.BeesByRarity) do
        if table.find(bees, beeType) then
            return rarity
        end
    end
    return nil
end

-- Monster name prefixes used by the combat features.
Data.Monsters = {
    Vicious = "Vicious Bee",
    GiftedVicious = "Gifted Vicious Bee",
    Windy = "Windy Bee",
    Mondo = "Mondo Chick",
}

-- Main flower colour of each field and the bees needed to enter it
-- (Bee Swarm's 5/10/15/25/35 bee gates). Used by quest farming and Auto
-- Progression to pick a field. Edit freely.
Data.FieldInfo = {
    ["Sunflower Field"] = { color = "White", bees = 0 },
    ["Dandelion Field"] = { color = "White", bees = 0 },
    ["Mushroom Field"] = { color = "Red", bees = 0 },
    ["Blue Flower Field"] = { color = "Blue", bees = 0 },
    ["Clover Field"] = { color = "Mixed", bees = 0 },
    ["Strawberry Field"] = { color = "Red", bees = 5 },
    ["Spider Field"] = { color = "White", bees = 5 },
    ["Bamboo Field"] = { color = "Blue", bees = 5 },
    ["Pineapple Patch"] = { color = "White", bees = 10 },
    ["Stump Field"] = { color = "Mixed", bees = 10 },
    ["Cactus Field"] = { color = "Mixed", bees = 15 },
    ["Pumpkin Patch"] = { color = "White", bees = 15 },
    ["Pine Tree Forest"] = { color = "Blue", bees = 15 },
    ["Rose Field"] = { color = "Red", bees = 15 },
    ["Mountain Top Field"] = { color = "Mixed", bees = 25 },
    ["Coconut Field"] = { color = "White", bees = 35 },
    ["Pepper Patch"] = { color = "Red", bees = 35 },
}

-- The nectar each field gives (NectarTypes.TypesForField) and each nectar's buff picture.
Data.FieldNectar = {
    ["Sunflower Field"] = "Satisfying",
    ["Dandelion Field"] = "Comforting",
    ["Mushroom Field"] = "Motivating",
    ["Blue Flower Field"] = "Refreshing",
    ["Clover Field"] = "Invigorating",
    ["Strawberry Field"] = "Refreshing",
    ["Spider Field"] = "Motivating",
    ["Bamboo Field"] = "Comforting",
    ["Pineapple Patch"] = "Satisfying",
    ["Stump Field"] = "Motivating",
    ["Cactus Field"] = "Invigorating",
    ["Pumpkin Patch"] = "Satisfying",
    ["Pine Tree Forest"] = "Comforting",
    ["Rose Field"] = "Motivating",
    ["Mountain Top Field"] = "Invigorating",
    ["Coconut Field"] = "Refreshing",
    ["Pepper Patch"] = "Invigorating",
}
Data.Nectars = {
    { "Comforting", "8137322789" },
    { "Invigorating", "8137321630" },
    { "Motivating", "8137317537" },
    { "Refreshing", "8137318809" },
    { "Satisfying", "8137320184" },
}
Data.NectarSeconds = 86400 -- a full nectar buff bar

-- Best field of a colour ("White", "Red", "Blue", or nil for any) that the
-- player can enter with `bees` bees; `skip(field)` leaves fields out.
function Data.bestField(color, bees, skip)
    local best, bestBees = nil, -1
    for _, field in ipairs(Data.Fields) do
        local info = Data.FieldInfo[field]
        if info and info.bees <= (bees or 0) and (color == nil or info.color == color) and not (skip and skip(field)) then
            if info.bees > bestBees then
                best, bestBees = field, info.bees
            end
        end
    end
    return best
end

-- Where each quest monster spawns (first field is used).
Data.MonsterFields = {
    ["Ladybug"] = { "Mushroom Field", "Strawberry Field", "Clover Field" },
    ["Rhino Beetle"] = { "Blue Flower Field", "Bamboo Field", "Clover Field" },
    ["Spider"] = { "Spider Field" },
    ["Mantis"] = { "Pineapple Patch", "Pine Tree Forest" },
    ["Scorpion"] = { "Rose Field" },
    ["Werewolf"] = { "Pumpkin Patch", "Cactus Field" },
}

-- Memory Match toys (workspace.Toys) and how long to wait after playing.
Data.MemoryMatchGames = {
    { name = "Memory Match", flag = "basic", cooldown = 7200 },
    { name = "Mega Memory Match", flag = "mega", cooldown = 14400 },
    { name = "Night Memory Match", flag = "night", cooldown = 28800 },
    { name = "Extreme Memory Match", flag = "extreme", cooldown = 28800 },
    { name = "Winter Memory Match", flag = "winter", cooldown = 14400 },
}

-- Robo Bear Challenge mobs (recovered Atlas mob lists "rbcmobs").
-- key = config flag, value = monster name prefix in workspace.Monsters.
Data.RoboMobs = {
    { flag = "goldcogs", name = "Gold Cogmower" },
    { flag = "cogs", name = "Cogmower" },
    { flag = "cogturrets", name = "Cogturret" },
    { flag = "megamech", name = "Mega Mechsquito" },
    { flag = "mech", name = "Mechsquito" },
}

-- Auto Progression route in Atlas's format (config.toys.route; see
-- Features/Progression/Route.lua). Used when the config has no route.
-- This is Atlas's default route, as the owner gave it (2026-12-22), without its
-- codes that need the game's group (the owner's choice). Item names are Bee
-- Swarm shop names; prices come from the game (ItemPackages).
Data.DefaultRoute = {
    {
        Type = "Codes",
        Data = {
            "38217", "BeesBuzz123", "BopMaster", "Connoisseur", "Crawlers", "Nectar", "Roof", "Wax",
            -- added 2026-12-22 from code lists (they disagree on which still work; a dead code does nothing)
            "Summer", "Cubly", "Buzz", "Wink", "ThreeBeeVee", "DiscordMillion", "LatePresents", "Marshmallow",
            "WalmartToys", "Luther", "Dysentery", "Jumpstart",
        },
    },
    { Type = "Present", Data = { "Black Bear", "Robo Bear", "Bucko Bee", "Science Bear", "Spirit Bear" } },
    { Type = "Field", Data = { "Dandelion Field", "Bamboo Field", "Pineapple Patch", "Pine Tree Forest" } },
    { Type = "Bees", Data = 50 },
    {
        Type = "Purchase",
        Bees = 0,
        BlenderTickets = false,
        Craft = true,
        Data = {
            "Backpack", "Magnet", "Canister", "Vacuum", "Belt Pocket", "Basic Boots", "Compressor", "Super-Scooper",
            "Helmet", "Port-O-Hive", "Electro-Magnet", "Honey Dipper", "Propeller Hat", "Looker Guard", "Brave Guard",
            "Hiking Boots", "Belt Bag", "Bubble Wand", "Basic Sprinkler", "PlasticPlanter", "Beekeeper's Mask",
            "Beekeeper's Boots", "Mondo Belt Bag", "Blue Port-O-Hive", "Silver Soakers", "Elite Blue Guard",
            "Elite Red Guard", "CandyPlanter", "Glider", "Porcelain Dipper", "Porcelain Port-O-Hive",
            "Blue ClayPlanter", "Red ClayPlanter", "Bubble Mask", "Cobalt Guard", "Golden Gushers", "TackyPlanter",
            "Diamond Mask", "Petal Belt", "Crimson Guard", "Diamond Drenchers", "Coconut Canister",
            "PesticidePlanter", "Coconut Clogs", "Petal Wand", "The Supreme Saturator", "Tide Popper",
            "HydroponicPlanter", "PetalPlanter", "Heat-TreatedPlanter", "Gummy Boots", "Coconut Belt",
            "PlentyPlanter",
        },
    },
}

-- Shop category of route items, grouped like Atlas's progression item table
-- (tools -> Collector, sprinklers -> Sprinkler, gliders -> Parachute,
-- planters -> Eggs, anything else -> Accessory). A name not listed here is
-- looked up with ItemPackages.GetCost before ToT Hub gives up on it.
Data.ProgressionItems = {
    tools = {
        "Scooper", "Rake", "Clippers", "Magnet", "Vacuum", "Super-Scooper", "Pulsar", "Electro-Magnet",
        "Scissors", "Honey Dipper", "Bubble Wand", "Scythe", "Golden Rake", "Spark Staff",
        "Porcelain Dipper", "Petal Wand", "Tide Popper", "Dark Scythe", "Gummyballer",
    },
    sprinklers = { "Basic Sprinkler", "Silver Soakers", "Golden Gushers", "Diamond Drenchers", "The Supreme Saturator" },
    gliders = { "Glider", "Parachute" },
    planters = {
        "Paper Planter", "Ticket Planter", "Plastic Planter", "Candy Planter", "Red Clay Planter",
        "Blue Clay Planter", "Tacky Planter", "Pesticide Planter", "Heat-Treated Planter",
        "Hydroponic Planter", "Petal Planter", "The Planter Of Plenty",
    },
    accessories = {
        "Pouch", "Jar", "Backpack", "Canister", "Mega-Jug", "Compressor", "Elite Barrel", "Port-O-Hive",
        "Porcelain Port-O-Hive", "Coconut Canister", "Basic Boots", "Hiking Boots", "Beekeeper's Boots",
        "Coconut Clogs", "Gummy Boots", "Belt Pocket", "Belt Bag", "Mondo Belt Bag", "Honeycomb Belt",
        "Petal Belt", "Coconut Belt", "Helmet", "Propeller Hat", "Beekeeper's Mask", "Strange Goggles",
        "Fire Mask", "Bubble Mask", "Honey Mask", "Gummy Mask", "Demon Mask", "Diamond Mask",
        "Brave Guard", "Hasty Guard", "Bomber Guard", "Looker Guard", "Rage Guard", "Bubble Guard",
        "Fire Guard", "Cobalt Guard", "Crimson Guard", "Red Guard", "Blue Guard", "Elite Red Guard",
        "Elite Blue Guard", "Red Port-O-Hive", "Blue Port-O-Hive",
    },
}

Data.ProgressionCategories = {
    tools = "Collector",
    sprinklers = "Sprinkler",
    gliders = "Parachute",
    planters = "Eggs",
    accessories = "Accessory",
}

-- Planters: shop and inventory name (stats.Eggs key, the name routes use)
-- by display name. The game's name is the planter's Type + "Planter"
-- ("Red Clay" -> "Red ClayPlanter"); checked live against ItemPackages and
-- the player's Eggs.
Data.PlanterIds = {
    ["Paper Planter"] = "PaperPlanter",
    ["Ticket Planter"] = "TicketPlanter",
    ["Festive Planter"] = "FestivePlanter",
    ["Sticker Planter"] = "StickerPlanter",
    ["Plastic Planter"] = "PlasticPlanter",
    ["Candy Planter"] = "CandyPlanter",
    ["Red Clay Planter"] = "Red ClayPlanter",
    ["Blue Clay Planter"] = "Blue ClayPlanter",
    ["Tacky Planter"] = "TackyPlanter",
    ["Pesticide Planter"] = "PesticidePlanter",
    ["Heat-Treated Planter"] = "Heat-TreatedPlanter",
    ["Hydroponic Planter"] = "HydroponicPlanter",
    ["Petal Planter"] = "PetalPlanter",
    ["The Planter Of Plenty"] = "PlentyPlanter",
}

-- The game's planter name for a display name or game name, or nil.
function Data.planterId(item)
    if Data.PlanterIds[item] then
        return Data.PlanterIds[item]
    end
    for _, id in pairs(Data.PlanterIds) do
        if id == item then
            return id
        end
    end
    return nil
end

-- The name to show for a route item ("Blue ClayPlanter" -> "Blue Clay Planter").
function Data.itemLabel(item)
    for name, id in pairs(Data.PlanterIds) do
        if id == item then
            return name
        end
    end
    return item
end

-- Category of a route item from the table above, or nil.
function Data.progressionCategory(item)
    if Data.planterId(item) then
        return "Eggs"
    end
    for group, names in pairs(Data.ProgressionItems) do
        if table.find(names, item) then
            return Data.ProgressionCategories[group]
        end
    end
    return nil
end

Data.PuffshroomRarities = { "Common", "Rare", "Epic", "Legendary", "Mythic" }

-- Promo codes are entered by the user (Misc tab); none are bundled.

return Data
