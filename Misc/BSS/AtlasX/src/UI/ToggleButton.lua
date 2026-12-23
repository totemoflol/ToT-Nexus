--[[
    UI/ToggleButton.lua
    The round button that opens and hides the window (needed on phones), at the top of the screen
    where Atlas puts its own [Atlas shot]. Drag it anywhere: it stays there next time. Until then it
    keeps off the window: on a small screen it stands beside it, and when there is no room at all it
    waits until the window is hidden. It lives in its own ScreenGui, so its turning ring never makes
    the game redraw the whole window.

        local toggle = ToggleButton.build(window, hud)
        toggle:SetIcon("Windy Bee")      -- a name from Logo.Icons
        toggle:Choose(UDim2)             -- a place the user gave it
        toggle:Place()                   -- the window or the screen changed
        toggle:SetEnabled(true) / :Update()
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local ClickBurst = require("UI/ClickBurst")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Logo = require("UI/Logo")
local Services = require("Core/Services")

local ToggleButton = {}
ToggleButton.__index = ToggleButton

local SIZE = 48
local TOP = 52 -- px from the top of the screen
local CLEAR = 6 -- px it keeps from the window
local SIDE_HEIGHT = 0.3 -- beside the window: this far down the screen

function ToggleButton.build(window, hud)
    local self = setmetatable({ Window = window, Enabled = true }, ToggleButton)
    local button = Create("TextButton", {
        Name = "ToggleButton",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, TOP),
        Size = UDim2.fromOffset(SIZE, SIZE),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 5,
        Parent = hud,
    })
    self.Button = button
    -- The icon sits in a holder that the click animation squashes and turns.
    self.Holder = Create("Frame", {
        Name = "IconHolder",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        ZIndex = 5,
        Parent = button,
    })
    Drag.move(button, button, {
        Pressed = function()
            if self.Moving then
                self.Moving:Cancel()
            end
            ClickBurst.press(self.Holder)
        end,
        Tapped = function()
            window:SetVisible(not window.Visible)
            ClickBurst.release(self.Holder, window.Visible, self.Theme)
        end,
        Moved = function()
            ClickBurst.settle(self.Holder) -- dragged: no show
            self:Choose(button.Position)
            window:_rememberPlace("button", button)
        end,
    })
    self:SetIcon(nil)
    return self
end

-- The user put it here: it never moves by itself again.
function ToggleButton:Choose(position)
    self.Chosen, self.Covering = true, false
    self.Button.Position = position
    self:Update()
end

function ToggleButton:Place()
    local screen = self.Window.Hud.AbsoluteSize
    if self.Chosen or screen.X < 2 then
        return
    end
    local left, top, right, bottom = self.Window:Bounds()
    local place = UDim2.new(0.5, 0, 0, TOP)
    local middle, half = screen.X / 2, SIZE / 2 + CLEAR
    self.Covering = middle + half > left and middle - half < right and TOP - CLEAR < bottom and TOP + SIZE + CLEAR > top
    if self.Covering then
        local room = SIZE + 2 * CLEAR
        local x = left >= room and left / 2 or screen.X - right >= room and (screen.X + right) / 2 or nil
        if x then
            place = UDim2.fromOffset(math.floor(x), math.floor(screen.Y * SIDE_HEIGHT))
            self.Covering = false
        end
    end
    if place ~= self.Button.Position then
        self.Moving = Animate.tween(self.Button, { Position = place }, 0.2)
    end
    self:Update()
end

function ToggleButton:SetEnabled(enabled)
    self.Enabled = enabled
    self:Update()
end

-- Shown or not. Without a keyboard it always comes back while the window is hidden.
function ToggleButton:Update()
    local window = self.Window
    local needed = not window.Visible and not Services.UserInputService.KeyboardEnabled
    self.Button.Visible = needed or (self.Enabled and not (self.Covering and window:IsOpen()))
end

-- A name from Logo.Icons ("ToT Hub", "Windy Bee" ...); anything else is the ToT Hub badge.
function ToggleButton:SetIcon(name)
    if self.Icon and self.IconName == name then
        return
    end
    if self.Icon then
        self.Icon:Destroy()
    end
    self.IconName = name
    self.Theme = Logo.themeFor(name) -- the click effect of this icon (nil = the ToT Hub badge)
    self.Icon = Logo.createIcon(name, { Size = SIZE, ZIndex = 5, Parent = self.Holder })
end

return ToggleButton
