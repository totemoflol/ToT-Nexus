--[[
    Core/Util.lua
    Small pure helpers shared by every module.
]]

local HttpService = game:GetService("HttpService")

local Util = {}

-- Number abbreviation, ported from the Atlas helper (handler 258):
-- 1234 -> "1.23k", 5.5e9 -> "5.5B". Suffix table is Atlas's.
local SUFFIXES = { "k", "M", "B", "T", "Qd", "Qn", "Sx", "Sp", "O", "N" }

function Util.formatNumber(value)
    value = tonumber(value) or 0
    local rounded = math.round(value)
    if rounded == 0 then
        return "0"
    end

    local negative = rounded < 0
    local magnitude = math.abs(rounded)
    if magnitude < 1000 then
        return (negative and "-" or "") .. tostring(magnitude)
    end

    -- Divide while the value is at least 1000 (999.5k stays "999.5k" instead
    -- of becoming "0.99M"), but stop at the largest known suffix.
    local index = 0
    while magnitude >= 1000 and index < #SUFFIXES do
        index += 1
        magnitude /= 1000
    end
    return (negative and "-" or "") .. tostring(math.floor(magnitude * 100) / 100) .. SUFFIXES[index]
end

-- "1.5b" -> 1.5e9, "500 M" -> 5e8, "12000" -> 12000; nil for anything else.
function Util.parseNumber(text)
    local number, suffix = string.match(string.lower(tostring(text)), "^%s*([%d%.,]+)%s*(%a*)%s*$")
    number = number and tonumber((string.gsub(number, ",", "")))
    if not number then
        return nil
    elseif suffix == "" then
        return number
    end
    for index, known in ipairs(SUFFIXES) do
        if string.lower(known) == suffix then
            return number * 1000 ^ index
        end
    end
    return nil
end

-- 3725 -> "1h 2m 5s"
function Util.formatDuration(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local hours = seconds // 3600
    local minutes = (seconds % 3600) // 60
    local secs = seconds % 60
    if hours > 0 then
        return ("%dh %dm %ds"):format(hours, minutes, secs)
    elseif minutes > 0 then
        return ("%dm %ds"):format(minutes, secs)
    end
    return ("%ds"):format(secs)
end

function Util.deepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for key, item in pairs(value) do
        copy[Util.deepCopy(key)] = Util.deepCopy(item)
    end
    return copy
end

-- Returns a copy of `defaults` with every value from `overrides` applied on
-- top. Tables are merged recursively, except arrays which are replaced.
-- A value is only taken from `overrides` when its type matches the default
-- (protects against corrupted configs), unless the default is nil.
local function isArray(value)
    if type(value) ~= "table" then
        return false
    end
    local count = 0
    for _ in pairs(value) do
        count += 1
    end
    return count == #value
end

-- A "set" is a table whose values are all booleans ({ ["Rose Field"] = true }).
-- Sets and arrays are replaced as a whole, never merged key by key, so an
-- option removed by the user does not come back from the defaults.
local function isSet(value)
    if type(value) ~= "table" then
        return false
    end
    for _, item in pairs(value) do
        if type(item) ~= "boolean" then
            return false
        end
    end
    return true
end

function Util.merge(defaults, overrides, depth)
    depth = depth or 0
    local result = Util.deepCopy(defaults)
    if type(overrides) ~= "table" then
        return result
    end
    for key, value in pairs(overrides) do
        local default = result[key]
        if type(default) == "table" and type(value) == "table" and not isArray(default) and (depth == 0 or not isSet(default)) then
            -- depth 0 = categories (always merged); deeper sets are replaced.
            result[key] = Util.merge(default, value, depth + 1)
        elseif default == nil or type(default) == type(value) then
            result[key] = Util.deepCopy(value)
        end
    end
    return result
end

-- "autofarm.field1" -> { "autofarm", "field1" }
-- "a.b.c" -> { "a", "b", "c" }. The result is cached per path and shared:
-- callers must not change it (Config.get runs thousands of times a second
-- while farming; a fresh table each time was a steady stream of garbage).
local splitCache = {}

function Util.splitPath(path)
    local parts = splitCache[path]
    if not parts then
        local list = {}
        for part in string.gmatch(path, "[^%.]+") do
            table.insert(list, part)
        end
        parts = table.freeze(list)
        splitCache[path] = parts
    end
    return parts
end

function Util.getPath(root, path)
    local node = root
    for _, part in ipairs(Util.splitPath(path)) do
        if type(node) ~= "table" then
            return nil
        end
        node = node[part]
    end
    return node
end

function Util.setPath(root, path, value)
    local parts = Util.splitPath(path)
    local node = root
    for index = 1, #parts - 1 do
        local part = parts[index]
        if type(node[part]) ~= "table" then
            node[part] = {}
        end
        node = node[part]
    end
    node[parts[#parts]] = value
end

function Util.jsonEncode(value)
    local ok, result = pcall(HttpService.JSONEncode, HttpService, value)
    if ok then
        return result
    end
    return nil, tostring(result)
end

function Util.jsonDecode(text)
    if type(text) ~= "string" or text == "" then
        return nil, "empty"
    end
    local ok, result = pcall(HttpService.JSONDecode, HttpService, text)
    if ok then
        return result
    end
    return nil, tostring(result)
end

function Util.valuesEqual(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then
        return a == b
    end
    for key, value in pairs(a) do
        if not Util.valuesEqual(value, b[key]) then
            return false
        end
    end
    for key in pairs(b) do
        if a[key] == nil then
            return false
        end
    end
    return true
end

-- Set-like tables ({ ["Sunflower Field"] = true }) <-> arrays.
function Util.setToList(set)
    local list = {}
    if type(set) == "table" then
        for key, enabled in pairs(set) do
            if enabled == true then
                table.insert(list, key)
            end
        end
    end
    table.sort(list)
    return list
end

function Util.listToSet(list)
    local set = {}
    for _, key in ipairs(list or {}) do
        set[key] = true
    end
    return set
end

function Util.countSet(set)
    local count = 0
    if type(set) == "table" then
        for _, enabled in pairs(set) do
            if enabled == true then
                count += 1
            end
        end
    end
    return count
end

-- "None", the chosen names (up to `names` of them) or "5 selected".
function Util.summarizeSet(set, names)
    local list = Util.setToList(set)
    if #list == 0 then
        return "None"
    elseif #list <= names then
        return table.concat(list, ", ")
    end
    return #list .. " selected"
end

function Util.trim(text)
    return (tostring(text):gsub("^%s+", ""):gsub("%s+$", ""))
end

function Util.clamp(value, minimum, maximum)
    return math.clamp(tonumber(value) or minimum, minimum, maximum)
end

-- Removes digits and spaces from a monster name: "Vicious Bee (Lvl 7)" -> level 7.
function Util.parseLevel(name)
    local level = string.match(tostring(name), "[Ll]vl%.?%s*(%d+)")
    return tonumber(level)
end

-- Waits until `predicate()` is true or `timeout` seconds pass. Returns the result.
Util.clock = os.clock -- what waits are measured with (Core/Pace puts its own here)

function Util.waitFor(predicate, timeout, step)
    local deadline = Util.clock() + (timeout or 5)
    while Util.clock() < deadline do
        local ok, result = pcall(predicate)
        if ok and result then
            return result
        end
        task.wait(step or 0.1)
    end
    return nil
end

--[[
    A table for notes about Instances: `map[part] = value`. A weak-key table
    does not work for that: the game hands scripts a new wrapper for an
    Instance nothing holds on to, so the entry vanishes while the Instance is
    still there. This one keeps every entry and drops those of destroyed
    instances now and then (when it has doubled since the last look). An
    Instance without a parent is dropped at the second look only: it may just
    have been made and not be placed yet.
]]
local SWEEP_MIN = 64

function Util.instanceMap()
    local count, sweepAt = 0, SWEEP_MIN
    local orphans = {}
    return setmetatable({}, {
        __newindex = function(map, instance, value) -- a new key only
            rawset(map, instance, value)
            count += 1
            if count < sweepAt then
                return
            end
            count = 0
            local seen = {}
            for key in pairs(map) do
                if key.Parent == nil and orphans[key] then
                    map[key] = nil
                else
                    if key.Parent == nil then
                        seen[key] = true
                    end
                    count += 1
                end
            end
            orphans = seen
            sweepAt = math.max(count * 2, SWEEP_MIN)
        end,
    })
end

return Util
