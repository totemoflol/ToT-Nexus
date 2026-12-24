--[[
    Features/SkillCheck.lua
    Passes the timing check while hacking by pressing E at the right moment, as a player would.

    How the game does it (PlayerGui.ScreenGui.LocalGuiScript, read 2026-12-24): when the stat TimingGoalPosition
    becomes > 0, TimingCircle is shown, TimingBase is turned to that angle and TimingPin turns from 0 at
    360 / (2 - ActionProgress) degrees a second. It stops when ActionInput becomes true (the E key, bound by the
    character's LocalPlayerScript) and the check is passed when the pin's angle is within [goal, goal + 90].

    The pin is read every frame. E goes down once the pin is `skill.aim` % into the window, less the step it made in
    the last frame (the game reads the pin once more after the key). VirtualInputManager sends the key; nothing is
    sent to the server by this module.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local Logger = require("Core/Logger")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WINDOW = 90 -- degrees the game accepts after the goal
local EDGE = 4 -- degrees kept off the window's end

local SkillCheck = { pressed = 0, missed = 0, last = nil }
local connection = nil
local pressedFor = nil -- the circle's goal angle the key was pressed for
local lastPin, lastStep = nil, 0

local inputManager = nil
local function keyManager()
    if inputManager == nil then
        local ok, service = pcall(game.GetService, game, "VirtualInputManager")
        inputManager = ok and service or false
    end
    return inputManager or nil
end

local function press()
    local manager = keyManager()
    if not manager then
        return false
    end
    local ok = pcall(function()
        manager:SendKeyEvent(true, Enum.KeyCode.E, false, game)
    end)
    task.delay(0.05, function()
        pcall(function()
            manager:SendKeyEvent(false, Enum.KeyCode.E, false, game)
        end)
    end)
    return ok
end

-- The angle at which to press: pure, so it can be checked on its own.
function SkillCheck.pressAt(goal, aim, step)
    local target = goal + WINDOW * math.clamp(aim, 0, 100) / 100
    return math.clamp(target - step, goal + 1, goal + WINDOW - EDGE)
end

local function frame()
    local timing = Facility.timing(Players.LocalPlayer)
    if not timing or not timing.circle.Visible then
        pressedFor, lastPin, lastStep = nil, nil, 0
        return
    end
    local goal = Facility.stat(Players.LocalPlayer, "TimingGoalPosition") or timing.base.Rotation
    local pin = timing.pin.Rotation
    if lastPin and pin >= lastPin then
        lastStep = pin - lastPin
    end
    lastPin = pin
    if pressedFor == goal or goal <= 0 then
        return
    end
    if UserInputService:GetFocusedTextBox() then
        return -- the key would go into the chat
    end
    if pin >= SkillCheck.pressAt(goal, Config.get("skill.aim"), lastStep) and pin <= goal + WINDOW - EDGE then
        pressedFor = goal
        if press() then
            SkillCheck.pressed += 1
            SkillCheck.last = ("pressed at %.0f of %.0f-%.0f"):format(pin, goal, goal + WINDOW)
        end
    elseif pin > goal + WINDOW then
        pressedFor = goal
        SkillCheck.missed += 1
        SkillCheck.last = ("too late: pin at %.0f, window %.0f-%.0f"):format(pin, goal, goal + WINDOW)
    end
end

function SkillCheck.setEnabled(on)
    if connection then
        connection:Disconnect()
        connection = nil
    end
    pressedFor, lastPin, lastStep = nil, nil, 0
    if on then
        if not keyManager() then
            Logger.warn("Auto Skill Check: VirtualInputManager is not there on this executor")
            return
        end
        connection = RunService.RenderStepped:Connect(function()
            local ok, problem = pcall(frame)
            if not ok then
                Logger.error("Auto Skill Check: " .. tostring(problem))
            end
        end)
    end
end

return SkillCheck
