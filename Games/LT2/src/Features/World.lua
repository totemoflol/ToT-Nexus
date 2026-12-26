--[[
    Features/World.lua
    Always Day, Always Night, No Fog, Full Bright (Game tab). Only this player's own picture changes. The game goes on writing its values: ours are
    written over them every frame, the game's last ones are remembered and come back when a switch goes off.

        World.start()    World.stop()    World.clock() -> the game's own time of day, whatever is shown
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local DAY, NIGHT = 13, 0
local FAR = 1e6 -- studs
-- Full Bright as Infinite Yield's loopfullbright has it (owner, 2026-12-26: the softer one before did not do). Every frame, as the game writes its light twice a second.
local BRIGHT = { Brightness = 2, GlobalShadows = false, OutdoorAmbient = Color3.fromRGB(128, 128, 128) }
local BRIGHT_CLOCK, BRIGHT_FOG = 14, 100000

local World = {}
local connection = nil
local held = {} -- instance -> { [property] = { game = value, ours = value } }

local function release(object, property)
    local own = held[object]
    local entry = own and own[property]
    if entry then
        own[property] = nil
        if object.Parent then
            object[property] = entry.game
        end
    end
end

local function same(a, b)
    if type(a) == "number" then
        return math.abs(a - b) <= 0.001
    end
    return a == b
end

local function hold(object, property, value)
    local own = held[object]
    if not own then
        own = {}
        held[object] = own
    end
    local now, entry = object[property], own[property]
    if not entry then
        entry = { game = now }
        own[property] = entry
    elseif not same(now, entry.ours) then -- the game wrote again
        entry.game = now
    end
    if now ~= value then
        object[property] = value
    end
    entry.ours = object[property] -- as the engine rounds it
end

local function choose(object, property, value)
    if value ~= nil then
        hold(object, property, value)
    else
        release(object, property)
    end
end

local function step()
    local clear, bright = Config.get("game.nofog"), Config.get("game.fullbright")
    choose(Lighting, "ClockTime", bright and BRIGHT_CLOCK or Config.get("game.day") and DAY or Config.get("game.night") and NIGHT or nil)
    choose(Lighting, "FogStart", clear and FAR or nil)
    choose(Lighting, "FogEnd", clear and FAR or bright and BRIGHT_FOG or nil)
    for property, value in pairs(BRIGHT) do
        if bright then
            hold(Lighting, property, value)
        else
            release(Lighting, property)
        end
    end
    for _, object in ipairs(Lighting:GetChildren()) do
        if object:IsA("Atmosphere") then
            choose(object, "Density", clear and 0 or nil)
            choose(object, "Haze", clear and 0 or nil)
        end
    end
    for object in pairs(held) do
        if object ~= Lighting and not object.Parent then
            held[object] = nil
        end
    end
end

function World.clock()
    local entry = held[Lighting] and held[Lighting].ClockTime
    return entry and entry.game or Lighting.ClockTime
end

function World.start()
    connection = connection or RunService.RenderStepped:Connect(step)
end

function World.stop()
    if connection then
        connection:Disconnect()
        connection = nil
    end
    for object, own in pairs(held) do
        for property in pairs(table.clone(own)) do
            release(object, property)
        end
    end
    table.clear(held)
end

return World
