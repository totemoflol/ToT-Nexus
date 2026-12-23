--[=[
    Features/Farming/Patterns.lua
    Movement patterns used while farming a field, plus custom patterns.

    A pattern is a list of points { x, z } in the range -1..1, relative to
    the field centre: x = -1 is one edge of the field, x = 1 the other.
    Autofarm scales the points by the field size and autofarm.patternsize.

    Add a built-in pattern by adding a function to `Builtin` and its name to
    Data.Patterns. Custom patterns (Atlas "custom farm pattern" import/export)
    are stored as JSON in AtlasX/patterns/<name>.json:
        { "points": [[-1, -1], [1, -1], [1, 1]] }
]=]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Util = require("Core/Util")
local FileSystem = require("Core/FileSystem")
local Info = require("Configuration/Info")

local Patterns = {}

local FOLDER = Info.MainFolder .. "/patterns"

local Builtin = {}

-- Back and forth rows across the field.
function Builtin.Snake()
    local points = {}
    local rows = 6
    for row = 0, rows - 1 do
        local z = -1 + row * (2 / (rows - 1))
        if row % 2 == 0 then
            table.insert(points, { -1, z })
            table.insert(points, { 1, z })
        else
            table.insert(points, { 1, z })
            table.insert(points, { -1, z })
        end
    end
    return points
end

function Builtin.Circle()
    local points = {}
    local steps = 12
    for step = 0, steps - 1 do
        local angle = step / steps * math.pi * 2
        table.insert(points, { math.cos(angle), math.sin(angle) })
    end
    return points
end

function Builtin.Square()
    return { { -1, -1 }, { 0, -1 }, { 1, -1 }, { 1, 0 }, { 1, 1 }, { 0, 1 }, { -1, 1 }, { -1, 0 } }
end

function Builtin.Diamond()
    return { { 0, -1 }, { 1, 0 }, { 0, 1 }, { -1, 0 } }
end

-- Diagonals between the corners, crossing the centre.
function Builtin.CornerXSnake()
    return { { -1, -1 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { 0, 0 } }
end

function Builtin.Spiral()
    local points = {}
    local turns = 3
    local steps = 24
    for step = steps, 1, -1 do
        local radius = step / steps
        local angle = step / steps * turns * math.pi * 2
        table.insert(points, { radius * math.cos(angle), radius * math.sin(angle) })
    end
    return points
end

function Builtin.Random()
    local points = {}
    for _ = 1, 10 do
        table.insert(points, { math.random() * 2 - 1, math.random() * 2 - 1 })
    end
    return points
end

function Builtin.Stationary()
    return { { 0, 0 } }
end

Patterns.Builtin = Builtin

local function customPath(name)
    return FOLDER .. "/" .. name .. ".json"
end

function Patterns.customNames()
    local names = {}
    for _, file in ipairs(FileSystem.list(FOLDER, ".json")) do
        table.insert(names, (string.gsub(file, "%.json$", "")))
    end
    return names
end

-- Built-in names followed by custom names.
function Patterns.allNames()
    local Data = require("Game/Data")
    local names = table.clone(Data.Patterns)
    for _, name in ipairs(Patterns.customNames()) do
        if not table.find(names, name) then
            table.insert(names, name)
        end
    end
    return names
end

local function validatePoints(points)
    if type(points) ~= "table" or #points == 0 then
        return false, "pattern has no points"
    end
    for index, point in ipairs(points) do
        if type(point) ~= "table" or type(point[1]) ~= "number" or type(point[2]) ~= "number" then
            return false, "point " .. index .. " is not [x, z]"
        end
        point[1] = math.clamp(point[1], -1, 1)
        point[2] = math.clamp(point[2], -1, 1)
    end
    return true
end

function Patterns.loadCustom(name)
    local ok, content = FileSystem.read(customPath(name))
    if not ok then
        return nil, "Pattern not found"
    end
    local decoded = Util.jsonDecode(content)
    local points = type(decoded) == "table" and (decoded.points or decoded) or nil
    local valid, err = validatePoints(points)
    if not valid then
        return nil, err
    end
    return points
end

-- Custom patterns as read from their files: the farmer asks on every lap, the file is read at
-- most every CUSTOM_TTL seconds (another tab may have saved it).
local CUSTOM_TTL = 60
local customCache = {} -- name -> { at, points }

-- Returns the point list for `name` (built-in or custom). Falls back to Snake.
function Patterns.get(name)
    local builder = Builtin[name]
    if builder then
        return builder()
    end
    local cached = customCache[name]
    if not cached or os.clock() - cached.at > CUSTOM_TTL then
        local points, why = Patterns.loadCustom(name)
        if not points then
            Logger.warnEvery(600, ("Pattern %s cannot be used (%s): walking the Snake instead"):format(tostring(name), tostring(why)))
        end
        cached = { at = os.clock(), points = points or Builtin.Snake() }
        customCache[name] = cached
    end
    return cached.points
end

function Patterns.saveCustom(name, points)
    local okName = type(name) == "string" and string.match(name, "^[%w _%-]+$")
    if not okName then
        return false, "Invalid pattern name"
    end
    if Builtin[name] then
        return false, "Name is used by a built-in pattern"
    end
    local valid, err = validatePoints(points)
    if not valid then
        return false, err
    end
    local json = Util.jsonEncode({ points = points })
    customCache[name] = nil
    return FileSystem.write(customPath(name), json, false)
end

-- Import JSON text: { "name": "...", "points": [[x, z], ...] } or a bare list.
function Patterns.import(text, fallbackName)
    local decoded, err = Util.jsonDecode(text)
    if type(decoded) ~= "table" then
        return false, "Failed to import custom pattern (" .. tostring(err) .. ")"
    end
    local name = decoded.name or fallbackName
    if not name or name == "" then
        return false, "Pattern needs a name"
    end
    local points = decoded.points or decoded
    local ok, saveErr = Patterns.saveCustom(name, points)
    if not ok then
        return false, saveErr
    end
    return true, name
end

function Patterns.export(name)
    return Util.jsonEncode({ name = name, points = Patterns.get(name) })
end

function Patterns.deleteCustom(name)
    if Builtin[name] then
        return false, "Built-in patterns cannot be deleted"
    end
    customCache[name] = nil
    return FileSystem.delete(customPath(name))
end

return Patterns
