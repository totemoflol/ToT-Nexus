--[[
    Features/AntiAfk.lua
    Keeps Roblox from removing the player after 20 minutes without input (the only disconnect found for long sessions: no
    script of the game kicks for being idle, read 2026-12-24). A right click of the virtual mouse when the Idled event comes,
    and the same every NUDGE_EVERY seconds as a backup, in case the event is missed.
]]

local Players = game:GetService("Players")

local NUDGE_EVERY = 240 -- s

local AntiAfk = {}
local connection, nudger = nil, nil

local function nudge()
    pcall(function()
        local virtual = game:GetService("VirtualUser")
        virtual:CaptureController()
        virtual:ClickButton2(Vector2.new())
    end)
end

function AntiAfk.setEnabled(on)
    if connection then
        connection:Disconnect()
        connection = nil
    end
    if nudger then
        task.cancel(nudger)
        nudger = nil
    end
    if not on then
        return
    end
    connection = Players.LocalPlayer.Idled:Connect(nudge)
    nudger = task.spawn(function()
        while true do
            task.wait(NUDGE_EVERY)
            nudge()
        end
    end)
end

return AntiAfk
