--[[
    Features/Quests/AntChallenge.lua
    Auto Quest > Farm Ants. The Ant Field cannot be farmed (it is entered by
    playing the Ant Challenge, which asks for an ant pass at its platform). When a
    quest task for the Ant Field is active, this job flies (Tween) to the platform
    of workspace.Toys["Ant Challenge"], the spot where the game asks for the ticket,
    waits a few seconds there and goes back to farming. It comes again after
    REVISIT_SECONDS while the task is still open. The challenge itself is not played.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Movement = require("Game/Movement")
local Toys = require("Game/Toys")
local Player = require("Game/Player")
local QuestFarming = require("Features/Quests/QuestFarming")

local AntChallenge = {}

local PRIORITY = 66 -- below bosses (68), above puffshrooms (65)
local STAY_SECONDS = 6
local REVISIT_SECONDS = 300
local ARRIVE_TOLERANCE = 8

local nextVisit = 0

function AntChallenge.ready()
    return os.clock() >= nextVisit and QuestFarming.wants("ants") and Toys.exists("Ant Challenge")
end

function AntChallenge.run(job)
    local position = Toys.platformPosition("Ant Challenge")
    if not position then
        nextVisit = os.clock() + 60
        return
    end
    local arrived, why = Movement.to(position, {
        mode = "Tween",
        tolerance = ARRIVE_TOLERANCE,
        label = "Ant Challenge",
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not arrived then
        if why ~= "cancelled" then
            nextVisit = os.clock() + 60
            Logger.warn("Ant Challenge: could not reach the platform (" .. tostring(why) .. ")")
        end
        return
    end
    Logger.info("Ant Challenge: at the platform (quest task for the Ant Field)")
    local until_ = os.clock() + STAY_SECONDS
    while os.clock() < until_ and Runner.shouldContinue(job) and Player.alive() do
        task.wait(0.5)
    end
    nextVisit = os.clock() + REVISIT_SECONDS
end

function AntChallenge.init()
    Runner.register({
        Name = "Ant Challenge",
        Priority = PRIORITY,
        Ready = AntChallenge.ready,
        Run = AntChallenge.run,
    })
end

return AntChallenge
