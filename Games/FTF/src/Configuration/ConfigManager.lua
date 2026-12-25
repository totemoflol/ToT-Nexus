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
    -- ESP (Features/Esp.lua)
    ["esp.computers"] = true,
    ["esp.hacked"] = true, -- also computers that are done
    ["esp.survivors"] = true,
    ["esp.beast"] = true,
    ["esp.pods"] = true,
    ["esp.exits"] = true,
    ["esp.labels"] = true,
    ["esp.distance"] = true,
    ["esp.fill"] = 70, -- % see-through of the coloured fill
    ["esp.range"] = 0, -- studs, 0 = everywhere
    ["esp.tracers"] = false,
    ["esp.tracerfrom"] = "Bottom", -- or "Centre"

    -- Survivor (Features/SkillCheck.lua, Features/Autofarm.lua, Features/Movement.lua)
    ["skill.enabled"] = false,
    ["skill.aim"] = 50, -- % into the window where E is pressed
    ["farm.enabled"] = false,
    ["farm.mode"] = "Normal", -- "Normal" walks (pathfinding), "Blatant" tweens through walls
    ["farm.escape"] = true,
    ["farm.avoid"] = true,
    ["farm.tweenspeed"] = 24, -- studs a second, Blatant (30 until 2026-12-25: "slightly slower", owner)
    ["farm.antislow"] = true,
    ["farm.hiderange"] = 40, -- studs: Blatant hides when the beast is this close, comes out at 10 more
    ["farm.key"] = "None", -- a key that switches the Autofarm on and off
    ["farm.delay"] = 10, -- s at a safe spot before each computer (owner: 5-20 s; 10 to start with, to be tested)
    ["farm.beast"] = true, -- the Autofarm also plays the beast (chase, tie up, freeze)
    ["move.walkspeed"] = false,
    ["move.speed"] = 20,

    -- Alerts and world (Features/Alerts.lua, Features/Lighting.lua, Features/AntiAfk.lua)
    ["alert.beast"] = true,
    ["alert.range"] = 60, -- studs
    ["world.fullbright"] = false,
    ["misc.antiafk"] = true,

    ["ui.autoupdate"] = true, -- no longer read: auto update is always on (owner, 2026-12-25); kept so old files stay valid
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
