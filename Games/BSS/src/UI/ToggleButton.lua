--[[
    UI/ToggleButton.lua
    The round button that opens and hides the window (needed on phones). It starts at the left edge of the
    screen, a little above the middle: the stick of a phone is further down. The window leaves room for it
    (Library), so the two never cover each other; a window that was dragged over that place sends it to the
    right edge. What the game itself opens at the left edge pushes it aside while the window is hidden.
    Drag it anywhere: it stays there next time. It lies on top of everything and in its own ScreenGui, so
    its turning ring never makes the game redraw the whole window.

        local toggle = ToggleButton.build(window, hud)
        toggle:SetIcon("Windy Bee")      -- a name from Logo.Icons
        toggle:Choose(UDim2)             -- a place the user gave it
        toggle:Place()                   -- the window or the screen changed
        toggle:SetTaken(200)             -- px at the left edge that the game's own menu takes now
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
local EDGE = 8 -- px from the edge of the screen
local CLEAR = 6 -- px it keeps from the window
local HEIGHT = 0.4 -- its middle: this far down the screen

ToggleButton.ROOM = SIZE + EDGE + CLEAR -- px the window leaves free for it

function ToggleButton.build(window, hud)
    local self = setmetatable({ Window = window, Enabled = true, Taken = 0 }, ToggleButton)
    local button = Create("TextButton", {
        Name = "ToggleButton",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0, EDGE + SIZE / 2, HEIGHT, 0),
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
                self.Goal = nil -- a tap in the middle of the way: it goes on afterwards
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
    self.Chosen = true
    self.Button.Position = position
end

-- The left edge, or the right one while the window lies on the left one's place. On a small screen a window
-- that was dragged can leave too little room on both sides: then the side with more, on top of the window.
function ToggleButton:Place()
    local screen = self.Window.Hud.AbsoluteSize
    if self.Chosen or screen.X < 2 then
        return
    end
    local left, top, right, bottom = self.Window:Bounds()
    local y = screen.Y * HEIGHT
    local beside = y + SIZE / 2 + CLEAR > top and y - SIZE / 2 - CLEAR < bottom
    local onRight = beside and left < ToggleButton.ROOM and screen.X - right > left
    local place = UDim2.new(1, -EDGE - SIZE / 2, HEIGHT, 0)
    if not onRight then
        local taken = not self.Window.Visible and self.Taken + ToggleButton.ROOM < screen.X and self.Taken or 0
        place = UDim2.new(0, taken + EDGE + SIZE / 2, HEIGHT, 0)
    end
    if place ~= self.Goal then
        self.Goal = place
        self.Moving = Animate.tween(self.Button, { Position = place }, 0.2)
    end
end

function ToggleButton:SetTaken(width)
    if width ~= self.Taken then
        self.Taken = width
        self:Place()
    end
end

function ToggleButton:SetEnabled(enabled)
    self.Enabled = enabled
    self:Update()
end

-- Shown or not. Without a keyboard it always comes back while the window is hidden.
function ToggleButton:Update()
    local needed = not self.Window.Visible and not Services.UserInputService.KeyboardEnabled
    self.Button.Visible = needed or self.Enabled
    self:Place()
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
