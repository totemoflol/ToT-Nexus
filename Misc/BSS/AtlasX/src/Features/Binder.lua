--[[
    Features/Binder.lua
    Starts and stops background features from their settings.

        Binder.toggle("items.autouse", start, stop)

    `start()` runs when the setting becomes true (and at load if it is
    already true); `stop()` runs when it becomes false and on unload. Because
    this listens to the config (not the UI), loading a profile or pressing
    Stop Everything starts/stops features exactly like the switches do.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")

local Binder = {}

local stops = {}

local function safe(label, fn)
    local ok, err = pcall(fn)
    if not ok then
        Logger.error(label .. ": " .. tostring(err))
    end
end

function Binder.toggle(flag, start, stop, options)
    options = options or {}
    if options.automation ~= false then
        Runner.registerAutomationFlag(flag)
    end
    local active = false

    local function update(value)
        if value == true and not active then
            active = true
            safe("start " .. flag, start)
        elseif value ~= true and active then
            active = false
            if stop then
                safe("stop " .. flag, stop)
            end
        end
    end

    Config.onChanged(flag, update)
    update(Config.get(flag))

    table.insert(stops, function()
        if active and stop then
            active = false
            safe("stop " .. flag, stop)
        end
    end)
end

-- Runs `apply(value)` now and whenever the setting changes (non-boolean settings).
function Binder.watch(flag, apply)
    Config.onChanged(flag, function(value)
        safe("apply " .. flag, function()
            apply(value)
        end)
    end)
    safe("apply " .. flag, function()
        apply(Config.get(flag))
    end)
end

-- Called on unload.
function Binder.stopAll()
    for _, stop in ipairs(stops) do
        stop()
    end
    table.clear(stops)
end

return Binder
