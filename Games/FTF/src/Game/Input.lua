--[[
    Game/Input.lua
    Presses E (the game's Action key, bound by the character's LocalPlayerScript) through VirtualInputManager, the
    way a player's key press arrives.

        Input.available() -> bool      Input.pressE(hold)    hold in seconds, default 0.05
        Input.hold(keyCode, down)
]]

local UserInputService = game:GetService("UserInputService")

local Input = {}
local manager = nil

local function keyManager()
    if manager == nil then
        local ok, service = pcall(game.GetService, game, "VirtualInputManager")
        manager = ok and service or false
    end
    return manager or nil
end

function Input.available()
    return keyManager() ~= nil
end

-- False when it could not be sent (no VirtualInputManager, or a text box has the keyboard).
function Input.pressE(hold)
    local keys = keyManager()
    if not keys or UserInputService:GetFocusedTextBox() then
        return false
    end
    local ok = pcall(function()
        keys:SendKeyEvent(true, Enum.KeyCode.E, false, game)
    end)
    task.delay(hold or 0.05, function()
        pcall(function()
            keys:SendKeyEvent(false, Enum.KeyCode.E, false, game)
        end)
    end)
    return ok
end

-- One short press of any key.
function Input.press(key)
    local keys = keyManager()
    if not keys or UserInputService:GetFocusedTextBox() then
        return false
    end
    local ok = pcall(function()
        keys:SendKeyEvent(true, key, false, game)
    end)
    task.delay(0.05, function()
        pcall(function()
            keys:SendKeyEvent(false, key, false, game)
        end)
    end)
    return ok
end

-- One left click in the middle of the screen (the beast's swing when the game's own OnClick cannot be reached).
function Input.click()
    local keys = keyManager()
    local camera = workspace.CurrentCamera
    if not keys or not camera then
        return false
    end
    local x, y = camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2
    local ok = pcall(function()
        keys:SendMouseButtonEvent(x, y, 0, true, game, 0)
    end)
    task.delay(0.05, function()
        pcall(function()
            keys:SendMouseButtonEvent(x, y, 0, false, game, 0)
        end)
    end)
    return ok
end

-- Holds a key down (true) or lets it go (false): LeftShift is the game's crawl key while held.
function Input.hold(key, down)
    local keys = keyManager()
    if not keys then
        return false
    end
    return (pcall(function()
        keys:SendKeyEvent(down, key, false, game)
    end))
end

return Input
