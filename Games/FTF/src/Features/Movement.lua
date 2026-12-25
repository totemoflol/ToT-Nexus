--[[
    Features/Movement.lua
    Walk Speed: at least `move.speed` while standing. Anti Slow (`farm.antislow`, while the Autofarm runs): never
    under the stat NormalWalkSpeed (16 for a survivor), e.g. after a jump through a window. The game writes the speed
    itself (16, 8 while crawling, other values for the beast and its powers: LocalPlayerScript); the last value the
    game wrote is kept and put back when both are off. While crawling, down or frozen the game's value stays.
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
    -- The beast hunting with Anti Slow: the game sets its speed to 0 for the wipe after every hit (Hammer.LocalClubScript);
    -- it keeps at least its normal walk speed instead.
    local beastNoSlow = Facility.isBeast(me) and Config.get("farm.enabled") and Config.get("farm.beast")
        and Config.get("farm.antislow")
    local busy = not beastNoSlow and (Facility.stat(me, "IsCrawling") == true or Facility.stat(me, "Ragdoll") == true
        or Facility.stat(me, "Captured") == true or normal <= 0)
    local target = normal
    if not busy then
        if Config.get("move.walkspeed") then
            target = math.max(target, Config.get("move.speed"))
        end
        if Config.get("farm.enabled") and Config.get("farm.antislow") then
            target = math.max(target, Facility.stat(me, "NormalWalkSpeed") or 16)
        end
    end
    if human.WalkSpeed ~= target then
        written[human] = target
        human.WalkSpeed = target
    end
end

-- On while Walk Speed is, or Anti Slow with the Autofarm.
function Movement.refresh()
    local on = Config.get("move.walkspeed") or (Config.get("farm.enabled") and Config.get("farm.antislow"))
    if on and not TaskManager:Has("move.walkspeed") then
        TaskManager:Loop("move.walkspeed", 0.1, step)
    elseif not on then
        TaskManager:Cancel("move.walkspeed")
        forget()
    end
end

function Movement.stop()
    TaskManager:Cancel("move.walkspeed")
    forget()
end

return Movement
