--[[
    UI/TitleBar.lua
    The bar at the top of the window; dragging it moves the window.
      Classic  [Atlas shot] 26 px, blue, "Atlas X", the running task dimmed on the right, a small
               cross that hides the window and a white triangle that collapses it
      Modern   40 px on top of the scene: name, version, the running task with a coloured dot, a
               chevron that collapses the window and a cross that hides it

        local bar = TitleBar.build(window)
        bar:SetStatus("Farming Pepper Patch", "run")    -- "run", "pause", "load" or "idle"
        bar:SetProgress(0.4)                            -- the loading line; nil hides it
        bar:SetCollapsed(true)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Logo = require("UI/Logo")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local TitleBar = {}
TitleBar.__index = TitleBar

TitleBar.DOTS = { run = "Good", pause = "Caution", load = "Accent2", idle = "Disabled" }
local MAX_STATUS = 276 -- px, what the smallest window has room for beside the title

-- A small square button with a drawing in it (Modern).
local function iconButton(parent, name, x, draw, onClick)
    local button = Create("TextButton", {
        Name = name,
        BackgroundColor3 = "@Text",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, x, 0.5, 0),
        Size = UDim2.fromOffset(28, 26),
        Text = "",
        AutoButtonColor = false,
        ZIndex = 3,
        Parent = parent,
    }, { Create.corner(8) })
    draw(button)
    Style.hover(button, function(over)
        Animate.tween(button, { BackgroundTransparency = over and 0.88 or 1 }, 0.12)
    end)
    button.MouseButton1Click:Connect(onClick)
    return button
end

-- The two bars of the "hide" cross.
local function cross(button, length, color)
    for _, angle in ipairs({ -45, 45 }) do
        Create("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            BackgroundColor3 = color,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(length, 2),
            Rotation = angle,
            ZIndex = 3,
            Parent = button,
        }, { Create.corner(1) })
    end
end

function TitleBar.build(window)
    local self = setmetatable({ Window = window, Text = "", Kind = "idle" }, TitleBar)
    local bar = Create("Frame", {
        Name = "TopBar",
        BorderSizePixel = 0,
        BackgroundColor3 = "@TopBar",
        ZIndex = 2,
        Parent = window.Main,
    })
    self.Frame = bar

    Theme.layout(bar, function(_, sizes, modern)
        bar:ClearAllChildren()
        bar.Size = UDim2.new(1, 0, 0, sizes.TitleBarHeight)
        bar.BackgroundTransparency = modern and 1 or 0
        self.Fill = nil
        if not modern then
            -- round like the window's corners; the strip squares the lower ones off while it is open
            Create.corner("WindowCorner").Parent = bar
            self.Fill = Create("Frame", {
                Name = "Fill",
                BorderSizePixel = 0,
                BackgroundColor3 = "@TopBar",
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.fromScale(0, 1),
                Size = UDim2.new(1, 0, 0, sizes.WindowCorner),
                Visible = not window.Minimized,
                Parent = bar,
            })
        end
        Logo.create({
            Size = modern and 24 or 22,
            Animated = false,
            ZIndex = 2,
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, modern and 12 or 7, 0.5, 0),
            Parent = bar,
        })
        local left = modern and 44 or 35
        local titleWidth = Create.textWidth(window.Title, sizes.TitleTextSize, Theme.Fonts.Bold)
        Create.text({
            Name = "Title",
            Text = window.Title,
            Font = Theme.Fonts.Bold,
            TextSize = sizes.TitleTextSize,
            Position = UDim2.fromOffset(left, 0),
            Size = UDim2.new(0, titleWidth + 4, 1, 0),
            ZIndex = 2,
            Parent = bar,
        })
        local function toggleCollapsed()
            window:SetMinimized(not window.Minimized)
        end
        if modern then
            if window.Version ~= "" then
                Create.text({
                    Name = "Version",
                    BackgroundColor3 = "@Text",
                    BackgroundTransparency = 0.9,
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, left + titleWidth + 8, 0.5, 0),
                    Size = UDim2.fromOffset(Create.textWidth(window.Version, 10, Theme.Fonts.Bold) + 10, 15),
                    Text = window.Version,
                    Font = Theme.Fonts.Bold,
                    TextSize = 10,
                    TextColor3 = "@Hint",
                    TextXAlignment = Enum.TextXAlignment.Center,
                    ZIndex = 2,
                    Parent = bar,
                }, { Create.corner(5) })
            end
            local row = Create("Frame", {
                Name = "StatusRow",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -76, 0, 0),
                Size = UDim2.new(1, -76 - 190, 1, 0),
                ZIndex = 2,
                Parent = bar,
            }, {
                Create("UIListLayout", {
                    FillDirection = Enum.FillDirection.Horizontal,
                    HorizontalAlignment = Enum.HorizontalAlignment.Right,
                    VerticalAlignment = Enum.VerticalAlignment.Center,
                    SortOrder = Enum.SortOrder.LayoutOrder,
                    Padding = UDim.new(0, 7),
                }),
            })
            self.Dot = Create("Frame", {
                Name = "Dot",
                BorderSizePixel = 0,
                Size = UDim2.fromOffset(7, 7),
                LayoutOrder = 1,
                ZIndex = 2,
                Parent = row,
            }, { Create.corner(4) })
            self.Label = Create.text({
                Name = "Status",
                TextColor3 = "@SubText",
                TextSize = sizes.SmallTextSize,
                LayoutOrder = 2,
                ZIndex = 2,
                Parent = row,
            })
            local arrow
            iconButton(bar, "Minimize", -54, function(button)
                arrow = Create.arrow({
                    Name = "Arrow",
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.fromScale(0.5, 0.5),
                    ZIndex = 3,
                    Parent = button,
                }, { Color = "@SubText" })
            end, toggleCollapsed)
            self.Arrow, self.Open, self.Closed = arrow, 180, 0
            iconButton(bar, "Hide", -23, function(button)
                cross(button, 12, "@SubText")
            end, function()
                window:HideByUser()
            end)
        else
            self.Dot = nil
            self.Label = Create.text({
                Name = "Status",
                TextTransparency = 0.35,
                TextSize = sizes.SmallTextSize,
                TextXAlignment = Enum.TextXAlignment.Right,
                TextTruncate = Enum.TextTruncate.AtEnd,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -52, 0, 0),
                Size = UDim2.new(1, -250, 1, 0),
                ZIndex = 2,
                Parent = bar,
            })
            -- [Atlas shot] the white triangle on the right (12 x 12, centred 14 px from the edge)
            -- points down while the window is open and left while it is collapsed
            local function plainButton(name, x, onClick)
                local button = Create("TextButton", {
                    Name = name,
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.new(1, x, 0.5, 0),
                    Size = UDim2.fromOffset(22, 22),
                    BackgroundTransparency = 1,
                    Text = "",
                    AutoButtonColor = false,
                    ZIndex = 2,
                    Parent = bar,
                })
                button.MouseButton1Click:Connect(onClick)
                return button
            end
            cross(plainButton("Hide", -37, function()
                window:HideByUser()
            end), 11, "@Text")
            local collapse = plainButton("Minimize", -14, toggleCollapsed)
            self.Arrow, self.Open, self.Closed = Create.arrow({
                Name = "Arrow",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                ZIndex = 2,
                Parent = collapse,
            }), 0, 90
        end
        self.Progress = Create("Frame", {
            Name = "Progress",
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.fromScale(0, 1),
            Size = UDim2.fromOffset(0, 2),
            Visible = false,
            ZIndex = 3,
            Parent = bar,
        })
        Style.accent(self.Progress, "Text")
        self.Arrow.Rotation = window.Minimized and self.Closed or self.Open
        self:_showStatus()
    end)

    Drag.move(bar, window.Main, {
        Pressed = function()
            if window.Rising then -- pressed while the window still slides into place
                window.Rising:Cancel()
                window.Main.Position = window.Place
            end
        end,
        Moved = function()
            window:_rememberPlace("window", window.Main)
        end,
    })
    return self
end

function TitleBar:_showStatus()
    local label = self.Label
    label.Text = self.Text
    if self.Dot then
        local width = Create.textWidth(self.Text, label.TextSize, label.Font)
        label.Size = UDim2.new(0, math.min(width, MAX_STATUS), 1, 0)
        label.TextTruncate = width > MAX_STATUS and Enum.TextTruncate.AtEnd or Enum.TextTruncate.None
        Theme.bind(self.Dot, "BackgroundColor3", TitleBar.DOTS[self.Kind] or "Disabled")
        self.Dot.Visible = self.Text ~= ""
    end
end

function TitleBar:SetStatus(text, kind)
    text = tostring(text or "")
    if text ~= self.Text or kind ~= self.Kind then
        self.Text, self.Kind = text, kind
        self:_showStatus()
    end
end

function TitleBar:SetProgress(alpha)
    local line = self.Progress
    line.Visible = alpha ~= nil
    if alpha then
        line.Size = UDim2.new(math.clamp(alpha, 0, 1), 0, 0, 2)
    end
end

function TitleBar:SetCollapsed(collapsed)
    if self.Fill then
        self.Fill.Visible = not collapsed
    end
    Animate.tween(self.Arrow, { Rotation = collapsed and self.Closed or self.Open })
end

return TitleBar
