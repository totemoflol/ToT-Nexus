--[[
    Game/TokenKinds.lua
    The kinds of token on a field, by name, for Farming > Priority Tokens.

    A token in workspace.Collectibles is a Part named "C" whose FrontDecal
    shows its picture, so a kind is recognised by that picture's asset id.
      Items (food, jellies, ingredients): ItemPackages.Icon gave these ids in
        the game; they are listed here so the setting works without reading
        any game module.
      Abilities (Focus, Haste, Baby Love ...): the picture comes from the
        game's own data: BeeAbilityDefs[name].Collectible -> Collectibles
        .GetVisuals. Read once, the first time Priority Tokens is used.

    Several abilities share a picture (the three bomb colours, Haste / Rage+
    / Pollen Boost, the honey gift tiers); choosing one of them prefers all
    that look the same, which is the best a picture can say. Plain honey
    tokens share the picture of the Honey Gift ability, so Honey Gift is
    left out of "All Ability Tokens".
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local GameModules = require("Game/GameModules")
local Logger = require("Core/Logger")

local TokenKinds = {}

local GROUP_ABILITIES = "All Ability Tokens"
local GROUP_FOOD = "All Fruit & Treat Tokens"
local HONEY_ID = "1472135114" -- ReplicatedStorage.ItemPackages.Honey.HoneyIcon

-- Display name -> picture id (from ItemPackages.Icon).
local ITEMS = {
    { "Honey", "1472135114" },
    { "Strawberry", "1952740625" },
    { "Blueberry", "2028453802" },
    { "Pineapple", "1952796032" },
    { "Sunflower Seed", "1952682401" },
    { "Treat", "2028574353" },
    { "Gumdrops", "1838129169" },
    { "Neonberry", "4483267595" },
    { "Bitterberry", "4483236276" },
    { "Atomic Treat", "4520736128" },
    { "Moon Charm", "2306224708" },
    { "Royal Jelly", "1471882621" },
    { "Star Jelly", "2319943273" },
    { "Ticket", "1674871631" },
    { "Glitter", "2542899798" },
    { "Glue", "2504978518" },
    { "Enzymes", "2584584968" },
    { "Oil", "2545746569" },
    { "Stinger", "2314214749" },
    { "Magic Bean", "2529092020" },
    { "Tropical Drink", "3835877932" },
    { "Honeysuckle", "8277901755" },
    { "Jelly Beans", "3080740120" },
    { "Cloud Vial", "3030569073" },
    { "Coconut", "3012679515" },
    { "Red Extract", "2495935291" },
    { "Blue Extract", "2495936060" },
}

local FOOD = { "Strawberry", "Blueberry", "Pineapple", "Sunflower Seed", "Treat", "Gumdrops", "Neonberry", "Bitterberry", "Atomic Treat" }

-- Ability names as in BeeAbilityDefs (the dropdown shows these).
local ABILITIES = {
    "Baby Love", "Beamstorm", "Blue Bomb", "Red Bomb", "Buzz Bomb", "Blue Boost", "Red Boost", "White Boost",
    "Festive Gift", "Fetch", "Flame Fuel", "Focus", "Fuzz Bombs", "Glob", "Gumdrop Barrage", "Haste",
    "Honey Mark", "Impale", "Inferno", "Inflate Balloons", "Inspire", "Mark Surge", "Melody", "Mind Hack",
    "Pollen Haze", "Pollen Mark", "Puppy Love", "Rage", "Rain Cloud", "Scratch", "Summon Frog",
    "Surprise Party", "Tabby Love", "Target Practice", "Token Link", "Tornado", "Triangulate",
}

local itemIds = {}
for _, entry in ipairs(ITEMS) do
    itemIds[entry[1]] = entry[2]
end

-- The names shown in the dropdown, in order: the two groups, abilities, items.
function TokenKinds.options()
    local list = { GROUP_ABILITIES, GROUP_FOOD }
    for _, name in ipairs(ABILITIES) do
        table.insert(list, name)
    end
    for _, entry in ipairs(ITEMS) do
        table.insert(list, entry[1])
    end
    return list
end

-- Rares List (Debug > Detected Features): stickers and every item but honey.
function TokenKinds.rareOptions()
    local list = { "Sticker" }
    for _, entry in ipairs(ITEMS) do
        if entry[1] ~= "Honey" then
            table.insert(list, entry[1])
        end
    end
    return list
end

-- The names of a set of item picture ids, and how many of the ids are no item (abilities: their
-- pictures are only known to the game). For configs that keep ids.
function TokenKinds.namesOf(ids)
    local names, unknown = {}, 0
    for id in pairs(ids) do
        local name = nil
        for _, entry in ipairs(ITEMS) do
            name = entry[2] == tostring(id) and entry[1] or name
        end
        if name then
            names[name] = true
        else
            unknown += 1
        end
    end
    return names, unknown
end

local abilityIds = nil -- ability def name -> picture id, read from the game once

local function loadAbilityIds()
    if abilityIds then
        return abilityIds
    end
    abilityIds = {}
    local collectibles = GameModules.get("Collectibles")
    -- BeeAbilityDefs returns a function that builds the table (GameModules.get only takes tables).
    local defs = nil
    local node = game:GetService("ReplicatedStorage"):FindFirstChild("BeeAbilityDefs")
    local okRequire, builder = Env.gameCall(require, node)
    if okRequire and type(builder) == "function" then
        local okBuild, built = Env.gameCall(builder)
        defs = okBuild and built or nil
    end
    if type(defs) ~= "table" or not collectibles or type(collectibles.GetVisuals) ~= "function" then
        Logger.warn("Pick Up First: could not read the ability pictures from the game; only item tokens can be prioritised")
        local empty = abilityIds
        abilityIds = nil -- try again on the next change of the setting
        return empty
    end
    for name, def in pairs(defs) do
        if type(def) == "table" and type(def.Collectible) == "table" then
            local ok, _, icon = Env.gameCall(collectibles.GetVisuals, def.Collectible)
            local id = ok and icon and tostring(icon):match("%d+")
            if id then
                abilityIds[name] = id
            end
        end
    end
    return abilityIds
end

-- Picture ids of one ability: its own definition and its "+" / "Sync" kin.
local function idsOfAbility(name, out)
    for defName, id in pairs(loadAbilityIds()) do
        if defName == name or defName:sub(1, #name + 1) == name .. "+" or defName:sub(1, #name + 1) == name .. " " then
            out[id] = true
        end
    end
end

-- A set of picture ids from the chosen names (`selected` maps name -> true).
-- Returns nil when nothing is chosen.
function TokenKinds.resolve(selected)
    local ids = {}
    local any = false
    for name, on in pairs(selected or {}) do
        if on == true then
            any = true
            if name == GROUP_ABILITIES then
                for _, id in pairs(loadAbilityIds()) do
                    if id ~= HONEY_ID then
                        ids[id] = true
                    end
                end
            elseif name == GROUP_FOOD then
                for _, food in ipairs(FOOD) do
                    ids[itemIds[food]] = true
                end
            elseif itemIds[name] then
                ids[itemIds[name]] = true
            else
                idsOfAbility(name, ids)
            end
        end
    end
    return any and ids or nil
end

-- The name used here for what a quest calls a token ("Red Boost", "Strawberry", "Red Ability", "Bomb"),
-- nil when no token goes by that name (loot of a boss, for one). Reads game data: only from loops.
function TokenKinds.known(tag)
    if type(tag) ~= "string" then
        return nil
    end
    local plain = tag:gsub("%s", "")
    for _, entry in ipairs(ITEMS) do
        if entry[1]:gsub("%s", "") == plain then
            return entry[1]
        end
    end
    if string.find(tag, "Ability") then
        return GROUP_ABILITIES
    elseif tag == "Bomb" then
        return "Buzz Bomb" -- the bombs of all colours share its picture
    end
    local ids = {}
    idsOfAbility(tag, ids)
    return next(ids) and tag or nil
end

return TokenKinds
