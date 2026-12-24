--[[
    Core/Env.lua
    Executor environment shim.

    Every executor exposes a slightly different set of global functions
    (request vs http_request, gethui, cloneref, file APIs ...). All executor
    specific access in ToT Hub goes through this module so a missing API is
    handled in exactly one place instead of crashing a feature.
]]

local Env = {}

-- Returns the first argument that is a function (used to pick between aliases).
local function firstFunction(...)
    for index = 1, select("#", ...) do
        local candidate = select(index, ...)
        if type(candidate) == "function" then
            return candidate
        end
    end
    return nil
end

-- Shared global table that survives between executions (used for the
-- duplicate-load guard and the public AtlasX handle).
function Env.globals()
    if type(getgenv) == "function" then
        local ok, result = pcall(getgenv)
        if ok and type(result) == "table" then
            return result
        end
    end
    return _G
end

-- HTTP request function: { Url, Method, Headers, Body } -> { StatusCode, Body }
Env.request = firstFunction(
    request,
    http_request,
    (type(syn) == "table" and syn.request) or nil,
    (type(http) == "table" and http.request) or nil,
    (type(fluxus) == "table" and fluxus.request) or nil
)

Env.setclipboard = firstFunction(setclipboard, toclipboard, (type(Clipboard) == "table" and Clipboard.set) or nil)
Env.queueOnTeleport = firstFunction(queue_on_teleport, (type(syn) == "table" and syn.queue_on_teleport) or nil)
Env.identifyExecutor = firstFunction(identifyexecutor, getexecutorname)
-- Fire a GUI button's click handlers directly (optional; Input.clickGui falls back to a mouse click).
Env.firesignal = firstFunction(firesignal)
Env.getconnections = firstFunction(getconnections, get_signal_cons)

-- File system (all optional).
Env.readfile = firstFunction(readfile)
Env.writefile = firstFunction(writefile)
Env.isfile = firstFunction(isfile)
Env.isfolder = firstFunction(isfolder)
Env.makefolder = firstFunction(makefolder)
Env.listfiles = firstFunction(listfiles)
Env.delfile = firstFunction(delfile)
Env.customAsset = firstFunction(getcustomasset, getsynasset) -- a file as a picture address

-- Frame rate limit of the client (optional).
Env.setfpscap = firstFunction(setfpscap, set_fps_cap)
Env.getfpscap = firstFunction(getfpscap, get_fps_cap)

function Env.hasFileSystem()
    return Env.readfile ~= nil and Env.writefile ~= nil and Env.isfile ~= nil
end

local getIdentity = firstFunction(getthreadidentity, getidentity, getthreadcontext)
local setIdentity = firstFunction(setthreadidentity, setidentity, setthreadcontext)
local full = nil
if getIdentity and setIdentity then
    local ok, level = pcall(getIdentity)
    full = ok and level or nil
end

-- The game's own code can leave the calling thread with fewer rights than the executor gave it
-- (seen on Delta: "lacking capability Plugin" for everything the window drew from that thread on).
-- This gives them back; it does nothing where the executor has no such functions.
function Env.restoreRights()
    if full and getIdentity() ~= full then
        pcall(setIdentity, full)
    end
end

-- pcall for the game's own functions and modules: the thread keeps its rights.
function Env.gameCall(fn, ...)
    local result = table.pack(pcall(fn, ...))
    Env.restoreRights()
    return table.unpack(result, 1, result.n)
end

-- Wraps a service/instance so the game cannot detect the reference (when supported).
function Env.cloneref(instance)
    if type(cloneref) == "function" then
        local ok, result = pcall(cloneref, instance)
        if ok and result then
            return result
        end
    end
    return instance
end

-- Best parent for the ToT Hub ScreenGui.
function Env.guiParent()
    if type(gethui) == "function" then
        local ok, result = pcall(gethui)
        if ok and result then
            return result
        end
    end
    local ok, coreGui = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok and coreGui then
        return coreGui
    end
    return game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui")
end

local ownGuis = {} -- every ScreenGui of ToT Hub

-- True for a ScreenGui of ToT Hub. They stand among the game's own when the executor offers no
-- hidden place for them.
function Env.isOwnGui(gui)
    return ownGuis[gui] == true
end

-- Protects a ScreenGui from game scripts (Synapse-style API, optional).
function Env.protectGui(gui)
    ownGuis[gui] = true
    if type(syn) == "table" and type(syn.protect_gui) == "function" then
        pcall(syn.protect_gui, gui)
    end
end

-- Removes every ScreenGui of ToT Hub, also those of a window that was only half made (unload).
function Env.removeGuis()
    for gui in pairs(ownGuis) do
        pcall(gui.Destroy, gui)
    end
    table.clear(ownGuis)
end

-- Name of the executor for logs / webhooks.
function Env.executorName()
    if Env.identifyExecutor then
        local ok, name = pcall(Env.identifyExecutor)
        if ok and name then
            return tostring(name)
        end
    end
    return "Unknown"
end

-- Performs an HTTP GET and returns (ok, bodyOrError).
function Env.httpGet(url)
    local ok, result = pcall(function()
        return game:HttpGet(url, true)
    end)
    if ok and type(result) == "string" then
        return true, result
    end

    if Env.request then
        local requestOk, response = pcall(Env.request, { Url = url, Method = "GET" })
        if requestOk and type(response) == "table" and response.Body then
            local status = tonumber(response.StatusCode) or 200
            if status >= 200 and status < 300 then
                return true, response.Body
            end
            return false, "HTTP " .. tostring(status)
        end
        return false, tostring(response)
    end

    return false, tostring(result)
end

return Env
