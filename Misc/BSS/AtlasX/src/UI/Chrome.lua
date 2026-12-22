--[[
    UI/Chrome.lua
    [Modern] everything behind the window: a soft shadow, the theme's scene (UI/Backdrop) and a thin
    border whose accent shine slowly turns. The Classic style shows none of it.

    It lives in a ScreenGui of its own and follows the window. Roblox redraws a whole ScreenGui when
    anything in it changes, so what moves all the time is kept apart from the hundreds of controls
    in front of it, which only change when you use them.

        local chrome = Chrome.build(window, gui)
        chrome:SetAnimated(false)     -- Lite Mode: the shine stands still
        chrome:SetActive(false)       -- the window is hidden or collapsed: nothing moves
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Backdrop = require("UI/Backdrop")
local Create = require("UI/Create")
local Services = require("Core/Services")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Chrome = {}
Chrome.__index = Chrome

local SHADOW_IMAGE = "rbxassetid://6014261993" -- 500 x 500 blurred square
local SHADOW_SLICE = Rect.new(49, 49, 450, 450)
local SHADOW_SPREAD = 26 -- px the shadow reaches past the window
local TURN_SECONDS = 14

function Chrome.build(window, gui)
    local self = setmetatable({ Animated = true, Active = true, Running = false }, Chrome)
    local main = window.Main
    local shadow = Create("ImageLabel", {
        Name = "Shadow",
        BackgroundTransparency = 1,
        Image = SHADOW_IMAGE,
        ImageColor3 = Color3.new(0, 0, 0),
        ImageTransparency = 0.5,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = SHADOW_SLICE,
        Parent = gui,
    })
    local stageScale = Create("UIScale", {})
    local stage = Create("Frame", {
        Name = "Stage",
        BackgroundColor3 = "@Window",
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = gui,
    }, { Create.corner("WindowCorner"), stageScale })
    window.Shadow = shadow

    -- The stage has the window's own position and size (not its AbsolutePosition), so it moves in
    -- the same frame.
    local function follow()
        local shown = main.Visible and Theme.isModern()
        stage.Visible = shown
        shadow.Visible = shown
        if shown then
            local place, size, scale = main.Position, main.Size, window.Scale.Scale
            stage.Position = place
            stage.Size = size
            stageScale.Scale = scale
            shadow.Position = place + UDim2.fromOffset(-SHADOW_SPREAD, 4 - SHADOW_SPREAD)
            shadow.Size = UDim2.fromOffset(size.X.Offset * scale + 2 * SHADOW_SPREAD, size.Y.Offset * scale + 2 * SHADOW_SPREAD)
        end
    end
    for _, property in ipairs({ "Position", "Size", "Visible" }) do
        main:GetPropertyChangedSignal(property):Connect(follow)
    end
    window.Scale:GetPropertyChangedSignal("Scale"):Connect(follow)

    self.Backdrop = Backdrop.new(stage, gui, window)
    self.Border = Style.stroke(stage)
    self.Border.Color = Color3.new(1, 1, 1)
    self.Shine = Style.gradient(self.Border)
    self.Shine.Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 0.35),
        NumberSequenceKeypoint.new(0.5, 0.88),
        NumberSequenceKeypoint.new(1, 0.35),
    })
    self.Spin = Services.TweenService:Create(
        self.Shine,
        TweenInfo.new(TURN_SECONDS, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
        { Rotation = 360 }
    )
    Theme.style(stage, function(_, style, colors)
        main.BackgroundTransparency = style == "Modern" and 1 or 0
        follow()
        self.Shine.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, colors.Accent),
            ColorSequenceKeypoint.new(0.5, colors.Text),
            ColorSequenceKeypoint.new(1, colors.Accent2),
        })
        self.Backdrop:Set(Theme.current().Backdrop)
        self:_run()
    end)
    return self
end

function Chrome:_run()
    self.Backdrop:SetRunning(self.Active)
    local run = self.Animated and self.Active and Theme.isModern()
    if run ~= self.Running then
        self.Running = run
        if run then
            self.Spin:Play()
        else
            self.Spin:Pause()
        end
    end
end

function Chrome:SetAnimated(animated)
    self.Animated = animated
    self:_run()
end

function Chrome:SetActive(active)
    self.Active = active
    self:_run()
end

function Chrome:Destroy()
    self.Spin:Cancel()
    self.Backdrop:Destroy()
end

return Chrome
