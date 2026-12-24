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
    dispensers and talking to NPCs, so ToT Hub does the same.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Env = require("Core/Env")
local Pace = require("Core/Pace")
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
    local deadline = Pace.clock() + (timeout or 2)
    while button.Position.Y.Offset < 0 and Pace.clock() < deadline do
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

-- The same with a click on the button itself.
function Input.clickActivateButton(timeout)
    return Input.clickGui(waitForButton(timeout))
end

-- True when a GUI object and all its parents are visible.
function Input.isShown(object)
    local current = object
    while current and current:IsA("GuiObject") do
        if not current.Visible then
            return false
        end
        current = current.Parent
    end
    if current and current:IsA("ScreenGui") then
        return current.Enabled ~= false
    end
    return current ~= nil
end

--[[
    Clicks a GUI button (or the first button inside `object`).
    1. firesignal / getconnections when the executor has them: runs the
       button's click handlers directly (what Atlas did for dialogs).
    2. Otherwise a real mouse click at the button's centre through
       VirtualInputManager.
]]
function Input.clickGui(object)
    if not object then
        return false
    end
    local button = object:IsA("GuiButton") and object or object:FindFirstChildWhichIsA("GuiButton", true)
    if not button then
        return false
    end
    if Env.firesignal then
        local ok = pcall(Env.firesignal, button.MouseButton1Click)
        if ok then
            return true
        end
    end
    if Env.getconnections then
        local ok, connections = pcall(Env.getconnections, button.MouseButton1Click)
        if ok and type(connections) == "table" and #connections > 0 then
            for _, connection in ipairs(connections) do
                local fn = type(connection) == "table" and connection.Function or nil
                if type(fn) == "function" then
                    task.spawn(fn)
                elseif type(connection) == "table" and type(connection.Fire) == "function" then
                    pcall(connection.Fire, connection)
                end
            end
            return true
        end
    end
    local manager = virtualInput()
    if not manager then
        return false
    end
    local inset = Vector2.new(0, 0)
    pcall(function()
        inset = Services.GuiService:GetGuiInset()
    end)
    local center = button.AbsolutePosition + button.AbsoluteSize / 2 + inset
    local ok = pcall(function()
        manager:SendMouseButtonEvent(center.X, center.Y, 0, true, game, 0)
        Services.RunService.Heartbeat:Wait()
        manager:SendMouseButtonEvent(center.X, center.Y, 0, false, game, 0)
    end)
    return ok
end

-- For a button that listens to Activated instead of MouseButton1Click.
function Input.activate(button)
    if Env.firesignal and pcall(Env.firesignal, button.Activated) then
        return true
    end
    return Input.clickGui(button)
end

-- The game's NPC dialog box (PlayerGui.ScreenGui.NPC), or nil when closed.
function Input.dialog()
    local playerGui = Player.get():FindFirstChild("PlayerGui")
    local screenGui = playerGui and playerGui:FindFirstChild("ScreenGui")
    local dialog = screenGui and (screenGui:FindFirstChild("NPC") or screenGui:FindFirstChild("Dialog"))
    if dialog and Input.isShown(dialog) then
        return dialog
    end
    return nil
end

-- Clicks through an open NPC dialog (its ButtonOverlay)
-- until it closes or `maxClicks` is reached, one click every `interval` seconds
-- (0.35). Returns the number of clicks.
function Input.advanceDialog(maxClicks, interval)
    local clicks = 0
    while clicks < (maxClicks or 20) do
        local dialog = Input.dialog()
        if not dialog then
            break
        end
        local overlay = dialog:FindFirstChild("ButtonOverlay") or dialog
        if not Input.clickGui(overlay) then
            break
        end
        clicks += 1
        task.wait(interval or 0.35)
    end
    return clicks
end

-- Finds a shown button in the player's GUI whose text matches one of
-- `words` (case-insensitive, whole text). ToT Hub's own GUI is not searched.
function Input.findButton(words)
    local playerGui = Player.get():FindFirstChild("PlayerGui")
    if not playerGui then
        return nil
    end
    local wanted = {}
    for _, word in ipairs(words) do
        wanted[string.lower(word)] = true
    end
    for _, object in ipairs(playerGui:GetDescendants()) do
        if object:IsA("GuiButton") and Input.isShown(object) then
            local text = object:IsA("TextButton") and object.Text or ""
            if text == "" then
                local label = object:FindFirstChildWhichIsA("TextLabel", true)
                text = label and label.Text or ""
            end
            if wanted[string.lower(text)] then
                return object
            end
        end
    end
    return nil
end

return Input
