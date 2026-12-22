--[[
    Features/Hive/ClaimHive.lua
    Claims a free hive when the player does not own one. Highest-priority
    job: nothing else (converting, hatching) works without a hive.

    Walks to the free hive's platform and presses E; falls back to the
    ClaimHive remote with the hive's HiveID (unverified remote name).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Hive = require("Game/Hive")
local Movement = require("Game/Movement")
local Input = require("Game/Input")
local Remotes = require("Game/Remotes")

local ClaimHive = {}

local nextAttempt = 0

function ClaimHive.run(job)
    local hive = Hive.firstFree()
    if not hive then
        nextAttempt = os.clock() + 10
        return
    end
    Runner.setStatus("Claiming hive")
    local position = Hive.platformPosition(hive)
    if position then
        Movement.to(position, {
            tolerance = 5,
            neverLocked = true,
            shouldContinue = function()
                return Runner.shouldContinue(job)
            end,
        })
        task.wait(0.3)
        Input.pressActivateButton(2)
        task.wait(1)
    end
    if not Hive.owned() then
        local idValue = hive:FindFirstChild("HiveID")
        local id = idValue and idValue.Value or tonumber(string.match(hive.Name, "%d+"))
        if id then
            Remotes.event("ClaimHive", id)
            task.wait(1)
        end
    end
    if Hive.owned() then
        Logger.success("Claimed a hive")
    else
        Logger.warn("Could not claim a hive; retrying in 10 s")
        nextAttempt = os.clock() + 10
    end
end

function ClaimHive.init()
    Runner.register({
        Name = "Claiming hive",
        Priority = 200,
        TripPauseMax = 0, -- tried again every 10 s (nextAttempt)
        Ready = function()
            return Config.get("hive.autoclaim") == true and os.clock() >= nextAttempt and Hive.owned() == nil
        end,
        Run = ClaimHive.run,
    })
end

return ClaimHive
