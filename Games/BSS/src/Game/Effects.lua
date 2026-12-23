--[[
    Game/Effects.lua
    One shared hook on the game's effect runner, LocalFX.ClientRun(name, data).
    Every visual effect the server asks the client to play passes through it
    (Precise targets, shots, bubbles, flames ...), so features both watch it
    (Game/PreciseTargets) and filter it (Anti Lag, Features/Misc/Performance).

        Effects.listen(key, fn)   fn(name, data) sees every effect; nil removes
        Effects.setFilter(fn)     fn(name) -> false hides the effect; nil = show all

    Listeners run before the filter, so a hidden effect is still seen. The
    hook is installed only while a listener or a filter exists, and removed
    again when the last one goes. Both callbacks are pcall'd: an error in a
    feature never breaks the game's effects.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local GameModules = require("Game/GameModules")

local Effects = {}

local listeners = {} -- key -> fn(name, data)
local filter = nil
local hookedFn = nil -- the ClientRun that is hooked
local original = nil
local failed = false

local function hasUsers()
    return filter ~= nil or next(listeners) ~= nil
end

local function onEffect(name, data, ...)
    for _, listener in pairs(listeners) do
        pcall(listener, name, data)
    end
    if filter then
        local ok, allowed = pcall(filter, name)
        if ok and not allowed then
            return nil
        end
    end
    return original(name, data, ...)
end

local function install()
    if hookedFn or failed then
        return
    end
    local module = GameModules.get("LocalFX")
    local clientRun = module and module.ClientRun
    if type(clientRun) ~= "function" or type(hookfunction) ~= "function" then
        failed = true
        Logger.warn("Effects: LocalFX.ClientRun cannot be hooked on this executor (Precise tracking and effect filters are off)")
        return
    end
    local wrap = type(newcclosure) == "function" and newcclosure or function(f)
        return f
    end
    local ok, previous = pcall(hookfunction, clientRun, wrap(onEffect))
    if ok then
        hookedFn, original = clientRun, previous
    else
        failed = true
        Logger.warn("Effects: could not hook LocalFX.ClientRun: " .. tostring(previous))
    end
end

local function uninstall()
    if not hookedFn then
        return
    end
    -- Put the saved original back (restorefunction would also drop hooks
    -- other scripts placed on the same function).
    local ok = pcall(hookfunction, hookedFn, original)
    if not ok and type(restorefunction) == "function" then
        pcall(restorefunction, hookedFn)
    end
    hookedFn, original = nil, nil
end

local function update()
    if hasUsers() then
        install()
    else
        uninstall()
    end
end

-- True while the hook is in place.
function Effects.active()
    return hookedFn ~= nil
end

function Effects.listen(key, fn)
    listeners[key] = fn
    update()
end

function Effects.setFilter(fn)
    filter = fn
    update()
end

-- Removes the hook whatever uses it (script unload).
function Effects.shutdown()
    listeners = {}
    filter = nil
    uninstall()
end

return Effects
