--[[
    Loader/Interface.lua
    The loader's window: the game's picture on one side, what is happening on
    the other. One accent colour, taken from the game's catalog entry.

    Interface.new{ Entry, Catalog, Version, OnClose } -> window
        window:SetStep(index, "active" | "done" | "failed", text, share)
                                          share: how much of the step is done (0 to 1), if known
        window:ShowError(message, retry)
        window:ShowCatalog(join)          game not supported: the list of games
        window:SetGameName(name) / :SetCatalogIcon(index, image) / :SetAdmin(open)
        window:Finish()                   everything worked: closes itself
        window:Close()
]]

local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local GUI_NAME = "ToTNexusLoader"
local STEPS = 2

local Colors = {
    Surface = Color3.fromRGB(19, 19, 22),
    Raised = Color3.fromRGB(30, 30, 34),
    Hover = Color3.fromRGB(42, 42, 47),
    Line = Color3.fromRGB(50, 50, 56),
    Text = Color3.fromRGB(244, 243, 240),
    Muted = Color3.fromRGB(161, 160, 166),
    OnAccent = Color3.fromRGB(24, 20, 14),
    Bad = Color3.fromRGB(240, 108, 100),
    Neutral = Color3.fromRGB(232, 230, 225), -- accent when there is no game entry
}
local Fonts = {
    Title = Enum.Font.BuilderSansExtraBold,
    Strong = Enum.Font.BuilderSansBold,
    Body = Enum.Font.BuilderSansMedium,
}

-- Two arrangements of the same parts; everything is measured from these.
local WIDE = {
    Size = Vector2.new(628, 312),
    Art = { X = 12, Y = 12, W = 288, H = 288 },
    Body = { X = 324, Y = 20, W = 280, H = 274 },
}
local TALL = {
    Size = Vector2.new(336, 508),
    Art = { X = 12, Y = 12, W = 312, H = 192 },
    Body = { X = 28, Y = 220, W = 280, H = 270 },
}

local Interface = {}
local Window = {}
Window.__index = Window

local function make(class, properties, parent)
    local object = Instance.new(class)
    if object:IsA("GuiObject") then
        object.BorderSizePixel = 0
    end
    for name, value in pairs(properties) do
        object[name] = value
    end
    object.Parent = parent
    return object
end

local function round(parent, radius)
    return make("UICorner", { CornerRadius = radius and UDim.new(0, radius) or UDim.new(1, 0) }, parent)
end

local function outline(parent, color, thickness)
    return make("UIStroke", {
        Color = color,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, parent)
end

local function text(parent, properties)
    local label = make("TextLabel", {
        BackgroundTransparency = 1,
        Font = Fonts.Body,
        TextSize = 15,
        TextColor3 = Colors.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
    }, nil)
    for name, value in pairs(properties) do
        label[name] = value
    end
    label.Parent = parent
    return label
end

local function tween(object, seconds, goal, style, direction)
    local animation = TweenService:Create(object,
        TweenInfo.new(seconds, style or Enum.EasingStyle.Quint, direction or Enum.EasingDirection.Out), goal)
    animation:Play()
    return animation
end

-- A button that answers to hover and press. `kind`: "primary" or "quiet".
local function button(parent, kind, label, accent, properties)
    local base = kind == "primary" and accent or Colors.Raised
    local over = kind == "primary" and accent:Lerp(Color3.new(1, 1, 1), 0.2) or Colors.Hover
    local object = make("TextButton", {
        AutoButtonColor = false,
        BackgroundColor3 = base,
        Font = Fonts.Strong,
        TextSize = 15,
        TextColor3 = kind == "primary" and Colors.OnAccent or Colors.Text,
        Text = label,
    }, nil)
    for name, value in pairs(properties) do
        object[name] = value
    end
    object.Parent = parent
    round(object, 8)
    local scale = make("UIScale", { Scale = 1 }, object)
    object.MouseEnter:Connect(function()
        tween(object, 0.15, { BackgroundColor3 = over })
    end)
    object.MouseLeave:Connect(function()
        tween(object, 0.2, { BackgroundColor3 = base })
        tween(scale, 0.2, { Scale = 1 })
    end)
    object.MouseButton1Down:Connect(function()
        tween(scale, 0.08, { Scale = 0.96 })
    end)
    object.MouseButton1Up:Connect(function()
        tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
    end)
    return object
end

-- A bar from (x1, y1) to (x2, y2), for the tick and the crosses.
local function bar(parent, x1, y1, x2, y2, thickness, color)
    local dx, dy = x2 - x1, y2 - y1
    local object = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2),
        Size = UDim2.fromOffset(math.sqrt(dx * dx + dy * dy) + thickness, thickness),
        Rotation = math.deg(math.atan2(dy, dx)),
        BackgroundColor3 = color,
    }, parent)
    round(object)
    return object
end

-- Fading: every visible part of the card from its own transparency to 1 or back.
-- (A CanvasGroup would do this too, but it blurs text on low graphics levels.)
local FADED = {
    { "GuiObject", "BackgroundTransparency" },
    { "TextLabel", "TextTransparency" },
    { "TextButton", "TextTransparency" },
    { "ImageLabel", "ImageTransparency" },
    { "UIStroke", "Transparency" },
}

local function fade(root, from, to, seconds)
    local parts = {}
    local function add(object)
        for _, rule in ipairs(FADED) do
            if object:IsA(rule[1]) and object[rule[2]] < 1 then
                table.insert(parts, { object, rule[2], object[rule[2]] })
            end
        end
    end
    add(root)
    for _, object in ipairs(root:GetDescendants()) do
        add(object)
    end
    local started = os.clock()
    while true do
        local share = math.min((os.clock() - started) / seconds, 1)
        local amount = from + (to - from) * (1 - (1 - share) ^ 3)
        for _, part in ipairs(parts) do
            part[1][part[2]] = 1 - (1 - part[3]) * amount
        end
        if share >= 1 then
            return
        end
        RunService.Heartbeat:Wait()
    end
end

function Window:_buildFrame(options)
    local layout = self.Layout
    self.Gui = make("ScreenGui", {
        Name = GUI_NAME,
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        DisplayOrder = 999999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
    }, nil)
    self.Card = make("Frame", {
        Name = "Card",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(layout.Size.X, layout.Size.Y),
        BackgroundColor3 = Colors.Surface,
        Active = true,
    }, self.Gui)
    round(self.Card, 20)
    outline(self.Card, Colors.Line)
    self.Scale = make("UIScale", { Scale = 1 }, self.Card)
    make("ImageLabel", {
        Name = "Shadow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 10),
        Size = UDim2.new(1, 90, 1, 90),
        BackgroundTransparency = 1,
        Image = "rbxassetid://6014261993",
        ImageColor3 = Color3.new(0, 0, 0),
        ImageTransparency = 0.45,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450),
        ZIndex = -1,
    }, self.Card)

    local art = layout.Art
    self.Art = make("ImageLabel", {
        Name = "Art",
        Position = UDim2.fromOffset(art.X, art.Y),
        Size = UDim2.fromOffset(art.W, art.H),
        BackgroundColor3 = Colors.Raised,
        -- The running game's own icon needs no lookup.
        Image = ("rbxthumb://type=GameIcon&id=%d&w=512&h=512"):format(game.GameId),
        ScaleType = Enum.ScaleType.Crop,
    }, self.Card)
    round(self.Art, 12)

    self.Body = make("Frame", {
        Name = "Body",
        Position = UDim2.fromOffset(layout.Body.X, layout.Body.Y),
        Size = UDim2.fromOffset(layout.Body.W, layout.Body.H),
        BackgroundTransparency = 1,
    }, self.Card)

    text(self.Body, {
        Name = "Brand",
        Size = UDim2.new(1, -40, 0, 28),
        Font = Fonts.Strong,
        TextColor3 = Colors.Muted,
        Text = "ToT Nexus",
    })
    local close = button(self.Body, "quiet", "", self.Accent, {
        Name = "Close",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, 0),
        Size = UDim2.fromOffset(28, 28),
    })
    bar(close, 10, 10, 18, 18, 2, Colors.Muted)
    bar(close, 18, 10, 10, 18, 2, Colors.Muted)
    close.Activated:Connect(function()
        self:Close()
    end)

    self.Title = text(self.Body, {
        Name = "Title",
        Position = UDim2.fromOffset(0, 44),
        Size = UDim2.new(1, 0, 0, 32),
        Font = Fonts.Title,
        TextSize = 28,
        TextScaled = true,
        Text = options.Entry and options.Entry.Name or "Not supported yet",
    })
    make("UITextSizeConstraint", { MaxTextSize = 28, MinTextSize = 16 }, self.Title)
    self.Subtitle = text(self.Body, {
        Name = "Subtitle",
        Position = UDim2.fromOffset(0, 78),
        Size = UDim2.new(1, 0, 0, 20),
        TextSize = 16,
        TextColor3 = Colors.Muted,
        Text = options.Entry and options.Entry.Script or "There is no script for this game",
    })

    self.Footer = text(self.Body, {
        Name = "Version",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, -80, 0, 24),
        TextSize = 13,
        TextColor3 = Colors.Muted,
        Text = "Version " .. options.Version,
    })
end

function Window:_buildSteps()
    self.StepList = make("Frame", {
        Name = "Steps",
        Position = UDim2.fromOffset(0, 124),
        Size = UDim2.new(1, 0, 0, 104),
        BackgroundTransparency = 1,
    }, self.Body)
    local track = make("Frame", {
        Name = "Track",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 6),
        BackgroundColor3 = Colors.Raised,
    }, self.StepList)
    round(track)
    self.Fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = self.Accent }, track)
    round(self.Fill)

    self.Steps = {}
    for index = 1, STEPS do
        local row = make("Frame", {
            Position = UDim2.fromOffset(0, (index - 1) * 36),
            Size = UDim2.new(1, 0, 0, 28),
            BackgroundTransparency = 1,
        }, self.StepList)
        local badge = make("Frame", {
            Position = UDim2.fromOffset(1, 4),
            Size = UDim2.fromOffset(20, 20),
            BackgroundColor3 = Colors.Surface,
        }, row)
        round(badge)
        local ring = outline(badge, Colors.Line, 2)
        self.Steps[index] = {
            State = "waiting",
            Badge = badge,
            Ring = ring,
            Label = text(row, {
                Position = UDim2.fromOffset(34, 0),
                Size = UDim2.new(1, -90, 1, 0),
                TextSize = 16,
                TextColor3 = Colors.Muted,
                Text = index == 1 and "Connecting" or "Starting " .. self.Entry.Script,
            }),
            Time = text(row, {
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.fromScale(1, 0),
                Size = UDim2.new(0, 56, 1, 0),
                TextSize = 14,
                TextColor3 = Colors.Muted,
                TextXAlignment = Enum.TextXAlignment.Right,
                Text = "",
            }),
        }
    end
end

function Window:SetStep(index, state, label, share)
    local step = self.Steps and self.Steps[index]
    if self.Closed or not step then
        return
    end
    if label then
        step.Label.Text = label
    end
    if share and state == "active" and share ~= step.Share then
        -- The rest of this step's part of the bar, from wherever the bar is: it never goes back.
        step.Share = share
        step.From = step.From or self.Fill.Size.X.Scale
        local goal = step.From + (index / STEPS - step.From) * math.clamp(share, 0, 1)
        tween(self.Fill, 0.25, { Size = UDim2.fromScale(goal, 1) })
    end
    if step.State == state then
        return
    end
    step.State = state
    if step.Spinner then
        step.Spinner:Destroy()
        step.Spinner = nil
    end
    for _, mark in ipairs(step.Marks or {}) do
        mark:Destroy()
    end
    step.Marks = nil

    if state == "active" then
        step.Started = os.clock()
        step.Time.Text = ""
        step.Badge.BackgroundColor3 = Colors.Surface
        step.Ring.Color = self.Accent
        step.Spinner = make("UIGradient", {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0),
                NumberSequenceKeypoint.new(0.35, 0.1),
                NumberSequenceKeypoint.new(1, 0.95),
            }),
        }, step.Ring)
        TweenService:Create(step.Spinner,
            TweenInfo.new(0.9, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 }):Play()
        tween(step.Label, 0.2, { TextColor3 = Colors.Text })
        if not share then
            -- Creeps on while the step runs; only "done" fills the step's share.
            tween(self.Fill, 8, { Size = UDim2.fromScale((index - 0.25) / STEPS, 1) })
        end
    elseif state == "done" then
        step.Time.Text = ("%.1f s"):format(os.clock() - (step.Started or os.clock()))
        step.Ring.Color = self.Accent
        tween(step.Badge, 0.2, { BackgroundColor3 = self.Accent })
        step.Marks = {
            bar(step.Badge, 6, 10.5, 9, 13.5, 2, Colors.OnAccent),
            bar(step.Badge, 9, 13.5, 14.5, 7, 2, Colors.OnAccent),
        }
        tween(self.Fill, 0.35, { Size = UDim2.fromScale(index / STEPS, 1) })
    end
end

function Window:ShowError(message, retry)
    if self.Closed then
        return
    end
    self.StepList.Visible = false
    self.Footer.Visible = false
    self.Subtitle.Text = self.Entry.Script .. " did not start"
    self.Subtitle.TextColor3 = Colors.Bad

    local panel = make("Frame", {
        Name = "Error",
        Position = UDim2.fromOffset(0, 112),
        Size = UDim2.new(1, 0, 1, -112),
        BackgroundTransparency = 1,
    }, self.Body)
    text(panel, {
        Size = UDim2.new(1, 0, 1, -56),
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextColor3 = Colors.Muted,
        Text = message,
    })
    local again = button(panel, "primary", "Try again", self.Accent, {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(0.5, -5, 0, 40),
    })
    again.Activated:Connect(function()
        if self.Closed or not panel.Parent then
            return
        end
        panel:Destroy()
        self.Subtitle.Text = self.Entry.Script
        self.Subtitle.TextColor3 = Colors.Muted
        self.StepList:Destroy()
        self:_buildSteps()
        self.Footer.Visible = true
        retry()
    end)
    if type(setclipboard) == "function" then
        local copy = button(panel, "quiet", "Copy error", self.Accent, {
            AnchorPoint = Vector2.new(1, 1),
            Position = UDim2.fromScale(1, 1),
            Size = UDim2.new(0.5, -5, 0, 40),
        })
        copy.Activated:Connect(function()
            local ok = pcall(setclipboard, message)
            copy.Text = ok and "Copied" or "Could not copy"
        end)
    end
end

function Window:ShowCatalog(join)
    if self.Closed then
        return
    end
    local rowHeight, gap = 56, 8
    local list = make("ScrollingFrame", {
        Name = "Games",
        Position = UDim2.fromOffset(0, 114),
        Size = UDim2.new(1, 0, 1, -114 - 30),
        BackgroundTransparency = 1,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Colors.Muted,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        CanvasSize = UDim2.fromOffset(0, #self.Catalog * (rowHeight + gap) - gap),
    }, self.Body)
    self.CatalogIcons = {}
    for index, entry in ipairs(self.Catalog) do
        local row = make("Frame", {
            Position = UDim2.fromOffset(0, (index - 1) * (rowHeight + gap)),
            Size = UDim2.new(1, 0, 0, rowHeight),
            BackgroundColor3 = Colors.Raised,
        }, list)
        round(row, 12)
        local icon = make("ImageLabel", {
            Position = UDim2.fromOffset(8, 8),
            Size = UDim2.fromOffset(40, 40),
            BackgroundColor3 = entry.Accent,
            Image = "",
        }, row)
        round(icon, 8)
        self.CatalogIcons[index] = icon
        text(row, {
            Position = UDim2.fromOffset(58, 9),
            Size = UDim2.new(1, -58 - 72, 0, 20),
            Font = Fonts.Strong,
            Text = entry.Name,
        })
        local detail = text(row, {
            Position = UDim2.fromOffset(58, 28),
            Size = UDim2.new(1, -58 - 72, 0, 18),
            TextSize = 14,
            TextColor3 = Colors.Muted,
            Text = entry.Script,
        })
        local play = button(row, "primary", "Play", entry.Accent, {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -10, 0.5, 0),
            Size = UDim2.fromOffset(54, 34),
        })
        local joining = false
        play.Activated:Connect(function()
            if joining then
                return
            end
            joining = true
            detail.Text, detail.TextColor3 = "Joining", Colors.Muted
            join(entry, function(problem)
                joining = false
                warn("[ToT Nexus] could not join " .. entry.Name .. ": " .. tostring(problem))
                detail.Text, detail.TextColor3 = "Could not join", Colors.Bad
            end)
        end)
    end
end

function Window:SetGameName(name)
    if not self.Closed then
        self.Subtitle.Text = "No script for " .. name
    end
end

function Window:SetCatalogIcon(index, image)
    local icon = self.CatalogIcons and self.CatalogIcons[index]
    if icon and not self.Closed then
        icon.Image = image
    end
end

function Window:SetAdmin(open)
    if self.Closed then
        return
    end
    local admin = button(self.Body, "quiet", "Admin", self.Accent, {
        Name = "Admin",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -36, 0, 0),
        Size = UDim2.fromOffset(60, 28),
        TextSize = 13,
    })
    admin.Activated:Connect(open)
end

-- The card is dragged by any part of it that is not a button.
function Window:_makeDraggable()
    local grabbed, cardFrom, from
    table.insert(self.Connections, self.Card.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            grabbed, from, cardFrom = input, input.Position, self.Card.Position
        end
    end))
    table.insert(self.Connections, UserInputService.InputChanged:Connect(function(input)
        if grabbed and (input == grabbed or (input.UserInputType == Enum.UserInputType.MouseMovement
            and grabbed.UserInputType == Enum.UserInputType.MouseButton1)) then
            local moved = input.Position - from
            self.Card.Position = cardFrom + UDim2.fromOffset(moved.X, moved.Y)
        end
    end))
    table.insert(self.Connections, UserInputService.InputEnded:Connect(function(input)
        if input == grabbed or (grabbed and input.UserInputType == grabbed.UserInputType
            and input.UserInputType == Enum.UserInputType.MouseButton1) then
            grabbed = nil
        end
    end))
end

function Window:Close()
    if self.Closed then
        return
    end
    self.Closed = true
    for _, connection in ipairs(self.Connections) do
        connection:Disconnect()
    end
    self.OnClose()
    task.spawn(function()
        tween(self.Scale, 0.2, { Scale = self.Scale.Scale * 0.96 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        pcall(fade, self.Card, 1, 0, 0.2)
        self.Gui:Destroy()
    end)
end

function Window:Finish()
    task.wait(0.9) -- long enough to read the last step
    self:Close()
end

function Interface.new(options)
    local parent = (type(gethui) == "function" and gethui()) or game:GetService("CoreGui")
    local old = parent:FindFirstChild(GUI_NAME)
    if old then
        old:Destroy()
    end
    local camera = workspace.CurrentCamera
    local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
    local layout = viewport.X < viewport.Y and TALL or WIDE

    local self = setmetatable({
        Entry = options.Entry,
        Catalog = options.Catalog,
        OnClose = options.OnClose,
        Accent = options.Entry and options.Entry.Accent or Colors.Neutral,
        Layout = layout,
        Connections = {},
        Closed = false,
    }, Window)
    self:_buildFrame(options)
    if self.Entry then
        self:_buildSteps()
    end
    self:_makeDraggable()

    local function fit()
        local size = camera and camera.ViewportSize or viewport
        return math.clamp(math.min((size.X - 24) / layout.Size.X, (size.Y - 24) / layout.Size.Y), 0.5, 1)
    end
    self.Scale.Scale = fit() * 0.94
    self.Gui.Parent = parent
    tween(self.Scale, 0.45, { Scale = fit() })
    fade(self.Card, 0, 1, 0.3)
    if camera then
        table.insert(self.Connections, camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            if not self.Closed then
                self.Scale.Scale = fit()
            end
        end))
    end
    return self
end

return Interface
