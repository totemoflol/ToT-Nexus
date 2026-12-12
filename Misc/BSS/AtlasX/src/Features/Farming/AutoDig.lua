--[[
    Features/Farming/AutoDig.lua
    Farming > Auto Dig: swings the equipped collector (scythe, rake, ...)
    the whole time the switch is on, like Atlas's "autodig" task
    (original.lua.txt, the function that starts u1:Add("autodig", ...)).

    Atlas calls the game's own click handler,
    require(ReplicatedStorage.Collectors.LocalCollect).Run, every 0.1 s
    unless Stop Everything is on or Face Refresh asks it to wait
    (runtimeFlags.stop / stopdig). Run plays the collector's swing and
    fires Events.ToolCollect itself, so the game handles the collector's
    own cooldown and effects. If that module cannot be loaded, the
    ToolCollect remote is fired directly.

    BSS collectors are accessories, not Tools, so Tool:Activate() does
    nothing here.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local FarmState = require("Features/Farming/FarmState")
local Remotes = require("Game/Remotes")
local GameModules = require("Game/GameModules")

local AutoDig = {}

local TASK = "autodig"
local INTERVAL = 0.1 -- [Atlas] seconds between swings

local localCollect = nil -- cached LocalCollect.Run, false when unavailable

local function getLocalCollect()
    if localCollect == nil then
        local module = GameModules.get("Collectors/LocalCollect")
        local run = module and module.Run
        if type(run) == "function" then
            localCollect = run
        else
            localCollect = false
            Logger.warn("Auto Dig: the game's LocalCollect was not found, firing ToolCollect instead")
        end
    end
    return localCollect or nil
end

local function swing()
    local run = getLocalCollect()
    if run then
        local ok = pcall(run)
        if ok then
            return
        end
    end
    Remotes.event("ToolCollect")
end

local function start()
    if TaskManager:Has(TASK) then
        return
    end
    TaskManager:Loop(TASK, INTERVAL, function()
        if not FarmState.stopDig then
            swing()
        end
    end)
end

local function stop()
    TaskManager:Cancel(TASK)
end

function AutoDig.init()
    -- Binder also stops it during Stop Everything and starts it again after.
    Binder.toggle("autofarm.autodig", start, stop)
end

return AutoDig
