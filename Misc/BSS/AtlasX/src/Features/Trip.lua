--[[
    Features/Trip.lua
    One trip of a Runner job: shows a status, goes there, gives way to a job that comes first.

        local arrived, why = Trip.go(job, position, "Dapper Bear's shop")
        -- why == "cancelled": another job took the character; try again soon
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Runner = require("Features/Runner")
local Movement = require("Game/Movement")

local Trip = {}

function Trip.go(job, position, label, tolerance)
    Runner.setStatus("Going to " .. label)
    local arrived, why = Movement.to(position, {
        tolerance = tolerance or 5,
        label = label,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if arrived then
        task.wait(0.3)
    end
    return arrived, why
end

return Trip
