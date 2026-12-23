--[[
    Core/TaskManager.lua
    Named background tasks.

    Atlas kept every running worker in a named registry and used
    `tasks:Add(name, item)`, `tasks:Get(name)` and `tasks:Cancel(name)` to
    start/stop features (see the recovered sprout tracker, native template
    13454). ToT Hub keeps the same model so every feature can be switched
    off cleanly and everything is stopped on unload.

    An item can be a thread, an RBXScriptConnection, an Instance, a table
    with Disconnect/Destroy, or a cleanup function.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Logger = require("Core/Logger")

local TaskManager = {}
local registry = {} -- name -> { item = ..., token = {} }

local function release(item)
    local itemType = typeof(item)
    if itemType == "thread" then
        if item ~= coroutine.running() and coroutine.status(item) ~= "dead" then
            pcall(task.cancel, item)
        end
    elseif itemType == "RBXScriptConnection" then
        item:Disconnect()
    elseif itemType == "Instance" then
        item:Destroy()
    elseif itemType == "function" then
        item()
    elseif itemType == "table" then
        if type(item.Disconnect) == "function" then
            item:Disconnect()
        elseif type(item.Destroy) == "function" then
            item:Destroy()
        end
    end
end

-- Registers `item` under `name`, cancelling whatever was registered before.
function TaskManager:Add(name, item)
    self:Cancel(name)
    local entry = { item = item, token = {} }
    registry[name] = entry
    return entry.token
end

function TaskManager:Get(name)
    local entry = registry[name]
    return entry and entry.item or nil
end

function TaskManager:Has(name)
    return registry[name] ~= nil
end

-- True while the entry that produced `token` is still the registered one.
function TaskManager:IsCurrent(name, token)
    local entry = registry[name]
    return entry ~= nil and entry.token == token
end

function TaskManager:Cancel(name)
    local entry = registry[name]
    if not entry then
        return false
    end
    registry[name] = nil
    local ok, err = pcall(release, entry.item)
    if not ok then
        Logger.debug("Task cleanup failed for " .. tostring(name) .. ": " .. tostring(err))
    end
    return true
end

function TaskManager:CancelAll()
    local names = {}
    for name in pairs(registry) do
        table.insert(names, name)
    end
    for _, name in ipairs(names) do
        self:Cancel(name)
    end
end

-- Runs `fn` in a new thread registered under `name`. Errors are logged.
function TaskManager:Spawn(name, fn, ...)
    local args = table.pack(...)
    local thread = task.spawn(function()
        local ok, err = xpcall(function()
            fn(table.unpack(args, 1, args.n))
        end, debug.traceback)
        if not ok then
            Logger.error(("Task '%s' crashed: %s"):format(tostring(name), tostring(err)))
        end
        -- Remove itself from the registry when finished (only if still current).
        local entry = registry[name]
        if entry and entry.item == coroutine.running() then
            registry[name] = nil
        end
    end)
    if coroutine.status(thread) ~= "dead" then
        self:Add(name, thread)
    end
    return thread
end

-- Seconds to wait between loop steps. A failing or invalid interval falls
-- back to 1 second instead of ending the loop.
local function readInterval(name, interval)
    local delay = interval
    if type(interval) == "function" then
        local ok, result = pcall(interval)
        if not ok then
            Logger.error(("Loop '%s' interval error: %s"):format(tostring(name), tostring(result)))
            result = nil
        end
        delay = result
    end
    delay = tonumber(delay)
    if delay == nil or delay ~= delay then
        return 1
    end
    return math.max(delay, 0)
end

--[[
    Runs `step()` repeatedly until cancelled.
    `interval` is a number of seconds or a function returning one (read every
    loop so sliders take effect immediately). A step that errors is logged
    and the loop continues after the interval, so one bad tick never kills
    a feature. `step` may return false to stop the loop.
]]
function TaskManager:Loop(name, interval, step)
    local token
    local thread = task.spawn(function()
        task.wait() -- let Add() register the token first
        while token and self:IsCurrent(name, token) do
            Env.restoreRights()
            local ok, result = xpcall(step, debug.traceback)
            if not ok then
                Logger.error(("Loop '%s' error: %s"):format(tostring(name), tostring(result)))
            elseif result == false then
                break
            end
            task.wait(readInterval(name, interval))
        end
        if token and self:IsCurrent(name, token) then
            registry[name] = nil
        end
    end)
    token = self:Add(name, thread)
    return thread
end

function TaskManager:List()
    local names = {}
    for name in pairs(registry) do
        table.insert(names, name)
    end
    table.sort(names)
    return names
end

return TaskManager
