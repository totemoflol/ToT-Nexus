--[[
    Game/RoutePresets.lua
    Writes an Auto Progression route from a hive colour and a goal (Progression tab), in the format of
    Features/Progression/Route.lua. "Blue - Tide Popper" is the route's name in the settings.

    The order follows the shop prices and the materials read from the game (ItemPackages.GetCost,
    2026-12-23), for example
        Tide Popper  2.5T honey, 1500 Blue Extract, 150 Stinger, 150 Tropical Drink, 75 Swirled Wax,
                     50 Super Smoothie, 3 Comforting Vial
        Dark Scythe  2.5T honey, 1500 Red Extract, 150 Stinger, 100 Hard Wax, 50 Caustic Wax,
                     50 Super Smoothie, 3 Invigorating Vial
        Gummyballer  10T honey, 1500 Glue, 2000 Gumdrops, 50 Caustic Wax, 50 Super Smoothie,
                     5 Turpentine, 3 Satisfying Vial
    The hives are comps of Game/HiveComps.lua by name.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")

local RoutePresets = {}

RoutePresets.BUILT_IN = "Balanced" -- any hive: the route used when nothing was chosen
RoutePresets.ANY = "Any"
RoutePresets.EVERYTHING = "Everything"
RoutePresets.COLORS = { "Blue", "Red", "White", RoutePresets.ANY }

-- cheap gear every hive wants, in price order
local EARLY = {
    "Backpack", "Magnet", "Vacuum", "Belt Pocket", "Canister", "Basic Boots", "Helmet", "Super-Scooper", "Compressor",
    "Brave Guard", "Looker Guard", "Electro-Magnet", "Belt Bag", "PlasticPlanter", "Basic Sprinkler", "Port-O-Hive",
    "Honey Dipper", "Hiking Boots", "Propeller Hat", "Glider",
}

--[[
    fields   from the first bee to the best
    events   event bees of that colour (not steps: RoutePresets.eventBees)
    hives    { bees, comp }
    mid      up to the Golden Gushers, in price order; late: up to the last collector; after: beyond it
    top      the last collector
]]
local PLANS = {
    Blue = {
        fields = { "Blue Flower Field", "Bamboo Field", "Pine Tree Forest" },
        events = { "Cobalt", "Tabby", "Festive" },
        hives = { { 15, "Blue - Starter" }, { 30, "Blue - Mid Game" }, { 45, "Blue - Endgame, 24 Buoyant" } },
        mid = {
            "Bubble Wand", "Elite Blue Guard", "CandyPlanter", "Blue ClayPlanter", "Mondo Belt Bag", "Blue Port-O-Hive",
            "Beekeeper's Boots", "Beekeeper's Mask", "Silver Soakers", "TackyPlanter", "Honeycomb Belt", "Bubble Mask",
            "Porcelain Dipper", "Cobalt Guard", "Porcelain Port-O-Hive", "Golden Gushers",
        },
        late = {
            "PesticidePlanter", "Diamond Drenchers", "Diamond Mask", "Coconut Clogs", "Petal Belt", "Coconut Canister",
            "The Supreme Saturator",
        },
        top = "Tide Popper",
        after = { "Gummy Boots", "HydroponicPlanter", "PetalPlanter", "Coconut Belt", "PlentyPlanter" },
    },
    Red = {
        fields = { "Mushroom Field", "Strawberry Field", "Rose Field", "Pepper Patch" },
        events = { "Crimson", "Tabby", "Festive" },
        hives = { { 15, "Red - Starter" }, { 30, "Red - Mid Game" }, { 45, "Red - Mythic Starter" } },
        mid = {
            "Scythe", "Elite Red Guard", "CandyPlanter", "Red ClayPlanter", "Mondo Belt Bag", "Red Port-O-Hive",
            "Beekeeper's Boots", "Beekeeper's Mask", "Silver Soakers", "TackyPlanter", "Spark Staff", "Honeycomb Belt",
            "Fire Mask", "Porcelain Dipper", "Crimson Guard", "Porcelain Port-O-Hive", "Golden Gushers",
        },
        late = {
            "PesticidePlanter", "Diamond Drenchers", "Demon Mask", "Coconut Clogs", "Petal Belt", "Coconut Canister",
            "The Supreme Saturator",
        },
        top = "Dark Scythe",
        after = { "Gummy Boots", "Heat-TreatedPlanter", "PetalPlanter", "Coconut Belt", "PlentyPlanter" },
    },
    White = {
        fields = { "Sunflower Field", "Pineapple Patch", "Pumpkin Patch", "Coconut Field" },
        events = { "Tabby", "Photon", "Festive" },
        hives = { { 15, "White - Starter" }, { 30, "White - Mid Game" }, { 45, "White - Vector Core" } },
        mid = {
            "Bubble Wand", "CandyPlanter", "Mondo Belt Bag", "Beekeeper's Boots", "Beekeeper's Mask", "Silver Soakers",
            "TackyPlanter", "Spark Staff", "Honeycomb Belt", "Porcelain Dipper", "Porcelain Port-O-Hive", "Golden Gushers",
        },
        late = {
            "PesticidePlanter", "Diamond Drenchers", "Gummy Mask", "Coconut Clogs", "Petal Belt", "Coconut Canister",
            "The Supreme Saturator", "Gummy Boots",
        },
        top = "Gummyballer",
        after = { "PetalPlanter", "Coconut Belt", "PlentyPlanter" },
    },
}

local ANY_EVENTS = { "Tabby", "Cobalt", "Festive" } -- any other route

local function buy(items)
    -- Continue: what lacks materials does not hold up the steps after it
    return { Type = "Purchase", Data = items, Craft = true, Continue = true }
end

-- The goals of a colour, the usual one first.
function RoutePresets.goals(color)
    local plan = PLANS[color]
    return plan and { plan.top, "Porcelain Dipper", RoutePresets.EVERYTHING } or { RoutePresets.EVERYTHING }
end

function RoutePresets.nameOf(color, goal)
    return PLANS[color] and color .. " - " .. goal or RoutePresets.BUILT_IN
end

-- The colour and goal of a route's name, or nil for one the player saved.
function RoutePresets.parse(name)
    if name == RoutePresets.BUILT_IN then
        return RoutePresets.ANY, RoutePresets.EVERYTHING
    end
    for color in pairs(PLANS) do
        for _, goal in ipairs(RoutePresets.goals(color)) do
            if name == RoutePresets.nameOf(color, goal) then
                return color, goal
            end
        end
    end
    return nil
end

-- The event bees Auto Progression gets alongside the route of that name.
function RoutePresets.eventBees(name)
    local plan = PLANS[RoutePresets.parse(name)]
    return plan and plan.events or ANY_EVENTS
end

-- The route of that name and a note, or nil. The built-in one is {} (an empty route means
-- Data.DefaultRoute).
function RoutePresets.get(name)
    local color, goal = RoutePresets.parse(name)
    local plan = PLANS[color]
    if not color then
        return nil
    elseif not plan then
        return {}, "Gear of every colour, any hive"
    end
    local route = {
        { Type = "Codes", Data = table.clone(Data.DefaultRoute[1].Data) },
        { Type = "Field", Data = table.clone(plan.fields) },
        { Type = "Bees", Data = 50 },
    }
    for _, stage in ipairs(plan.hives) do
        table.insert(route, { Type = "Hive", Data = stage[2], Bees = stage[1] })
    end
    table.insert(route, buy(table.clone(EARLY)))
    local stop = table.find(plan.mid, goal)
    if stop then
        table.insert(route, buy(table.move(plan.mid, 1, stop, 1, {})))
        return route, ("%s fields, gear and hive up to the %s"):format(color, goal)
    end
    table.insert(route, buy(table.clone(plan.mid)))
    table.insert(route, buy(table.clone(plan.late)))
    table.insert(route, buy({ plan.top }))
    if goal == RoutePresets.EVERYTHING then
        table.insert(route, buy(table.clone(plan.after)))
    end
    return route, ("%s fields, gear and hive up to the %s"):format(color, goal == plan.top and goal or "last item")
end

return RoutePresets
