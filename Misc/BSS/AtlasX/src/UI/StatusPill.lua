--[[
    UI/StatusPill.lua
    What ToT Hub is doing, beside the toggle button while the window is hidden: the running task
    with its coloured dot and a line of numbers. It hangs on the button, so it moves with it; on the
    right half of the screen it stands on the button's left. Pressing it opens the window.

        local pill = StatusPill.build(window, toggleButton)
        pill.Detail = function() return "3.4B / h   Bag 62%" end    -- asked for every 2 s while shown
        pill:SetStatus("Farming Rose Field", "run")                 -- kinds as in UI/TitleBar
        pill:SetEnabled(true)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Style = require("UI/Style")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")
local TitleBar = require("UI/TitleBar")

local StatusPill = {}
StatusPill.__index = StatusPill

local HEIGHT, GAP = 36, 8
local LEFT, RIGHT = 24, 12 -- px around the text
local MIN_TEXT, MAX_TEXT = 70, 210
local REFRESH = 2 -- s

function StatusPill.build(window, anchor)
    local self = setmetatable({ Window = window, Anchor = anchor, Enabled = false, Text = "", Kind = "idle" }, StatusPill)
    local frame = Create("TextButton", {
        Name = "StatusPill",
        BackgroundColor3 = "@Tooltip",
        BackgroundTransparency = 0.15,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        Visible = false,
        ZIndex = 4,
        Parent = anchor,
    }, { Create.corner(HEIGHT / 2) })
    Style.edge(frame, 0.86)
    self.Frame = frame
    self.Dot = Create("Frame", {
        Name = "Dot",
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(12, 10),
        Size = UDim2.fromOffset(6, 6),
        ZIndex = 4,
        Parent = frame,
    }, { Create.corner(3) })
    local function line(name, y, height, properties)
        properties.Name = name
        properties.Text = ""
        properties.TextTruncate = Enum.TextTruncate.AtEnd
        properties.Position = UDim2.fromOffset(LEFT, y)
        properties.Size = UDim2.new(1, -LEFT - RIGHT, 0, height)
        properties.ZIndex = 4
        properties.Parent = frame
        return Create.text(properties)
    end
    self.Title = line("Status", 5, 14, { Font = Theme.Fonts.Bold, TextSize = 12 })
    self.Numbers = line("Numbers", 19, 12, { TextSize = 11, TextColor3 = "@SubText" })
    frame.MouseButton1Click:Connect(function()
        window:SetVisible(true)
    end)
    self:_show()
    return self
end

local function setText(label, text)
    if label.Text ~= text then
        label.Text = text
    end
end

function StatusPill:_show()
    if not self.Frame.Visible then
        return
    end
    local numbers = self.Detail and self.Detail() or ""
    setText(self.Title, self.Text)
    setText(self.Numbers, numbers)
    if self.Shown ~= self.Kind then
        self.Shown = self.Kind
        Theme.bind(self.Dot, "BackgroundColor3", TitleBar.DOTS[self.Kind] or "Disabled")
    end
    local wide = math.max(Create.textWidth(self.Text, 12, Theme.Fonts.Bold), Create.textWidth(numbers, 11, Theme.Fonts.Regular))
    local width = math.clamp(math.ceil(wide * 1.04) + 2, MIN_TEXT, MAX_TEXT) + LEFT + RIGHT
    self.Frame.Size = UDim2.fromOffset(width, HEIGHT)
end

function StatusPill:SetStatus(text, kind)
    self.Text, self.Kind = text, kind
    self:_show()
end

function StatusPill:SetEnabled(enabled)
    self.Enabled = enabled
    self:Update()
end

-- Shown while the window is hidden.
function StatusPill:Update()
    local shown = self.Enabled and not self.Window.Visible
    if shown == self.Frame.Visible then
        return
    end
    self.Frame.Visible = shown
    if not shown then
        TaskManager:Cancel("ui.pill")
        return
    end
    local anchor = self.Anchor
    local screen = self.Window.Hud.AbsoluteSize.X
    local leftSide = anchor.AbsolutePosition.X + anchor.AbsoluteSize.X / 2 > screen * 0.6
    self.Frame.AnchorPoint = Vector2.new(leftSide and 1 or 0, 0.5)
    local place = UDim2.new(leftSide and 0 or 1, leftSide and -GAP or GAP, 0.5, 0)
    self.Frame.Position = place + UDim2.fromOffset(leftSide and 10 or -10, 0)
    Animate.tween(self.Frame, { Position = place }, 0.2)
    TaskManager:Loop("ui.pill", REFRESH, function()
        self:_show()
    end)
end

return StatusPill
