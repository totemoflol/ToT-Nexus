--[[
    Features/Combat/BugRun.lua
    Bug Run: kills the bugs you switch on (Combat tab > Bug Run).

    Works like the boss fights (Features/Combat/BossKiller.lua): each bug
    spawner has a timer (Game/Bugs.lua). When a switched-on bug's timer says
    it is ready, the character goes to its spawner and stays there, walking
    around and jumping, while the bees fight; the fight ends when the timer
    starts counting again (the bug is down). There is no time setting: it
    fights until the bug is dead. Only a safety cap (FIGHT_CAP, 5 minutes,
    like the bosses) keeps a bug that never spawns or never dies from
    holding the character for ever. Stronger bugs go first (Werewolf, Spider, Scorpion, Mantis,
    Rhino Beetle, Ladybug); when several spawners of one bug are ready the
    nearest goes first. A spawner whose bug did not go down is left alone
    for RETRY_AFTER seconds.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Bugs = require("Game/Bugs")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Input = require("Game/Input")
local Player = require("Game/Player")

local BugRun = {}

local RETRY_AFTER = 90
local FIGHT_CAP = 300 -- s; safety only, not a setting
local CIRCLE_RADIUS = 10
local retryAt = {} -- spawner name -> os.clock()

-- The strongest switched-on bug with a ready spawner, and that spawner (the
-- nearest one when several are ready). Returns typeName, spawner or nil.
function BugRun.next()
    if Config.get("combat.bugrun") ~= true then
        return nil
    end
    local here = Player.position()
    for _, typeName in ipairs(Bugs.Types) do
        if Config.get("combat.bugtypes." .. typeName) == true then
            local best, bestDistance = nil, math.huge
            for _, spawner in ipairs(Bugs.spawners(typeName)) do
                if os.clock() >= (retryAt[spawner.Name] or 0) and Bugs.isReady(spawner) then
                    local distance = here and (spawner.Position - here).Magnitude or 0
                    if distance < bestDistance then
                        best, bestDistance = spawner, distance
                    end
                end
            end
            if best then
                return typeName, best
            end
        end
    end
    return nil
end

function BugRun.run(job)
    local typeName, spawner = BugRun.next()
    if not spawner then
        return
    end
    local continue = function()
        return Runner.shouldContinue(job) and Bugs.isReady(spawner)
    end
    Runner.setStatus("Bug run: " .. typeName)
    local arrived = Movement.to(spawner.Position + Vector3.new(0, 3, 0), {
        tolerance = 8,
        label = typeName,
        shouldContinue = continue,
    })
    if not arrived then
        if Bugs.isReady(spawner) and Runner.shouldContinue(job) then
            retryAt[spawner.Name] = os.clock() + RETRY_AFTER -- could not get there
        end
        return
    end

    Logger.info("Bug run: fighting " .. typeName)
    local started = os.clock()
    local limit = FIGHT_CAP
    local angle = 0
    while continue() and os.clock() - started < limit do
        if #Monsters.chasingPlayer() > 0 then
            Input.jump()
        end
        angle += math.pi / 3
        local target = spawner.Position + Vector3.new(math.cos(angle) * CIRCLE_RADIUS, 0, math.sin(angle) * CIRCLE_RADIUS)
        Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 2, shouldContinue = continue })
        task.wait(0.2)
    end

    if not Bugs.isReady(spawner) then
        Logger.success(typeName .. " is down")
    elseif os.clock() - started >= limit then
        Logger.warn(typeName .. " did not go down in " .. limit .. " s; trying again later")
        retryAt[spawner.Name] = os.clock() + RETRY_AFTER
    end
end

function BugRun.init()
    Runner.register({
        Name = "Bug run",
        Priority = 60,
        Flag = "combat.bugrun",
        Ready = function()
            return BugRun.next() ~= nil
        end,
        Run = BugRun.run,
    })
end

return BugRun
