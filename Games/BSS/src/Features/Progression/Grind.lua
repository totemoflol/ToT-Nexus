--[[
    Features/Progression/Grind.lua
    Farm Missing Materials (Progression tab): farms what the next item of the route is short of.

    The next item is the first one of the route that lacks materials a field gives. Its materials are broken down
    through the Blender's recipes to what can be picked up (1500 Blue Extract -> 75,000 Blueberries
    and 15,000 Royal Jelly), less what is on hand. Then, while the switch and Auto Progression are on:
        fields      Autofarm is sent where the most needed ingredient drops, and its tokens are
                    picked first. Quests, badges and sprouts go first (their overrides are stronger).
        dispensers  the ones giving a needed ingredient are claimed even when they are not ticked
    What neither gives (Stingers, vials ...) is only listed, with where it comes from.

    Seen in the game: Blueberries in Pine Tree Forest, Pineapples in Pineapple Patch, Strawberries in
    Strawberry Field. The other fields here are the ones the game names after them or of that colour.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local AutoProgression = require("Features/Progression/AutoProgression")
local Blender = require("Features/Progression/Blender")
local FarmState = require("Features/Farming/FarmState")
local Safety = require("Features/Farming/Safety")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")

local Grind = {}

local SOURCE = "grind"
local PRIORITY = 12 -- above Farm Best Field (10), below badges (15) and quests (20)
local INTERVAL = 10
local LOOK_SECONDS = 8

-- best field first
local FIELDS = {
    Blueberry = { "Pine Tree Forest", "Bamboo Field", "Blue Flower Field" },
    Strawberry = { "Strawberry Field", "Mushroom Field" },
    SunflowerSeed = { "Sunflower Field" },
    Pineapple = { "Pineapple Patch" },
}
local TOKENS = { Blueberry = "Blueberry", Strawberry = "Strawberry", SunflowerSeed = "Sunflower Seed", Pineapple = "Pineapple" }
local DISPENSERS = {
    Blueberry = "Blueberry Dispenser",
    Strawberry = "Strawberry Dispenser",
    Treat = "Treat Dispenser",
    Coconut = "Coconut Dispenser",
    RoyalJelly = "Free Royal Jelly Dispenser",
}
local ELSEWHERE = {
    Stinger = "Vicious Bee, mobs",
    Coconut = "coconuts, crab",
    RoyalJelly = "dispenser, tokens",
}

-- The needed ingredients' dispensers (read by Features/Toys/Dispensers; a plain table, so the Toys
-- tab can be built without touching a game module).
Grind.dispensers = {}

local looked, lookedAt = nil, -math.huge
local current = nil -- the ingredient being farmed

local function on()
    return Config.get("progression.enabled") == true and Config.get("progression.grind") == true
end

local function fieldFor(material)
    local bees = Hive.beeCount()
    for _, field in ipairs(FIELDS[material] or {}) do
        local info = Data.FieldInfo[field]
        if info and info.bees <= bees and not Safety.avoided(field) then
            return field
        end
    end
    return nil
end

--[[
    { item = name, rows = { { material, have, need, field, where } } } of the item to farm for (the ingredients still short, the ones a field gives first, most missing first), or
    nil. Reads game modules: only from loops, never while the tabs are built.
]]
function Grind.look()
    if os.clock() - lookedAt < LOOK_SECONDS then
        return looked
    end
    lookedAt, looked = os.clock(), nil
    local stats = GameModules.stats()
    for _, short in ipairs(stats and AutoProgression.shortItems() or {}) do
        local rows = {}
        for material, missing in pairs(Blender.shortages(short.materials, stats)) do
            if not Blender.craftable(material) then
                local field = fieldFor(material)
                table.insert(rows, {
                    material = material,
                    have = (GameModules.itemCount(material)),
                    need = (GameModules.itemCount(material)) + missing,
                    missing = missing,
                    field = field,
                    where = field or ELSEWHERE[material] or (string.find(material, "Vial$") and "Nectar Condenser") or "planters, quests",
                })
            end
        end
        table.sort(rows, function(a, b)
            if (a.field ~= nil) ~= (b.field ~= nil) then
                return a.field ~= nil
            end
            if a.missing ~= b.missing then
                return a.missing > b.missing
            end
            return a.material < b.material
        end)
        -- an item that only waits for things no field gives is passed over for one that can be farmed for
        looked = looked or { item = short.item, rows = rows }
        if rows[1] and rows[1].field then
            looked = { item = short.item, rows = rows }
            break
        end
    end
    return looked
end

local function clear()
    FarmState.clearOverride(SOURCE)
    table.clear(FarmState.grindTokens)
    table.clear(Grind.dispensers)
    current = nil
end

local function step()
    if not on() then
        return clear()
    end
    local result = Grind.look()
    table.clear(FarmState.grindTokens)
    table.clear(Grind.dispensers)
    local pick
    for _, row in ipairs(result and result.rows or {}) do
        if DISPENSERS[row.material] then
            Grind.dispensers[DISPENSERS[row.material]] = true
        end
        if TOKENS[row.material] then
            FarmState.grindTokens[TOKENS[row.material]] = true
        end
        -- the ingredient being farmed is finished before the next one is started
        if row.field and (not pick or row.material == current) then
            pick = row
        end
    end
    if not pick then
        current = nil
        return FarmState.clearOverride(SOURCE)
    end
    if pick.material ~= current then
        current = pick.material
        Logger.info(("Auto Progression: farming %s in %s for the %s"):format(pick.material, pick.field, Data.itemLabel(result.item)))
    end
    FarmState.setOverride(SOURCE, pick.field, PRIORITY, ("%s for the %s"):format(pick.material, Data.itemLabel(result.item)))
end

function Grind.init()
    Binder.toggle("progression.grind", function()
        TaskManager:Loop("progression.grind", INTERVAL, step)
    end, function()
        TaskManager:Cancel("progression.grind")
        clear()
    end)
    Config.onChanged("progression.route", function()
        lookedAt = -math.huge
    end)
end

return Grind
