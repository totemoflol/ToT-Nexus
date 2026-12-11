--[[
    Game/Data.lua
    Static Bee Swarm Simulator data used by the dropdowns and features.

    Names come from the strings in the recovered Atlas source (field, toy,
    planter, item and bee names). Edit these lists to add or remove options;
    every dropdown reads them from here.

    Cooldowns are Atlas X defaults, not values recovered from Atlas. A toy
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
-- cooldown = seconds before Atlas X tries again after a successful use.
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

Data.InstantConverters = { "Micro-Converter", "Instant Converter", "Instant Converter B", "Instant Converter C" }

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
}

Data.StickerStackItems = { "Tickets" }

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
    Windy = "Windy Bee",
}

-- Promo codes are entered by the user (Misc tab); none are bundled.

return Data
