--[[
    Game/Input.lua
    Simulated input and the in-game "Activate" (E) button.

    Ports of the recovered Atlas input handlers:
      * pressKey      - handler 208 (VirtualInputManager:SendKeyEvent down/up)
      * click         - handler 209 (SendMouseButtonEvent)
      * activateText / pressActivateButton - handler 205: waits up to 2 s for
        PlayerGui.ScreenGui.ActivateButton to slide on screen (its Y offset is
        negative while hidden), then reads its text or presses E.

    Atlas used the Activate button for converting at the hive, claiming
    dispensers and talking to NPCs, so Atlas X does the same.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Player = require("Game/Player")

local Input = {}

local function virtualInput()
    local ok, service = pcall(function()
        return Services.VirtualInputManager
    end)
    return ok and service or nil
end

function Input.pressKey(keyCode, hold)
    local manager = virtualInput()
    if not manager then
        return false
    end
    local ok = pcall(function()
        manager:SendKeyEvent(true, keyCode, false, game)
        if hold then
            task.wait(hold)
        else
            Services.RunService.Heartbeat:Wait()
            Services.RunService.Heartbeat:Wait()
        end
        manager:SendKeyEvent(false, keyCode, false, game)
    end)
    Services.RunService.Heartbeat:Wait()
    return ok
end

function Input.click()
    local manager = virtualInput()
    if not manager then
        return false
    end
    local ok = pcall(function()
        manager:SendMouseButtonEvent(0, 0, 0, true, game, 1)
        manager:SendMouseButtonEvent(0, 0, 0, false, game, 1)
    end)
    Services.RunService.Heartbeat:Wait()
    return ok
end

function Input.jump()
    local humanoid = Player.humanoid()
    if humanoid then
        humanoid.Jump = true
        return true
    end
    return false
end

local function activateButton()
    local playerGui = Player.get():FindFirstChild("PlayerGui")
    local screenGui = playerGui and playerGui:FindFirstChild("ScreenGui")
    return screenGui and screenGui:FindFirstChild("ActivateButton")
end

-- Waits up to `timeout` seconds for the Activate button to be on screen.
local function waitForButton(timeout)
    local button = activateButton()
    if not button then
        return nil
    end
    local deadline = os.clock() + (timeout or 2)
    while button.Position.Y.Offset < 0 and os.clock() < deadline do
        Services.RunService.Heartbeat:Wait()
    end
    if button.Position.Y.Offset < 0 then
        return nil
    end
    return button
end

-- Current Activate button text (e.g. "Make Honey", "Stop Making Honey"), or nil if hidden.
function Input.activateText(timeout)
    local button = waitForButton(timeout)
    if not button then
        return nil
    end
    local textBox = button:FindFirstChild("TextBox")
    return textBox and textBox.Text or nil
end

-- Presses E if the Activate button is visible. Returns true when pressed.
function Input.pressActivateButton(timeout)
    if not waitForButton(timeout) then
        return false
    end
    return Input.pressKey(Enum.KeyCode.E)
end

return Input
