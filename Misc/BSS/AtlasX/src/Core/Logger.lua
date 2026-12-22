--[[
    Core/Logger.lua
    Central log. Every message goes to the developer console (print/warn) and
    to any subscribed sink (the Console tab subscribes on load).

    Levels follow the Atlas console tags: Info, Warn, Error, Debug, plus
    Success for completed actions.
]]

local Logger = {}

local MAX_HISTORY = 300
local history = {}
local sinks = {}

-- The last `count` log entries as "time [Level] message" lines.
function Logger.recent(count)
    local lines = {}
    for index = math.max(1, #history - count + 1), #history do
        local entry = history[index]
        table.insert(lines, ("%s [%s] %s"):format(entry.time, entry.level, entry.message:sub(1, 160)))
    end
    return lines
end

Logger.debugEnabled = false
Logger.prefix = "[Atlas X]"

-- Atlas console colours (recovered console handlers: Error red, Warn yellow,
-- Debug/Info white); Success is new in Atlas X.
-- Console colours. Info, Debug, Warn and Error are Atlas's console colours
-- (Color3.new(1, 1, 1), (1, 0.902, 0.118), (1, 0, 0)); Success is Atlas X's.
Logger.Colors = {
    Info = Color3.fromRGB(255, 255, 255),
    Success = Color3.fromRGB(110, 220, 130),
    Warn = Color3.fromRGB(255, 230, 30),
    Error = Color3.fromRGB(255, 0, 0),
    Debug = Color3.fromRGB(255, 255, 255),
}

local function timestamp()
    local ok, result = pcall(os.date, "%H:%M:%S")
    return ok and result or string.format("%.1f", os.clock())
end

local function emit(level, message)
    if level == "Debug" and not Logger.debugEnabled then
        return
    end

    local entry = {
        level = level,
        message = tostring(message),
        time = timestamp(),
    }

    table.insert(history, entry)
    if #history > MAX_HISTORY then
        table.remove(history, 1)
    end

    local line = ("%s [%s] %s"):format(Logger.prefix, level, entry.message)
    if level == "Warn" or level == "Error" then
        warn(line)
    else
        print(line)
    end

    for _, sink in ipairs(sinks) do
        pcall(sink, entry)
    end
end

function Logger.info(message)
    emit("Info", message)
end

function Logger.success(message)
    emit("Success", message)
end

function Logger.warn(message)
    emit("Warn", message)
end

function Logger.error(message)
    emit("Error", message)
end

function Logger.debug(message)
    emit("Debug", message)
end

-- A warning for something that is tried again and again: the same text at most every `seconds`.
local lastSaid = {} -- message -> os.clock()

function Logger.warnEvery(seconds, message)
    local now = os.clock()
    if not lastSaid[message] or now - lastSaid[message] >= seconds then
        lastSaid[message] = now
        emit("Warn", message)
    end
end

-- Subscribes a function(entry) to new log entries. Returns an unsubscribe function.
function Logger.subscribe(sink)
    table.insert(sinks, sink)
    return function()
        local index = table.find(sinks, sink)
        if index then
            table.remove(sinks, index)
        end
    end
end

function Logger.history()
    return history
end

local clearListeners = {}

function Logger.clear()
    table.clear(history)
    for _, listener in ipairs(table.clone(clearListeners)) do
        pcall(listener)
    end
end

-- fn() runs when the log is emptied. Returns a function that removes it.
function Logger.onClear(fn)
    table.insert(clearListeners, fn)
    return function()
        local index = table.find(clearListeners, fn)
        if index then
            table.remove(clearListeners, index)
        end
    end
end

return Logger
