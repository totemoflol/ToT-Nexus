--[[
    UI/Panel.lua
    A mini window over the window: the settings of one feature (UI/Controls/Feature) or any page of its
    own. It is as high as what is in it, up to most of the window; then it scrolls. Its cross or a press
    beside it closes it. One that is opened from another lies on it.

        local panel = Panel.new(window, {
            Title = "Make Honey",
            Note = "Turns pollen into honey when the bag is full",  -- its first line (optional)
            Switch = control,       -- a feature row: its switch is in the title bar too
            Width = 380,            -- UI px
            Wide = true,            -- two columns: page and page.Right
            Build = function(page) page:AddSlider({ ... }) end,
            From = section,         -- the card or page it is opened from (for the search)
            Unlisted = true,        -- the search leaves it out: it needs more than a press to open
        })
        panel:Open()

    What is in it is built when it is opened for the first time and kept, so a window full of features
    starts with their rows only. `page` takes every control a card takes, and

        page:Loop(name, seconds, fn)   runs while the mini window is on screen, and once when it opens
        page:Watch(flags, fn)          runs once now and whenever one of the settings changes
        page:OnClose(fn)

    Build also runs with a page that only writes the names down (page.Recording is true): that is how the
    search knows what is in a mini window nobody opened yet. So it may do nothing but add controls.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Style = require("UI/Style")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")
local Toggle = require("UI/Toggle")

local Panel = {}
Panel.__index = Panel

local WIDTH, WIDE = 380, 640
local HEADER = 42
local MOST = 0.9 -- share of the window it may take
local RISE = 8

function Panel.new(window, options)
    local self = setmetatable({
        Window = window,
        Title = options.Title,
        Note = options.Note,
        Options = options,
        From = options.From,
        Loops = {},
        Closers = {},
        IsOpen = false,
    }, Panel)
    table.insert(window.Panels, self)
    return self
end

-- The names from the tab to this one: { "Farming", "Converting", "Make Honey" }.
function Panel:Path()
    local from = self.From
    local path = from and from:Path() or {}
    table.insert(path, self.Title)
    return path
end

local function cross(button)
    for _, angle in ipairs({ 45, -45 }) do
        Create("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            BackgroundColor3 = "@SubText",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(12, 2),
            Rotation = angle,
            Parent = button,
        }, { Create.corner(1) })
    end
end

function Panel:_buildHeader(frame)
    local right = 40
    local close = Create("TextButton", {
        Name = "Close",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -4, 0, 4),
        Size = UDim2.fromOffset(34, HEADER - 8),
        Text = "",
        AutoButtonColor = false,
        Parent = frame,
    })
    cross(close)
    close.MouseButton1Click:Connect(function()
        self:Close()
    end)
    local switch = self.Options.Switch
    if switch then
        local button = Create("TextButton", {
            Name = "Power",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -right, 0, 4),
            Size = UDim2.fromOffset(Toggle.WIDTH + 12, HEADER - 8),
            Text = "",
            AutoButtonColor = false,
            Parent = frame,
        })
        self.Toggle = Toggle.new(button, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) })
        self.Toggle:Set(switch:Get())
        button.MouseButton1Click:Connect(function()
            switch:Set(not switch:Get())
        end)
        right += Toggle.WIDTH + 16
    end
    Create.text({
        Name = "Title",
        Text = self.Title,
        Font = Theme.Fonts.Bold,
        TextSize = 15,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.new(1, -14 - right, 0, HEADER),
        Parent = frame,
    })
    Create("Frame", {
        Name = "Line",
        BorderSizePixel = 0,
        BackgroundColor3 = "@SidebarDivider",
        Position = UDim2.fromOffset(0, HEADER - 1),
        Size = UDim2.new(1, 0, 0, 1),
        Parent = frame,
    })
end

-- As high as its content; the window's own size limits it.
function Panel:_fit()
    local scale = self.Window:PixelScale()
    local height = 0
    for _, page in ipairs(self.Pages) do
        height = math.max(height, page.Box.AbsoluteSize.Y / scale)
    end
    local most = math.floor(self.Window.Size.Y * MOST)
    height = math.clamp(math.ceil(height) + HEADER, HEADER + 40, most)
    if height ~= self.Height then
        self.Height = height
        self.Frame.Size = UDim2.fromOffset(self.Width, height)
    end
end

function Panel:_build()
    local window, options = self.Window, self.Options
    self.Width = math.min(options.Width or options.Wide and WIDE or WIDTH, window.Size.X - 20)
    local frame = Create("Frame", {
        Name = "Panel",
        Active = true, -- a press on it must not close it
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(self.Width, HEADER + 40),
        BackgroundColor3 = "@Section",
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = window.ClosedPanels,
    }, { Create.corner("CardCorner") })
    Style.edge(frame, 0.84)
    self.Frame = frame
    self:_buildHeader(frame)
    self.Scroll = Create("ScrollingFrame", {
        Name = "Page",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = "@Text",
        ScrollBarImageTransparency = 0.7,
        Position = UDim2.fromOffset(0, HEADER),
        Size = UDim2.new(1, -2, 1, -HEADER),
        Parent = frame,
    })
    local Section = require("UI/Section") -- it builds the rows that open panels
    local page = Section.page(self, options.Wide and 1 or nil)
    self.Pages = { page }
    if options.Wide then
        page.Right = Section.page(self, 2)
        table.insert(self.Pages, page.Right)
    end
    for _, column in ipairs(self.Pages) do
        column.Box:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
            self:_fit()
        end)
    end
    if self.Note and self.Note ~= "" then
        page:AddLabel({ Text = self.Note, Sub = true })
    end
    options.Build(page)
    self:_fit()
end

function Panel:Open()
    if self.IsOpen then
        return
    end
    if not self.Frame then
        self:_build()
    end
    self.IsOpen = true
    self:_fit()
    self.Window:OpenOverlay(function(overlay)
        self.Frame.Parent = overlay
        self.Frame.Position = UDim2.new(0.5, 0, 0.5, RISE)
        Animate.tween(self.Frame, { Position = UDim2.fromScale(0.5, 0.5) }, 0.18)
        return self.Frame
    end, function()
        self.IsOpen = false
        for _, fn in ipairs(self.Closers) do
            task.spawn(fn)
        end
        if self.From and self.From.RefreshDetails then
            self.From:RefreshDetails() -- the row may tell what was changed in here
        end
    end, true)
    self:Refresh()
end

function Panel:Close()
    if self.IsOpen then
        self.Window:CloseOverlay(self.Frame)
    end
end

-- Runs what is on a Loop now.
function Panel:Refresh()
    if self.IsOpen then
        for _, fn in ipairs(self.Loops) do
            task.spawn(fn)
        end
    end
end

-- The feature's switch changed.
function Panel:SetSwitch(value)
    if self.Toggle then
        self.Toggle:Set(value, self.IsOpen)
    end
end

function Panel:Loop(name, interval, fn)
    table.insert(self.Loops, fn)
    TaskManager:Loop(name, interval, function()
        if self.IsOpen and self.Window:IsOpen() then
            fn()
        end
    end)
end

return Panel
