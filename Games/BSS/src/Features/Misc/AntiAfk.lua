--[[
    Features/Misc/AntiAfk.lua
    Prevents the 20-minute idle kick by sending a virtual click whenever
    Roblox reports the player as idle.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")

local AntiAfk = {}

function AntiAfk.init()
    Binder.toggle("misc.antiafk", function()
        local connection = Services.Players.LocalPlayer.Idled:Connect(function()
            pcall(function()
                local virtualUser = Services.VirtualUser
                virtualUser:CaptureController()
                virtualUser:ClickButton2(Vector2.new())
            end)
            Logger.debug("Anti-AFK: idle prevented")
        end)
        TaskManager:Add("misc.antiafk", connection)
        -- Backup: Idled is not reliable on every executor, and Roblox's own
        -- limit is 20 minutes, so also nudge every 4 minutes.
        TaskManager:Loop("misc.antiafk.timer", 240, function()
            pcall(function()
                local virtualUser = Services.VirtualUser
                virtualUser:CaptureController()
                virtualUser:ClickButton2(Vector2.new())
            end)
        end)
    end, function()
        TaskManager:Cancel("misc.antiafk")
        TaskManager:Cancel("misc.antiafk.timer")
    end, { automation = false })
end

return AntiAfk
