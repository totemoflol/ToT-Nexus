--[[
    Features/Misc/NavWarmup.lua
    Plans the trips Walk makes most often a little after start-up, so the
    first real trip finds the map already evaluated.

    Game/WalkPath.lua keeps every cell it has evaluated (the map is static),
    so planning hive -> field and field -> hive once fills the memo for the
    whole corridor and the replans that start from other spots nearby are
    nearly free. This runs only while Walk Pathfinding is on and Movement is
    Walk, does nothing but read the map (no character movement), is sliced
    like any plan (a few ms per frame), and can be cancelled: unloading Atlas X
    or changing the fields restarts it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Fields = require("Game/Fields")
local Player = require("Game/Player")
local WalkPath = require("Game/WalkPath")

local NavWarmup = {}

local START_DELAY = 25 -- seconds after load before the first warm-up
local RESTART_DELAY = 6 -- seconds after a relevant setting changes
local TASK = "navwarmup"

local function fieldList()
    local list = {}
    for _, flag in ipairs({ "autofarm.field1", "autofarm.field2", "autofarm.field3" }) do
        local name = Config.get(flag)
        if type(name) == "string" and name ~= "None" and Fields.zone(name) then
            table.insert(list, name)
        end
    end
    return list
end

local function warm()
    if Config.get("vars.walkavoid") == false or Config.get("vars.movement") ~= "Walk" then
        return
    end
    local hive = Player.hivePosition()
    if not hive then
        return
    end
    local started = os.clock()
    local planned, failed = 0, 0
    local function yield()
        task.wait()
        return true
    end
    for _, name in ipairs(fieldList()) do
        local center = Fields.center(name)
        if center then
            local goal = center + Vector3.new(0, 3, 0)
            local from = hive + Vector3.new(0, 3, 0)
            for _, pair in ipairs({ { from, goal }, { goal, from } }) do
                local ok, steps = pcall(WalkPath.plan, pair[1], pair[2], { yield = yield })
                if ok and steps then
                    planned += 1
                else
                    failed += 1
                end
            end
        end
    end
    if planned + failed > 0 then
        Logger.debug(("Walk warm-up: %d trips planned, %d without a path, %.1f s"):format(planned, failed, os.clock() - started))
    end
end

local function schedule(delay)
    TaskManager:Cancel(TASK)
    TaskManager:Add(TASK, task.delay(delay, function()
        local ok, err = pcall(warm)
        if not ok then
            Logger.warn("Walk warm-up failed: " .. tostring(err))
        end
    end))
end

function NavWarmup.init()
    schedule(START_DELAY)
    for _, flag in ipairs({ "autofarm.field1", "autofarm.field2", "autofarm.field3", "vars.movement", "vars.walkavoid" }) do
        Config.onChanged(flag, function()
            schedule(RESTART_DELAY)
        end)
    end
end

return NavWarmup
