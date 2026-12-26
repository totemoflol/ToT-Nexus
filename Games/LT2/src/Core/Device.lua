--[[
    Core/Device.lua
    Device.mobile() -> a phone or tablet: a touch screen and no keyboard (a laptop with a touch screen is a PC).
]]

local UserInputService = game:GetService("UserInputService")

local Device = {}

function Device.mobile()
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

return Device
