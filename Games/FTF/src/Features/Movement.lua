--[[
    Features/Movement.lua
    Walk Speed: at least `move.speed` while standing. The game writes the speed itself (16 for a survivor, 8 while
    crawling, other values for the beast and its powers: LocalPlayerScript); the last value the game wrote is kept
    and is put back when this is switched off. While crawling, down, frozen or with a faster game speed, the game's
    value stays.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")

local Movement = {}
local gameSpeed = {} -- humanoid -> the last speed the game wrote
local written = {} -- humanoid -> the last speed written here
local watching = {} -- humanoid -> connection

local function humanoid()
    local character = Players.LocalPlayer.Character
    return character and character:FindFirstChildOfClass("Humanoid")
end

local function watch(human)
    if watching[human] then
        return
    end
    gameSpeed[human] = human.WalkSpeed
    watching[human] = human:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
        if human.WalkSpeed ~= written[human] then
            gameSpeed[human] = human.WalkSpeed
        end
    end)
end

local function forget()
    for human, connection in pairs(watching) do
        connection:Disconnect()
        if human.Parent and written[human] and human.WalkSpeed == written[human] then
            human.WalkSpeed = gameSpeed[human] or human.WalkSpeed
        end
    end
    table.clear(watching)
    table.clear(gameSpeed)
    table.clear(written)
end

local function step()
    local human = humanoid()
    if not human then
        return
    end
    watch(human)
    local me = Players.LocalPlayer
    local normal = gameSpeed[human] or human.WalkSpeed
    local busy = Facility.stat(me, "IsCrawling") == true or Facility.stat(me, "Ragdoll") == true
        or Facility.stat(me, "Captured") == true or normal <= 0
    local target = busy and normal or math.max(normal, Config.get("move.speed"))
    if human.WalkSpeed ~= target then
        written[human] = target
        human.WalkSpeed = target
    end
end

function Movement.setEnabled(on)
    TaskManager:Cancel("move.walkspeed")
    forget()
    if on then
        TaskManager:Loop("move.walkspeed", 0.1, step)
    end
end

return Movement
