--[[
    Features/Progression/Materials.lua
    Where the materials of route items come from, and which item to go for first.

        Materials.rows(materials, stats)  -> { { material, have, need, missing, field, where, reach } }
            what { Type = amount } is short of, broken down through the Blender's recipes to what can be
            picked up (1500 Blue Extract -> 75,000 Blueberries and 15,000 Royal Jelly)
        Materials.pick(list, stats)       -> the entry of { { item, materials }, ... } to go for

    One item is gone for at a time, and everything (the farmer, Next Goal, View Progress) follows it:
    the first one that can be got to without planters or quests. An item short of Honeysuckle used to
    send the farmer to its other ingredients for days without coming any closer.

    Seen in the game: Blueberries in Pine Tree Forest, Pineapples in Pineapple Patch, Strawberries in
    Strawberry Field. The other fields here are the ones the game names after them or of that colour.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Blender = require("Features/Progression/Blender")
local Safety = require("Features/Farming/Safety")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")

local Materials = {}

-- best field first
local FIELDS = {
    Blueberry = { "Pine Tree Forest", "Bamboo Field", "Blue Flower Field" },
    Strawberry = { "Strawberry Field", "Mushroom Field" },
    SunflowerSeed = { "Sunflower Field" },
    Pineapple = { "Pineapple Patch" },
}
local ELSEWHERE = { -- comes in along the way
    Stinger = "Vicious Bee, mobs",
    Coconut = "coconuts, crab",
    RoyalJelly = "dispenser, tokens",
}
-- material -> its token's name (Game/TokenKinds)
Materials.TOKENS = {
    Blueberry = "Blueberry",
    Strawberry = "Strawberry",
    SunflowerSeed = "Sunflower Seed",
    Pineapple = "Pineapple",
    RoyalJelly = "Royal Jelly",
}
Materials.DISPENSERS = {
    Blueberry = "Blueberry Dispenser",
    Strawberry = "Strawberry Dispenser",
    Treat = "Treat Dispenser",
    Coconut = "Coconut Dispenser",
    RoyalJelly = "Free Royal Jelly Dispenser",
}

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

-- The field to go to for a token (its Game/TokenKinds name), nil when no field is known for it.
function Materials.fieldOfToken(name)
    for material, token in pairs(Materials.TOKENS) do
        if token == name then
            return fieldFor(material)
        end
    end
    return nil
end

-- Reads game modules: only from loops, never while the tabs are built. What a field gives comes
-- first, then what is missing most.
function Materials.rows(materials, stats)
    local rows = {}
    for material, missing in pairs(Blender.shortages(materials, stats)) do
        if not Blender.craftable(material) then
            local field, elsewhere = fieldFor(material), ELSEWHERE[material]
            local vial = string.find(material, "Vial$") ~= nil
            local have = GameModules.itemCount(material)
            table.insert(rows, {
                material = material,
                have = have,
                need = have + missing,
                missing = missing,
                field = field,
                where = field or elsewhere or vial and "Nectar Condenser" or "planters, quests",
                reach = field ~= nil or elsewhere ~= nil
                    or Config.get(vial and "toys.nectarcondenser" or "planters.enabled") == true,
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
    return rows
end

-- True when all that is missing comes from fields, dispensers, mobs or the Blender (or planters / the
-- condenser, while they are used).
function Materials.reachable(materials, stats)
    for _, row in ipairs(Materials.rows(materials, stats)) do
        if not row.reach then
            return false
        end
    end
    return true
end

-- The first within reach; without one the first a field gives something for, else the first.
function Materials.pick(list, stats)
    local farmable
    for _, entry in ipairs(list) do
        if Materials.reachable(entry.materials, stats) then
            return entry
        end
        local first = not farmable and Materials.rows(entry.materials, stats)[1]
        farmable = farmable or first and first.field and entry or nil
    end
    return farmable or list[1]
end

return Materials
