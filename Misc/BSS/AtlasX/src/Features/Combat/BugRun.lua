--[[
    Features/Combat/BugRun.lua
    Visits the selected bug fields every few minutes so the player's bees
    kill the bugs that spawn there (Atlas "bug killer targets": Ladybug,
    Rhino Beetle, Spider, Mantis, Scorpion, Werewolf).

    In each field the character walks around until no monster is chasing it
    any more (or combat.bugrunwait seconds pass), dodging by jumping.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local Fields = require("Game/Fields")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Input = require("Game/Input")

local BugRun = {}

local nextRun = 0

function BugRun.runNow()
    nextRun = 0
end

local function patrolField(job, field)
    local deadline = os.clock() + math.max(Config.get("combat.bugrunwait"), 3)
    local quietSince = nil
    local continue = function()
        return Runner.shouldContinue(job)
    end
    while os.clock() < deadline and continue() do
        local chasing = #Monsters.chasingPlayer() > 0
        if chasing then
            quietSince = nil
            Input.jump()
        else
            quietSince = quietSince or os.clock()
            -- Give bugs 3 s to spawn and notice the player.
            if os.clock() - quietSince > 3 then
                return
            end
        end
        local point = Fields.randomPoint(field, 8)
        if point then
            Movement.to(point, { mode = "Walk", tolerance = 3, timeout = 2, shouldContinue = continue })
        end
        task.wait(0.1)
    end
end

function BugRun.run(job)
    local fields = Util.setToList(Config.get("combat.bugrunfields"))
    for _, field in ipairs(fields) do
        if not Runner.shouldContinue(job) then
            return -- resumes on the next run
        end
        local center = Fields.center(field)
        if center then
            Runner.setStatus("Bug run: " .. field)
            if Movement.to(center + Vector3.new(0, 3, 0), {
                tolerance = 8,
                shouldContinue = function()
                    return Runner.shouldContinue(job)
                end,
            }) then
                patrolField(job, field)
            end
        end
    end
    nextRun = os.clock() + math.max(Config.get("combat.bugruninterval"), 1) * 60
    Logger.info("Bug run finished")
end

function BugRun.init()
    Runner.register({
        Name = "Bug run",
        Priority = 60,
        Flag = "combat.bugrun",
        Ready = function()
            return Config.get("combat.bugrun") == true and os.clock() >= nextRun
        end,
        Run = BugRun.run,
    })
end

return BugRun
