--[[
    Game/Catalog.lua
    Sorts what the shops sell into groups a player looks for. The game only knows Tool, Vehicle, Structure, Furniture, Wire, Gift and
    Loose Item (read live 2026-12-26: 120 things, 65 of them "Structure"), so the rest is told by the item's id.

        Catalog.ORDER                -> { "Axes", "Trucks", ... }, as they are listed
        Catalog.groupOf(item)        -> "Trailers"        item: see Game/Shop
        Catalog.sort(items)          -> { Axes = { item, ... }, ... }, the cheapest first
]]

local Catalog = {}

Catalog.ORDER = { "Axes", "Trucks", "Trailers", "Sawmills", "Conveyors", "Wires", "Logic", "Lights", "Furniture", "Paintings", "Glass And Doors", "Gifts", "Other" }

-- The first one that fits. Kind: the game's type, "" = any. Then parts of the id; none: all of that kind.
local RULES = {
    { "Trailers", "Vehicle", "Trailer" },
    { "Trucks", "Vehicle" },
    { "Axes", "Tool" },
    { "Gifts", "Gift" },
    { "Lights", "", "Icicle", "Lamp", "Light" },
    { "Wires", "Wire" },
    { "Paintings", "", "Painting" },
    { "Furniture", "Furniture" },
    { "Conveyors", "Structure", "Conveyor" },
    { "Sawmills", "Structure", "Sawmill", "ChopSaw", "LogSweeper", "WoodChecker" },
    { "Glass And Doors", "Structure", "Glass", "Door", "Hatch" },
    { "Logic", "Structure", "Gate", "Add", "BCD", "Segment", "Buffer", "Button", "Lever", "Pressure", "Switch", "Counter", "Latch", "Signal", "Laser" },
}

function Catalog.groupOf(item)
    for _, rule in ipairs(RULES) do
        if rule[2] == "" or rule[2] == item.kind then
            if #rule == 2 then
                return rule[1]
            end
            for index = 3, #rule do
                if item.id:find(rule[index], 1, true) then
                    return rule[1]
                end
            end
        end
    end
    return "Other"
end

function Catalog.sort(items)
    local groups = {}
    for _, name in ipairs(Catalog.ORDER) do
        groups[name] = {}
    end
    for _, item in ipairs(items) do
        table.insert(groups[Catalog.groupOf(item)], item)
    end
    for _, group in pairs(groups) do
        table.sort(group, function(a, b)
            if a.price ~= b.price then
                return a.price < b.price
            end
            return a.label < b.label
        end)
    end
    return groups
end

return Catalog
