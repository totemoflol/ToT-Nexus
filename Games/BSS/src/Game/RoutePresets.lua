--[[
    Game/RoutePresets.lua
    Ready-made Auto Progression routes (Progression tab > Preset), in the format of
    Features/Progression/Route.lua.

    Blue ends at the Tide Popper, Red at the Dark Scythe. The order follows the shop prices and the
    materials read from the game (ItemPackages.GetCost, 2026-12-23):
        Tide Popper  2.5T honey, 1500 Blue Extract, 150 Stinger, 150 Tropical Drink, 75 Swirled Wax,
                     50 Super Smoothie, 3 Comforting Vial
        Dark Scythe  2.5T honey, 1500 Red Extract, 150 Stinger, 100 Hard Wax, 50 Caustic Wax,
                     50 Super Smoothie, 3 Invigorating Vial
    The hive stages are comps of Game/HiveComps.lua by name.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")

local RoutePresets = {}

RoutePresets.BUILT_IN = "Balanced"

-- cheap gear every hive wants, in price order
local EARLY = {
    "Backpack", "Magnet", "Vacuum", "Belt Pocket", "Canister", "Basic Boots", "Helmet", "Super-Scooper", "Compressor",
    "Brave Guard", "Looker Guard", "Electro-Magnet", "Belt Bag", "PlasticPlanter", "Basic Sprinkler", "Port-O-Hive",
    "Honey Dipper", "Hiking Boots", "Propeller Hat", "Glider",
}

local function codes()
    return { Type = "Codes", Data = table.clone(Data.DefaultRoute[1].Data) }
end

local function buy(items)
    -- Continue: what lacks materials does not hold up the steps after it
    return { Type = "Purchase", Data = items, Craft = true, Continue = true }
end

local function stage(comp, bees)
    return { Type = "Hive", Data = comp, Bees = bees }
end

RoutePresets.list = {
    {
        name = "Blue - Tide Popper",
        note = "Blue hive, blue fields and blue gear up to the Tide Popper",
        build = function()
            return {
                codes(),
                { Type = "Field", Data = { "Blue Flower Field", "Bamboo Field", "Pine Tree Forest" } },
                { Type = "Bees", Data = 50 },
                { Type = "Event Bee", Data = { "Cobalt", "Tabby", "Festive" } },
                stage("Blue - Starter", 15),
                stage("Blue - Mid Game", 30),
                stage("Blue - Endgame, 24 Buoyant", 45),
                buy(table.clone(EARLY)),
                buy({
                    "Bubble Wand", "Elite Blue Guard", "CandyPlanter", "Blue ClayPlanter", "Mondo Belt Bag", "Blue Port-O-Hive",
                    "Beekeeper's Boots", "Beekeeper's Mask", "Silver Soakers", "TackyPlanter", "Honeycomb Belt", "Bubble Mask",
                    "Porcelain Dipper", "Cobalt Guard", "Porcelain Port-O-Hive", "Golden Gushers",
                }),
                buy({
                    "PesticidePlanter", "Diamond Drenchers", "Diamond Mask", "Coconut Clogs", "Petal Belt", "Coconut Canister",
                    "The Supreme Saturator",
                }),
                buy({ "Tide Popper" }),
                buy({ "Gummy Boots", "HydroponicPlanter", "PetalPlanter", "Coconut Belt", "PlentyPlanter" }),
            }
        end,
    },
    {
        name = "Red - Dark Scythe",
        note = "Red hive, red fields and red gear up to the Dark Scythe",
        build = function()
            return {
                codes(),
                { Type = "Field", Data = { "Mushroom Field", "Strawberry Field", "Rose Field", "Pepper Patch" } },
                { Type = "Bees", Data = 50 },
                { Type = "Event Bee", Data = { "Crimson", "Tabby", "Festive" } },
                stage("Red - Starter", 15),
                stage("Red - Mid Game", 30),
                stage("Red - Mythic Starter", 45),
                buy(table.clone(EARLY)),
                buy({
                    "Scythe", "Elite Red Guard", "CandyPlanter", "Red ClayPlanter", "Mondo Belt Bag", "Red Port-O-Hive",
                    "Beekeeper's Boots", "Beekeeper's Mask", "Silver Soakers", "TackyPlanter", "Spark Staff", "Honeycomb Belt",
                    "Fire Mask", "Porcelain Dipper", "Crimson Guard", "Porcelain Port-O-Hive", "Golden Gushers",
                }),
                buy({
                    "PesticidePlanter", "Diamond Drenchers", "Demon Mask", "Coconut Clogs", "Petal Belt", "Coconut Canister",
                    "The Supreme Saturator",
                }),
                buy({ "Dark Scythe" }),
                buy({ "Gummy Boots", "Heat-TreatedPlanter", "PetalPlanter", "Coconut Belt", "PlentyPlanter" }),
            }
        end,
    },
}

function RoutePresets.names()
    local names = { RoutePresets.BUILT_IN }
    for _, preset in ipairs(RoutePresets.list) do
        table.insert(names, preset.name)
    end
    return names
end

-- The route and note of a preset. The built-in one is {} (an empty route means Data.DefaultRoute).
function RoutePresets.get(name)
    if name == RoutePresets.BUILT_IN then
        return {}, "The usual route: gear of every colour, any hive"
    end
    for _, preset in ipairs(RoutePresets.list) do
        if preset.name == name then
            return preset.build(), preset.note
        end
    end
    return nil
end

return RoutePresets
