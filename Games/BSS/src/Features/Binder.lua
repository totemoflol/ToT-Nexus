--[[
    Features/Binder.lua
    Starts and stops background features from their settings.

        Binder.toggle("items.autouse", start, stop)

    `start()` runs when the setting becomes true (and at load if it is
    already true); `stop()` runs when it becomes false, and as `stop(true)`
    on unload (the setting itself is still on then). Because
    this listens to the config (not the UI), loading a config starts/stops
    features exactly like the switches do.

    Stop Everything (Runner.setPaused) stops every automation feature too and
    starts the enabled ones again when it is turned off; settings stay as
    they are. Pass { automation = false } for things that should keep running
    while paused (anti-AFK, auto rejoin, the webhook, performance options).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")

local Binder = {}

local stops = {}
local pausable = {}

local function safe(label, fn)
    local ok, err = pcall(fn)
    if not ok then
        Logger.error(label .. ": " .. tostring(err))
    end
end

function Binder.toggle(flag, start, stop, options)
    options = options or {}
    local automation = options.automation ~= false
    local active = false

    local function update(value)
        local wanted = value == true and not (automation and Runner.isPaused())
        if wanted and not active then
            active = true
            safe("start " .. flag, start)
        elseif not wanted and active then
            active = false
            if stop then
                safe("stop " .. flag, stop)
            end
        end
    end

    Config.onChanged(flag, update)
    update(Config.get(flag))
    if automation then
        table.insert(pausable, function()
            update(Config.get(flag))
        end)
    end

    table.insert(stops, function()
        if active and stop then
            active = false
            safe("stop " .. flag, function()
                stop(true)
            end)
        end
    end)
end

Runner.onPause(function()
    for _, refresh in ipairs(pausable) do
        refresh()
    end
end)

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
    table.clear(pausable)
end

return Binder
