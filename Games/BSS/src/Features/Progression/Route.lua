--[[
    Features/Progression/Route.lua
    The Auto Progression route in Atlas's format (config.toys.route).

    Read from Atlas's progression handler (Pass 5 handler 91) and its route
    import/export handlers (60, 61). A route is a JSON array of steps:

        { "Type": "Purchase", "Data": ["Rake", "Jar"], "Bees": 10 }
            buy each item that is not owned yet; with "Bees", only once the
            hive has that many bees
        { "Type": "Bees", "Data": 15 }
            hive slots and basic eggs until the hive has 15 bees, worked alongside the later steps
        { "Type": "Field", "Data": ["Sunflower Field", "Clover Field"] }
            farm the last field in the list the bee count allows
            (Atlas sets autofarm.field1)
        { "Type": "Codes", "Data": ["code1", "code2"] }
            redeem promo codes once; with "Bees", only from that many bees; with "Group": true, only
            for members of the game's group
        { "Type": "Event Bee", "Data": [...] } and { "Type": "Present", "Data": [...] }
            Atlas event steps (event bees, Beesmas presents). ToT Hub keeps
            them in the route but does not run them.

    ToT Hub's own:
        { "Type": "Hive", "Data": "Blue - Mid Game", "Bees": 25 }
            a hive stage: from that many bees the Hive builder works towards this comp
            (Game/HiveComps). With "Cells": { "x,y": "PreciseBee" } the stage has its own cells.
            Stages run alongside the route wherever they stand in it; the last one reached counts.
        "Continue": true on a Purchase step
            items that only lack materials do not hold up the steps after it

    "Data" may be one value or a list (Atlas: type(Data) == "table" and Data
    or { Data }). Atlas walks the route in order every cycle; ToT Hub does
    the same and stops at the first step that still has work to do.

    Older ToT Hub routes ({ Type = "Rake", Category = "Collector" } and
    { Category = "HiveSlot", Until = 25 }) are converted by Route.normalize.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")

local Route = {}

Route.KNOWN_TYPES = {
    Purchase = true,
    Bees = true,
    Field = true,
    Codes = true,
    ["Event Bee"] = true,
    Present = true,
    Hive = true,
}

-- Atlas: type(step.Data) == "table" and step.Data or { step.Data }
function Route.dataList(data)
    if type(data) == "table" then
        return data
    end
    if data == nil then
        return {}
    end
    return { data }
end

function Route.isLegacyStep(step)
    return type(step) == "table" and step.Category ~= nil and step.Data == nil
end

-- Copy of `route` in Atlas's format. Consecutive legacy item steps become
-- one Purchase step; legacy hive slot steps become Bees steps.
function Route.normalize(route)
    if type(route) ~= "table" then
        return {}
    end
    local out = {}
    local pending = nil
    local function flush()
        if pending then
            table.insert(out, { Type = "Purchase", Data = pending })
            pending = nil
        end
    end
    for _, step in ipairs(route) do
        if Route.isLegacyStep(step) then
            if step.Category == "HiveSlot" then
                flush()
                table.insert(out, { Type = "Bees", Data = tonumber(step.Until) or 0 })
            elseif type(step.Type) == "string" then
                pending = pending or {}
                table.insert(pending, step.Type)
            end
        elseif type(step) == "table" then
            flush()
            local copy = {}
            for key, value in pairs(step) do
                copy[key] = value
            end
            table.insert(out, copy)
        end
    end
    flush()
    return out
end

local function isStringList(data)
    for _, value in ipairs(Route.dataList(data)) do
        if type(value) ~= "string" then
            return false
        end
    end
    return true
end

-- nil when `route` (already normalized) can be used, else the problem.
function Route.validate(route)
    if type(route) ~= "table" or #route == 0 then
        return "the route is not a list of steps"
    end
    for index, step in ipairs(route) do
        if type(step) ~= "table" or type(step.Type) ~= "string" or step.Type == "" then
            return ("step %d has no Type"):format(index)
        end
        if step.Type == "Bees" and type(step.Data) ~= "number" then
            return ("step %d: Bees needs a number"):format(index)
        end
        if (step.Type == "Purchase" or step.Type == "Field") and (step.Data == nil or not isStringList(step.Data)) then
            return ("step %d: %s needs a name or a list of names"):format(index, step.Type)
        end
        if step.Type == "Hive" then
            if type(step.Data) ~= "string" then
                return ("step %d: Hive needs a comp name"):format(index)
            end
            for key, bee in pairs(type(step.Cells) == "table" and step.Cells or {}) do
                if type(key) ~= "string" or type(bee) ~= "string" then
                    return ("step %d: Cells must name a bee per cell"):format(index)
                end
            end
        end
        if step.Bees ~= nil and type(step.Bees) ~= "number" then
            return ("step %d: Bees must be a number"):format(index)
        end
    end
    return nil
end

-- What the route editor calls each kind of step, in the order of its list.
Route.KINDS = {
    { Type = "Purchase", Name = "Items To Buy" },
    { Type = "Hive", Name = "Hive To Build" },
    { Type = "Field", Name = "Fields To Farm" },
    { Type = "Bees", Name = "Bees To Reach" },
    { Type = "Event Bee", Name = "Event Bees" },
    { Type = "Codes", Name = "Codes To Redeem" },
}

function Route.kindName(kind)
    for _, entry in ipairs(Route.KINDS) do
        if entry.Type == kind then
            return entry.Name
        end
    end
    return tostring(kind)
end

-- An empty step for the editor.
function Route.newStep(kind, bees)
    if kind == "Purchase" then
        return { Type = kind, Data = {}, Craft = true, Continue = true }
    elseif kind == "Bees" then
        return { Type = kind, Data = 50 }
    elseif kind == "Hive" then
        return { Type = kind, Data = "My Hive", Bees = bees or 0, Cells = {} }
    end
    return { Type = kind, Data = {} }
end

-- The hive stage for `bees` bees: the one that asks for the most of those reached (a later step
-- wins a tie). Returns its step and index, or nil.
function Route.stageFor(route, bees)
    local best, bestIndex
    for index, step in ipairs(route) do
        local from = tonumber(step.Bees) or 0
        if step.Type == "Hive" and from <= bees and (not best or from >= (tonumber(best.Bees) or 0)) then
            best, bestIndex = step, index
        end
    end
    return best, bestIndex
end

local function names(data, limit)
    local shown = {}
    for index = 1, math.min(#data, limit) do
        shown[index] = Data.itemLabel(tostring(data[index]))
    end
    return table.concat(shown, ", ")
end

-- A step in plain words.
function Route.label(step)
    if type(step) ~= "table" then
        return "?"
    end
    local data = Route.dataList(step.Data)
    if step.Type == "Hive" then
        local from = tonumber(step.Bees) or 0
        return from > 0 and ("Hive from %d bees: %s"):format(from, tostring(step.Data)) or "Hive: " .. tostring(step.Data)
    elseif step.Type == "Bees" then
        return ("Grow to %s bees"):format(tostring(step.Data))
    elseif step.Type == "Present" then
        return "Beesmas presents (not run)"
    elseif #data == 0 then
        return Route.kindName(step.Type) .. ": tap to fill in"
    elseif step.Type == "Purchase" then
        return #data <= 2 and "Buy " .. names(data, 2) or ("Buy %d items: %s ..."):format(#data, names(data, 2))
    elseif step.Type == "Field" then
        return #data == 1 and "Farm " .. names(data, 1) or ("Farm the best of %d fields"):format(#data)
    elseif step.Type == "Codes" then
        return ("Redeem %d codes"):format(#data)
    elseif step.Type == "Event Bee" then
        return "Get event bees: " .. names(data, 4)
    end
    return tostring(step.Type)
end

return Route
