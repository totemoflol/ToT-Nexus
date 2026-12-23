--[[
    Features/Farming/NatroPatterns.lua
    Turns a Natro Macro pattern (AutoHotkey text) into an ToT Hub pattern.

    Natro patterns hold down movement keys and walk a number of tiles:
        loop reps {
            send "{" TCFBKey " down}"
            Walk(11 * size)
            send "{" TCFBKey " up}{" TCLRKey " down}"
            nm_Walk(2, FwdKey, LeftKey)
        }
    The file is read, never run: loops, key presses, Walk calls and plain number sums are
    followed, the path is drawn on a grid and scaled into the field. One repetition is kept
    (Autofarm repeats the pattern itself). Anything else in the file is passed over.
    Natro starts in a field corner; "towards the centre" is taken as forward / right.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")
local FileSystem = require("Core/FileSystem")
local Patterns = require("Features/Farming/Patterns")

local NatroPatterns = {}

NatroPatterns.FOLDER = Info.MainFolder .. "/patterns/natro"

local MAX_POINTS = 400
local MAX_STEPS = 20000

local KEYS = { -- key name -> x, z (z -1 = the top of the field)
    fwdkey = { 0, -1 }, backkey = { 0, 1 }, leftkey = { -1, 0 }, rightkey = { 1, 0 },
    tcfbkey = { 0, -1 }, afcfbkey = { 0, 1 }, tclrkey = { 1, 0 }, afclrkey = { -1, 0 },
    w = { 0, -1 }, s = { 0, 1 }, a = { -1, 0 }, d = { 1, 0 },
}

-- A number sum with variables: "11 * size + (A_Index - 1) / 2". Nil when it is anything else.
function NatroPatterns.sum(text: string, variables)
    local at = 1
    local expression

    local function peek()
        at = text:find("%S", at) or #text + 1
        return text:sub(at, at)
    end

    local function value()
        local char = peek()
        if char == "(" then
            at += 1
            local inner = expression()
            if inner == nil or peek() ~= ")" then
                return nil
            end
            at += 1
            return inner
        elseif char == "-" or char == "+" then
            at += 1
            local inner = value()
            return inner and (char == "-" and -inner or inner)
        end
        local number = text:match("^%d*%.?%d+", at) or text:match("^%d+", at)
        if number then
            at += #number
            return tonumber(number)
        end
        local name = text:match("^[%a_][%w_]*", at)
        if name then
            at += #name
            return variables[name:lower()]
        end
        return nil
    end

    local function product()
        local left = value()
        while left do
            local char = peek()
            if char ~= "*" and char ~= "/" then
                return left
            end
            at += 1
            local right = value()
            if right == nil or (char == "/" and right == 0) then
                return nil
            end
            left = char == "*" and left * right or left / right
        end
        return nil
    end

    expression = function()
        local left = product()
        while left do
            local char = peek()
            if char ~= "+" and char ~= "-" then
                return left
            end
            at += 1
            local right = product()
            if right == nil then
                return nil
            end
            left = char == "+" and left + right or left - right
        end
        return nil
    end

    local result = expression()
    return peek() == "" and result or nil
end

-- The lines without comments, each brace on its own.
local function linesOf(text)
    local lines = {}
    text = text:gsub("/%*.-%*/", "")
    for line in (text .. "\n"):gmatch("(.-)\r?\n") do
        line = line:gsub("^%s*;.*$", ""):gsub("%s;.*$", "")
        line = line:match("^%s*(.-)%s*$")
        local opens = line:match("^(.-)%s*{$")
        if line:sub(1, 1) == "}" then
            table.insert(lines, "}")
            line = line:sub(2):match("^%s*(.-)%s*$")
            opens = line:match("^(.-)%s*{$")
        end
        if opens then
            if opens ~= "" then
                table.insert(lines, opens)
            end
            table.insert(lines, "{")
        elseif line ~= "" then
            table.insert(lines, line)
        end
    end
    return lines
end

-- Returns points ({ { x, z } ... } in -1..1), or nil and why.
function NatroPatterns.parse(text)
    local lines = linesOf(text)
    local variables = { size = 1, reps = 1, width = 1, facingcorner = 0, a_index = 1 }
    local held = {}
    local x, z = 0, 0
    local path = { { 0, 0 } }
    local steps = 0

    local function walk(distance, keys)
        local dx, dz = 0, 0
        for key in pairs(keys) do
            dx += KEYS[key][1]
            dz += KEYS[key][2]
        end
        if distance and distance > 0 and (dx ~= 0 or dz ~= 0) and #path < MAX_POINTS then
            local length = math.sqrt(dx * dx + dz * dz)
            x += dx / length * distance
            z += dz / length * distance
            table.insert(path, { x, z })
        end
    end

    -- the names and quotes of both AutoHotkey versions: {%FwdKey% down}  "{" FwdKey " down}"
    local function send(line)
        local plain = line:gsub('[%%"]', " ")
        for key, state in plain:gmatch("{%s*([%a_][%w_]*)%s+(%a+)%s*}") do
            key, state = key:lower(), state:lower()
            if KEYS[key] and (state == "down" or state == "up") then
                held[key] = state == "down" or nil
            end
        end
    end

    local function blockEnd(from)
        local depth = 0
        for index = from, #lines do
            if lines[index] == "{" then
                depth += 1
            elseif lines[index] == "}" then
                depth -= 1
                if depth <= 0 then
                    return index
                end
            end
        end
        return #lines
    end

    local function run(from, to)
        local index = from
        while index <= to do
            steps += 1
            if steps > MAX_STEPS then
                return
            end
            local line = lines[index]
            local lower = line:lower()
            local loop = lower:match("^loop[%s,(]*(.-)%)?$")
            local name, sum = lower:match("^([%a_][%w_]*)%s*:=%s*(.+)$")
            if loop and lines[index + 1] == "{" then
                local last = blockEnd(index + 1)
                local count = NatroPatterns.sum((loop:gsub("%%", "")), variables) or 1
                local outer = variables.a_index
                for round = 1, math.clamp(math.floor(count), 0, 100) do
                    variables.a_index = round
                    run(index + 2, last - 1)
                end
                variables.a_index = outer
                index = last
            elseif lower:find("^send") then
                send(line)
            elseif lower:find("^n?m?_?walk%s*%(") then
                local inside = lower:match("%((.*)%)") or ""
                local distance, rest = inside, ""
                local depth = 0
                for at = 1, #inside do -- the first comma outside brackets
                    local char = inside:sub(at, at)
                    depth += char == "(" and 1 or char == ")" and -1 or 0
                    if char == "," and depth == 0 then
                        distance, rest = inside:sub(1, at - 1), inside:sub(at + 1)
                        break
                    end
                end
                local keys = {}
                for key in rest:gmatch("[%a_][%w_]*") do
                    if KEYS[key] then
                        keys[key] = true
                    end
                end
                walk(NatroPatterns.sum(distance, variables), next(keys) and keys or held)
            elseif name and variables then
                variables[name] = NatroPatterns.sum(sum, variables) or variables[name]
            end
            index += 1
        end
    end
    run(1, #lines)

    if #path < 3 then
        return nil, "no walking was found in it"
    end
    local lowX, highX, lowZ, highZ = math.huge, -math.huge, math.huge, -math.huge
    for _, point in ipairs(path) do
        lowX, highX = math.min(lowX, point[1]), math.max(highX, point[1])
        lowZ, highZ = math.min(lowZ, point[2]), math.max(highZ, point[2])
    end
    local half = math.max(highX - lowX, highZ - lowZ) / 2
    local points = {}
    for _, point in ipairs(path) do
        table.insert(points, {
            math.floor((point[1] - (lowX + highX) / 2) / half * 1000 + 0.5) / 1000,
            math.floor((point[2] - (lowZ + highZ) / 2) / half * 1000 + 0.5) / 1000,
        })
    end
    return points
end

-- Loads every .ahk / .txt file of FOLDER. Returns the names loaded and the problems.
function NatroPatterns.loadFolder()
    local ok, why = FileSystem.ensureFolder(NatroPatterns.FOLDER)
    if not ok then
        return {}, { tostring(why) }
    end
    local loaded, problems = {}, {}
    for _, extension in ipairs({ ".ahk", ".txt" }) do
        for _, file in ipairs(FileSystem.list(NatroPatterns.FOLDER, extension)) do
            local name = file:sub(1, -#extension - 1):gsub("[^%w _%-]", " ")
            local read, text = FileSystem.read(NatroPatterns.FOLDER .. "/" .. file)
            local points, problem
            if read then
                points, problem = NatroPatterns.parse(text)
            else
                problem = tostring(text)
            end
            local saved, saveProblem
            if points then
                saved, saveProblem = Patterns.saveCustom(Patterns.Builtin[name] and name .. " Natro" or name, points)
            end
            if saved then
                table.insert(loaded, name)
            else
                table.insert(problems, name .. ": " .. tostring(problem or saveProblem))
            end
        end
    end
    return loaded, problems
end

return NatroPatterns
