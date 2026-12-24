--[[
    Core/Pace.lua
    Time as a slow client gets it. Roblox simulates at most 1/15 s of physics per frame, however long
    the frame takes. Measured with a character that was to move at 80 studs a second: 80 at 15 frames a
    second, 43 at 8, 27 at 5. A limit in real seconds is unfair to such a client, so whatever waits for
    the character, the server or the game's screen measures it with this clock: like the real one at
    15 frames a second or more, a third of it at 5, and a freeze counts as one frame.

        local from = Pace.clock()
        if Pace.clock() - from > 4 then ... end     -- 4 s; 12 s at 5 frames a second
        Pace.frame()                                -- s a frame takes at the moment
        Pace.slowness()                             -- 1, or how many times too slow the physics runs
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")

local Pace = {}

local STEP = 1 / 15 -- s of physics in one frame at most
local MOST = 5 -- slowness is not told above this

local now, frame = os.clock(), 1 / 60

TaskManager:Add("core.pace", Services.RunService.Heartbeat:Connect(function(dt)
    now += math.min(dt, STEP)
    frame += (math.min(dt, STEP * MOST) - frame) * 0.25
end))

function Pace.clock()
    return now
end

Util.clock = Pace.clock

function Pace.frame()
    return frame
end

function Pace.slowness()
    return math.clamp(frame / STEP, 1, MOST)
end

return Pace
