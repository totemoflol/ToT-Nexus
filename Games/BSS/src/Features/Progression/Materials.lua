--[[
    Features/Progression/Materials.lua
    Where the materials of route items come from, and which item to go for first.

        Materials.rows(materials, stats)  -> { { material, have, need, missing, field, where, reach } }
            what { Type = amount } is short of, broken down through the Blender's recipes to what can be
            picked up (1500 Blue Extract -> 75,000 Blueberries and 15,000 Royal Jelly)
        Materials.pick(list, stats)       -> the entry of { { item, materials, craft }, ... } to go for, and
                                             whether it is within reach
        Materials.toFetch(needs, stats, craft) -> { material = amount } worth fetching from fields right now

    One item is gone for at a time, and everything (the farmer, Next Goal, View Progress) follows it:
    the first one that can be got to without planters or quests. An item short of Honeysuckle used to
    send the farmer to its other ingredients for days without coming any closer.

    What only a fight drops can be got to while that fight is switched on: with everything in Combat off the
    Brave Guard and its three Stingers were the goal for good, and all behind it waited.

    Seen in the game: Blueberries in Pine Tree Forest, Pineapples in Pineapple Patch, Strawberries in
    Strawberry Field. The other fields here are the ones the game names after them or of that colour.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Blender = require("Features/Progression/Blender")
local JellyShop = require("Features/Progression/JellyShop")
local TicketShop = require("Features/Progression/TicketShop")
local Safety = require("Features/Farming/Safety")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Toys = require("Game/Toys")

local Materials = {}

-- best field first
local FIELDS = {
    Blueberry = { "Pine Tree Forest", "Bamboo Field", "Blue Flower Field" },
    Strawberry = { "Strawberry Field", "Mushroom Field" },
    SunflowerSeed = { "Sunflower Field" },
    Pineapple = { "Pineapple Patch" },
}
local ELSEWHERE = { -- comes in along the way
    RoyalJelly = "dispenser, tokens",
    MagicBean = "tickets, quests",
}
local FIGHTS = { -- dropped by one that has to be switched on
    Stinger = { "Vicious Bee", "combat.killvicious" },
    Coconut = { "Coconut Crab", "combat.killcrab" },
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

-- Where a material that no field gives comes from, as text, and whether that brings any now. nil: not known.
local function elsewhere(material)
    local fight, dispenser = FIGHTS[material], Materials.DISPENSERS[material]
    if material == "RoyalJelly" and JellyShop.on() then
        return "shop, dispenser", true
    elseif not fight then
        return ELSEWHERE[material], ELSEWHERE[material] ~= nil
    elseif Config.get(fight[2]) == true then
        return fight[1], true
    elseif dispenser and Toys.exists(dispenser) and not Toys.blockedReason(dispenser) then
        return "dispenser", true
    end
    return fight[1] .. " (off)", false
end

-- Reads game modules: only from loops, never while the tabs are built. What a field gives comes
-- first, then what is missing most.
function Materials.rows(materials, stats)
    local rows, forTickets = {}, {}
    local short, names = Blender.shortages(materials, stats), {}
    for material in pairs(short) do
        table.insert(names, material)
    end
    table.sort(names)
    for _, material in ipairs(names) do
        local missing = short[material]
        if not Blender.craftable(material) then
            local field = fieldFor(material)
            local source, brings = elsewhere(material)
            if materials[material] and not field and TicketShop.on() then -- what the item itself takes, all of it together
                table.insert(forTickets, { Type = material, Amount = missing })
                if TicketShop.price(forTickets) then
                    source, brings = "tickets", true
                else
                    table.remove(forTickets)
                end
            end
            local vial = string.find(material, "Vial$") ~= nil
            local have = GameModules.itemCount(material)
            table.insert(rows, {
                material = material,
                have = have,
                need = have + missing,
                missing = missing,
                field = field,
                where = field or source or vial and "Nectar Condenser" or "planters, quests",
                reach = field ~= nil or brings
                    or source == nil and Config.get(vial and "toys.nectarcondenser" or "planters.enabled") == true,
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
-- condenser, while they are used). `craft` false: nothing is crafted for it.
function Materials.reachable(materials, stats, craft)
    if craft == false or Blender.closed() then
        for material, amount in pairs(materials) do
            if GameModules.itemCount(material) < amount and Blender.craftable(material) then
                return false
            end
        end
    end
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
        if Materials.reachable(entry.materials, stats, entry.craft) then
            return entry, true
        end
        local first = not farmable and Materials.rows(entry.materials, stats)[1]
        farmable = farmable or first and first.field and entry or nil
    end
    return farmable or list[1], false
end

local AHEAD = 5 -- crafted units the fruit is fetched for at a time
local JELLY_AHEAD = 100 -- the Royal Jelly for those, and more
local BUSY_SECONDS = 3600 -- the Blender has that much to do: more fruit would only lie there

--[[
    What to fetch from fields now for an item that costs `needs` ({ { Type, Amount } }): what it takes itself in
    full, and for the Blender only what the next few crafts take whose other ingredients are there. An
    extract is 50 fruit and 10 Royal Jelly: without the jelly a thousand fruit bring the item no closer,
    and the honey of the better field is lost for them. Royal Jelly that can be bought counts as there.
]]
function Materials.toFetch(needs, stats, craft)
    local eggs = type(stats.Eggs) == "table" and stats.Eggs or {}
    local left, fetch = {}, {}
    if craft ~= false and JellyShop.on() then
        left.RoyalJelly = (tonumber(eggs.RoyalJelly) or 0) + JellyShop.canPay(JELLY_AHEAD)
    end
    -- Takes `amount` of `material` out of what is there, what fields give and what can be crafted of it.
    local function get(material, amount, depth)
        local here = left[material] or (tonumber(eggs[material]) or 0) + Blender.making(material)
        left[material] = math.max(here - amount, 0)
        amount -= here
        if amount <= 0 then
            return true
        elseif fieldFor(material) then
            fetch[material] = (fetch[material] or 0) + amount
            return true
        end
        local ingredients = depth < 6 and Blender.ingredients(material)
        for _, ingredient in ipairs(ingredients or {}) do
            if not get(ingredient.Type, amount * (tonumber(ingredient.Amount) or 1), depth + 1) then
                return false
            end
        end
        return ingredients ~= nil and ingredients ~= false
    end
    local order, seconds = Blender.order()
    local ahead = craft ~= false and not Blender.closed() and not (order and seconds > BUSY_SECONDS) and AHEAD or 0
    for _, need in ipairs(needs) do
        if fieldFor(need.Type) then
            get(need.Type, need.Amount, 0)
        else
            local here = left[need.Type] or (tonumber(eggs[need.Type]) or 0) + Blender.making(need.Type)
            left[need.Type] = math.max(here - need.Amount, 0)
            for _ = 1, need.Amount - here do
                if ahead <= 0 then
                    break
                end
                local leftBefore, fetchBefore = table.clone(left), table.clone(fetch)
                if not get(need.Type, 1, 0) then
                    left, fetch = leftBefore, fetchBefore
                    break
                end
                for material, amount in pairs(fetch) do
                    if amount ~= fetchBefore[material] then
                        ahead -= 1 -- a unit all of whose ingredients are there is only waiting for the Blender
                        break
                    end
                end
            end
        end
    end
    return fetch
end

return Materials
