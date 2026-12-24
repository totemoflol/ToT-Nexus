--[[
    Features/AntiAfk.lua
    Keeps Roblox from removing the player after 20 minutes without input: a right click of the virtual mouse when
    the Idled event comes.
]]

local Players = game:GetService("Players")

local AntiAfk = {}
local connection = nil

function AntiAfk.setEnabled(on)
    if connection then
        connection:Disconnect()
        connection = nil
    end
    if not on then
        return
    end
    connection = Players.LocalPlayer.Idled:Connect(function()
        pcall(function()
            local virtual = game:GetService("VirtualUser")
            virtual:CaptureController()
            virtual:ClickButton2(Vector2.new())
        end)
    end)
end

return AntiAfk
