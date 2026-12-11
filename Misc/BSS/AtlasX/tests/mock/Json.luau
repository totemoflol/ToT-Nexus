--[[
    tests/mock/Json.luau
    Minimal JSON encode/decode standing in for HttpService in the tests.
    Arrays: tables with keys 1..n (an empty table encodes as []), like Roblox.
]]

local Json = {}

local function isArray(value)
    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" then
            return false
        end
        count += 1
    end
    for index = 1, count do
        if value[index] == nil then
            return false
        end
    end
    return true
end

local escapes = { ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function encodeString(text)
    return '"' .. string.gsub(text, '[%c"\\]', function(char)
        return escapes[char] or string.format("\\u%04x", string.byte(char))
    end) .. '"'
end

function Json.encode(value)
    local kind = type(value)
    if kind == "nil" then
        return "null"
    elseif kind == "boolean" then
        return tostring(value)
    elseif kind == "number" then
        if value ~= value or value == math.huge or value == -math.huge then
            error("cannot encode non-finite number")
        end
        if value == math.floor(value) and math.abs(value) < 1e15 then
            return string.format("%d", value)
        end
        return string.format("%.14g", value)
    elseif kind == "string" then
        return encodeString(value)
    elseif kind == "table" then
        local parts = {}
        if isArray(value) then
            for _, item in ipairs(value) do
                table.insert(parts, Json.encode(item))
            end
            return "[" .. table.concat(parts, ",") .. "]"
        end
        local keys = {}
        for key in pairs(value) do
            if type(key) ~= "string" then
                error("cannot encode table with mixed keys")
            end
            table.insert(keys, key)
        end
        table.sort(keys)
        for _, key in ipairs(keys) do
            table.insert(parts, encodeString(key) .. ":" .. Json.encode(value[key]))
        end
        return "{" .. table.concat(parts, ",") .. "}"
    end
    error("cannot encode " .. kind)
end

function Json.decode(text)
    local position = 1

    local function fail(message)
        error(("JSON decode error at %d: %s"):format(position, message), 0)
    end

    local function skip()
        position = string.find(text, "[^%s]", position) or (#text + 1)
    end

    local parseValue

    local function parseString()
        position += 1
        local parts = {}
        while true do
            local char = string.sub(text, position, position)
            if char == "" then
                fail("unterminated string")
            elseif char == '"' then
                position += 1
                return table.concat(parts)
            elseif char == "\\" then
                local nextChar = string.sub(text, position + 1, position + 1)
                local map = { b = "\b", f = "\f", n = "\n", r = "\r", t = "\t", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
                if map[nextChar] then
                    table.insert(parts, map[nextChar])
                    position += 2
                elseif nextChar == "u" then
                    local hex = string.sub(text, position + 2, position + 5)
                    table.insert(parts, utf8.char(tonumber(hex, 16) or 63))
                    position += 6
                else
                    fail("bad escape")
                end
            else
                table.insert(parts, char)
                position += 1
            end
        end
    end

    function parseValue()
        skip()
        local char = string.sub(text, position, position)
        if char == "{" then
            position += 1
            local result = {}
            skip()
            if string.sub(text, position, position) == "}" then
                position += 1
                return result
            end
            while true do
                skip()
                if string.sub(text, position, position) ~= '"' then
                    fail("expected key")
                end
                local key = parseString()
                skip()
                if string.sub(text, position, position) ~= ":" then
                    fail("expected ':'")
                end
                position += 1
                result[key] = parseValue()
                skip()
                local separator = string.sub(text, position, position)
                position += 1
                if separator == "}" then
                    return result
                elseif separator ~= "," then
                    fail("expected ',' or '}'")
                end
            end
        elseif char == "[" then
            position += 1
            local result = {}
            skip()
            if string.sub(text, position, position) == "]" then
                position += 1
                return result
            end
            while true do
                table.insert(result, parseValue())
                skip()
                local separator = string.sub(text, position, position)
                position += 1
                if separator == "]" then
                    return result
                elseif separator ~= "," then
                    fail("expected ',' or ']'")
                end
            end
        elseif char == '"' then
            return parseString()
        elseif string.sub(text, position, position + 3) == "true" then
            position += 4
            return true
        elseif string.sub(text, position, position + 4) == "false" then
            position += 5
            return false
        elseif string.sub(text, position, position + 3) == "null" then
            position += 4
            return nil
        else
            local numberText = string.match(text, "^-?%d+%.?%d*[eE]?[-+]?%d*", position)
            if not numberText or numberText == "" then
                fail("unexpected character '" .. char .. "'")
            end
            position += #numberText
            return tonumber(numberText)
        end
    end

    local result = parseValue()
    skip()
    if position <= #text then
        fail("trailing characters")
    end
    return result
end

return Json
