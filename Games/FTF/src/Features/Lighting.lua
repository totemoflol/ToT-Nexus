--[[
    Features/Lighting.lua
    Fullbright: the map as at noon with no fog, shadows or haze. Every map brings its own light (map
    _LightingSettings), so the values are written again every second; what the game set last is kept and put back
    when this is switched off.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local TaskManager = require("Core/TaskManager")

local LightingService = game:GetService("Lighting")

local BRIGHT = {
    Brightness = 2,
    ClockTime = 14,
    FogStart = 0,
    FogEnd = 100000,
    GlobalShadows = false,
    Ambient = Color3.fromRGB(178, 178, 178),
    OutdoorAmbient = Color3.fromRGB(178, 178, 178),
    ExposureCompensation = 0,
}

local Lighting = {}
local gameValues = {} -- property -> what the game set
local hazes = {} -- Atmosphere -> its Density from the game
local connection = nil

local function step()
    for property, value in pairs(BRIGHT) do
        if gameValues[property] == nil then
            gameValues[property] = LightingService[property]
        end
        if LightingService[property] ~= value then
            LightingService[property] = value
        end
    end
    for _, child in ipairs(LightingService:GetChildren()) do
        if child:IsA("Atmosphere") then
            if hazes[child] == nil then
                hazes[child] = child.Density
            end
            if child.Density ~= 0 then
                child.Density = 0
            end
        end
    end
end

function Lighting.setEnabled(on)
    TaskManager:Cancel("world.fullbright")
    if connection then
        connection:Disconnect()
        connection = nil
    end
    if on then
        -- a value the game writes while this is on is the one to put back later
        connection = LightingService.Changed:Connect(function(property)
            local bright = BRIGHT[property]
            if bright ~= nil and LightingService[property] ~= bright then
                gameValues[property] = LightingService[property]
            end
        end)
        TaskManager:Loop("world.fullbright", 1, step)
        step()
        return
    end
    for property, value in pairs(gameValues) do
        pcall(function()
            LightingService[property] = value
        end)
    end
    for haze, density in pairs(hazes) do
        if haze.Parent then
            haze.Density = density
        end
    end
    table.clear(gameValues)
    table.clear(hazes)
end

return Lighting
