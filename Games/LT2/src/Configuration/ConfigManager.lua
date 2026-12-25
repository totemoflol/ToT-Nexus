--[[
    Configuration/ConfigManager.lua
    The settings: one flat list, saved in one file a moment after a change. Has the functions the shared window
    parts of the Bee Swarm script (Games/BSS/src/UI) ask for.

        Config.get(flag) / .set(flag, value) / .default(flag) / .onChanged(flag, fn) -> connection
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")

local HttpService = game:GetService("HttpService")
local SAVE_AFTER = 1 -- s

local DEFAULTS = {
    -- Ball Opener (Features/Opener.lua, Features/RangeView.lua)
    ["opener.enabled"] = false,
    ["opener.range"] = 9, -- studs round the character, across the ground (the domain is a circle)
    ["opener.showrange"] = true,
    ["opener.persecond"] = 250, -- sends a second at most, all gifts and boxes together (was opener.rate, 150, before 1.0.3)
    ["opener.boxes"] = true, -- also open the box a gift turns into (the ball comes out)
    ["opener.smart"] = true, -- Smart Pacing: one press at a time at the server's pace once it takes them one by one (Features/OpenPace.lua)
    ["opener.gifts"] = "White Gifts", -- or "All Gifts"
    ["opener.counter"] = true, -- the floating card with gifts a second and the totals while the opener runs (UI/OpenCounter.lua)
    ["bring.enabled"] = false, -- Bring Gifts: keep openable gifts within the game's reach (Features/Bring.lua)
    ["bring.keep"] = 8, -- openable gifts kept within reach
    ["bring.far"] = false, -- also fetch gifts beyond the hand-over range: the character is set beside the gift and back

    ["misc.antiafk"] = true,

    ["ui.autoupdate"] = true, -- start a new version from GitHub by itself (Loading/VersionWatch)
    ["ui.theme"] = "ToT",
    ["ui.animatedbg"] = true,
    ["ui.toggleicon"] = "ToT Hub",
    ["ui.scale"] = 100,
    ["ui.ministatus"] = true,
    ["ui.notifications"] = true,
    ["ui.togglekey"] = "RightShift",
    ["ui.lasttab"] = "Home",
    ["ui.folders"] = {},
    ["ui.windowplace"] = {},
    ["ui.buttonspot"] = {},
    ["ui.counterplace"] = {}, -- where the floating counter was dragged to: { x scale, x offset, y scale, y offset }
    ["ui.width"] = 0,
    ["ui.height"] = 0,
}

local Config = {}
local values, listeners = {}, {}
local pending = false

for flag, value in pairs(DEFAULTS) do
    values[flag] = type(value) == "table" and table.clone(value) or value
end

function Config.load()
    if not Env.hasFileSystem() then
        return
    end
    local ok, stored = pcall(function()
        return Env.isfile(Info.File) and HttpService:JSONDecode(Env.readfile(Info.File)) or {}
    end)
    if not ok or type(stored) ~= "table" then
        Logger.warn("The saved settings could not be read, starting with the defaults")
        return
    end
    for flag, value in pairs(stored) do
        if DEFAULTS[flag] ~= nil and type(value) == type(DEFAULTS[flag]) then
            values[flag] = value
        end
    end
end

function Config.save()
    pending = false
    if not Env.hasFileSystem() then
        return
    end
    local ok, problem = pcall(function()
        if Env.makefolder and not (Env.isfolder and Env.isfolder(Info.Folder)) then
            Env.makefolder(Info.Folder)
        end
        Env.writefile(Info.File, HttpService:JSONEncode(values))
    end)
    if not ok then
        Logger.warn("The settings could not be saved: " .. tostring(problem))
    end
end

function Config.get(flag)
    return values[flag]
end

function Config.default(flag)
    return DEFAULTS[flag]
end

function Config.set(flag, value)
    if values[flag] == value and type(value) ~= "table" then
        return
    end
    values[flag] = value
    for _, fn in ipairs(table.clone(listeners[flag] or {})) do
        local ok, problem = pcall(fn, value)
        if not ok then
            Logger.error(flag .. ": " .. tostring(problem))
        end
    end
    if not pending then
        pending = true
        task.delay(SAVE_AFTER, function()
            if pending then
                Config.save()
            end
        end)
    end
end

function Config.onChanged(flag, fn)
    local list = listeners[flag] or {}
    listeners[flag] = list
    table.insert(list, fn)
    return {
        Disconnect = function()
            local index = table.find(list, fn)
            if index then
                table.remove(list, index)
            end
        end,
    }
end

-- fn(value) now and on every change.
function Config.watch(flag, fn)
    fn(values[flag])
    return Config.onChanged(flag, fn)
end

-- Config.group("auto").run is Config.get("auto.run")
function Config.group(name)
    return setmetatable({}, {
        __index = function(_, key)
            return values[name .. "." .. key]
        end,
    })
end

-- Saves what is still waiting (when the script is closed).
function Config.shutdown()
    if pending then
        Config.save()
    end
end

return Config
