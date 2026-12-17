--[[
    UI/Library.lua
    The Atlas X interface library.

    Layout and behaviour follow the readable Atlas UI code (tab handler 236,
    tooltip handler 233 and the editable UI factories) and screenshots of
    Atlas v1.0 (colours and sizes in UI/Theme.lua):
      * blue 26 px title bar with a collapse triangle; a 95 px sidebar with
        Search, a divider and the tab buttons; tab content at
        (0, 95, 0, 30) sized (1, -95, 1, -30). A split tab has two panes,
        (0.5, -47) wide, the second starting at (0.5, 48) (Atlas "<tab>2").
        Panes scroll with a hidden 5 px scroll bar and 5 px bottom padding.
      * Tab buttons are white at 0.96 transparency, 0.93 on hover and 0.85
        when selected (0.15 s Linear tweens); the name is indented by 8
        spaces with the icon in front.
      * A tab holds collapsible sections ("folders": a grey 25 px header
        with "   " .. name and a white triangle that points down when open
        and left when collapsed, turned in 0.1 s); _G.uicolor and
        _G.background work as in Atlas.
      * Controls are 20 px high and 25 px apart: Label (17 px), Button,
        check-mark toggle (Switch), Slider, Textbox, Dropdown, Modal and
        horizontal rows (AddHorizontalAlignment).
      * Hovering a control with a description shows Atlas's tooltip box in
        the bottom-right corner for 4 s.
      * The window can be resized from the bottom-right corner (Atlas
        "resize" drag, clamped to a minimum size).

    API
        local window = Library.new({ Title = "Atlas X", Version = "1.0.0" })
        local tab = window:AddTab({ Name = "Farming", Split = true })
        local section = tab:AddSection("Autofarm")              -- left column
        local other = tab:AddSection("Convert", true)           -- right column
        section:AddSwitch({ Text = "Enabled", Flag = "autofarm.enabled" })

    Each control lives in UI/Controls/<Name>.lua.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Maid = require("Core/Maid")
local Backdrop = require("UI/Backdrop")
local Style = require("UI/Style")
local Logger = require("Core/Logger")
local Env = require("Core/Env")
local Theme = require("UI/Theme")
local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Logo = require("UI/Logo")
local ClickBurst = require("UI/ClickBurst")
local Notify = require("UI/Notify")
local Pacer = require("Loading/Pacer")
local TaskManager = require("Core/TaskManager")

local Controls = {
    Label = require("UI/Controls/Label"),
    Button = require("UI/Controls/Button"),
    Switch = require("UI/Controls/Switch"),
    Slider = require("UI/Controls/Slider"),
    Textbox = require("UI/Controls/Textbox"),
    Dropdown = require("UI/Controls/Dropdown"),
    Modal = require("UI/Controls/Modal"),
    Row = require("UI/Controls/Row"),
    Missing = require("UI/Controls/Missing"),
}

local Library = {}

local Window = {}
Window.__index = Window

local Tab = {}
Tab.__index = Tab

local Section = {}
Section.__index = Section

local function tween(instance, properties, duration)
    local info = Theme.tweenInfo(duration) -- [Atlas] Linear, In
    local animation = Services.TweenService:Create(instance, info, properties)
    animation:Play()
    return animation
end
Library.tween = tween

-- Makes `frame` draggable by `handle` (mouse and touch).
local function makeDraggable(maid, handle, frame)
    local dragging, dragStart, startPosition, dragInput
    maid:Give(handle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPosition = frame.Position
            dragInput = input
        end
    end))
    maid:Give(handle.InputEnded:Connect(function(input)
        if input == dragInput or input.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = false
        end
    end))
    maid:Give(Services.UserInputService.InputChanged:Connect(function(input)
        if not dragging then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(
                startPosition.X.Scale,
                startPosition.X.Offset + delta.X,
                startPosition.Y.Scale,
                startPosition.Y.Offset + delta.Y
            )
        end
    end))
    maid:Give(Services.UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end
Library.makeDraggable = makeDraggable

-------------------------------------------------------------------------------
-- Window
-------------------------------------------------------------------------------

function Library.new(options)
    options = options or {}
    local self = setmetatable({}, Window)
    self.Maid = Maid.new()
    self.Tabs = {}
    self.Controls = {} -- search registry: { Text, Frame, Section }
    self.Visible = true
    self.ToggleKey = Enum.KeyCode.RightShift
    self.TabsByName = {}
    self.MissingFrames = {} -- Atlas features Atlas X lacks ("!" controls and folders)
    self.ShowMissing = true
    -- Optional persistence: State.get(kind, key) / State.set(kind, key, value)
    -- remembers the open tab and which folders are open (QoL).
    self.State = options.State

    local sizes = Theme.Sizes

    local gui = Create("ScreenGui", {
        Name = options.GuiName or "AtlasX",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        IgnoreGuiInset = true,
        DisplayOrder = 50,
    })
    Env.protectGui(gui)
    gui.Parent = options.Parent or Env.guiParent()
    self.Gui = self.Maid:Give(gui)

    -- [Atlas shot] dark window with a blue title bar and rounded corners.
    local main = Create("Frame", {
        Name = "Main",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(sizes.Window.X, sizes.Window.Y),
        BackgroundColor3 = Theme.Colors.Window,
        ClipsDescendants = true,
        Parent = gui,
    }, {
        Create.corner(Theme.Sizes.WindowCorner),
    })
    self.Size = sizes.Window
    self.Main = main
    -- animated theme backdrop (stars, aurora, petals...) behind everything
    self.Backdrop = Backdrop.new(main, gui, self)
    self.Maid:Give(self.Backdrop)
    Theme.addRoot(gui)
    self.Maid:Give(Theme.onApply(function(_, palette)
        self.Backdrop:Set(palette.Backdrop)
    end))
    self.Backdrop:Set(Theme.current().Backdrop)
    self:_buildChrome(gui, main)
    self.Scale = Create("UIScale", { Scale = 1, Parent = main })

    -- Title bar ---------------------------------------------------------------
    local topBar = Create("Frame", {
        Name = "TopBar",
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, sizes.TitleBarHeight),
        ZIndex = 2,
        Parent = main,
    })
    Theme.bind(topBar, "BackgroundColor3", "TopBar")
    Theme.glass(topBar, "TopBar")
    -- [Modern] the bar is a tinted gradient with a thin accent line under it
    local accentLine = Create("Frame", {
        Name = "AccentLine",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        ZIndex = 2,
        Parent = topBar,
    })
    Theme.style(topBar, function(bar, style, colors)
        if style == "Modern" then
            bar.BackgroundColor3 = Color3.new(1, 1, 1)
            local gradient = Style.gradient(bar)
            gradient.Color = ColorSequence.new(Theme.mix(colors.Window, colors.Accent, 0.36), Theme.mix(colors.Window, colors.Accent2, 0.1))
            gradient.Enabled = true
        else
            Style.disable(bar)
            bar.BackgroundColor3 = colors.TopBar
        end
    end)
    Theme.style(accentLine, function(line, style, colors)
        line.Visible = style == "Modern"
        line.BackgroundColor3 = Color3.new(1, 1, 1)
        local gradient = Style.gradient(line)
        gradient.Color = ColorSequence.new(colors.Accent, colors.Accent2)
        gradient.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.1),
            NumberSequenceKeypoint.new(0.6, 0.35),
            NumberSequenceKeypoint.new(1, 1),
        })
    end)
    Logo.create({
        Size = 22,
        ZIndex = 2,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 7, 0.5, 0),
        Parent = topBar,
    })
    local titleName = options.Title or "Atlas X"
    local titleVersion = "" -- the title is just the name (version: Config > About)
    local title = Create.text({
        Name = "Title",
        Text = titleName .. titleVersion,
        Font = Theme.Fonts.Bold,
        TextSize = sizes.TitleTextSize,
        Position = UDim2.fromOffset(35, 0),
        Size = UDim2.new(0, 200, 1, 0),
        ZIndex = 2,
        Parent = topBar,
    })
    -- [Modern] the version is dimmed next to the name
    Theme.style(title, function(label, style)
        local modern = style == "Modern" and titleVersion ~= ""
        label.RichText = modern
        label.Text = modern and (titleName .. '<font transparency="0.45">' .. titleVersion .. "</font>") or (titleName .. titleVersion)
    end)
    -- Loading progress and the running task, right-aligned and dimmed.
    self.StatusLabel = Create.text({
        Name = "Status",
        Text = "",
        TextColor3 = Theme.Colors.Text,
        TextTransparency = 0.35,
        TextSize = sizes.SmallTextSize,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -30, 0, 0),
        Size = UDim2.new(1, -250, 1, 0),
        ZIndex = 2,
        Parent = topBar,
    })
    -- [Atlas shot] the white triangle on the right collapses the window.
    local collapse = Create("TextButton", {
        Name = "Minimize",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(22, 22),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 2,
        Parent = topBar,
    })
    -- [Atlas shot] 12 x 12, centred 14 px from the right
    self.CollapseArrow = Create.triangle({
        Name = "Arrow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        ZIndex = 2,
        Parent = collapse,
    }, 12)
    self.Maid:Give(collapse.MouseButton1Click:Connect(function()
        self:SetMinimized(not self.Minimized)
    end))

    makeDraggable(self.Maid, topBar, main)

    -- Sidebar ---------------------------------------------------------------
    -- [Atlas shot] Search on top, a divider, then one button per tab: 85 x 24,
    -- 4 px apart, white at 0.96 transparency on a (30, 30, 30) strip.
    local sidebar = Create("ScrollingFrame", {
        Name = "Sidebar",
        BackgroundColor3 = Theme.Colors.Sidebar,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, sizes.TitleBarHeight),
        Size = UDim2.new(0, sizes.SidebarWidth, 1, -sizes.TitleBarHeight),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 0,
        Parent = main,
    }, {
        Create.list(sizes.SidebarButtonGap),
        Create.padding(sizes.TopBarHeight - sizes.TitleBarHeight, 5, 5, 5),
    })
    self.Sidebar = sidebar
    Theme.glass(sidebar, "Sidebar")
    -- [Modern] a faint line between the sidebar and the content
    local sideEdge = Create("Frame", {
        Name = "SidebarEdge",
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(sizes.SidebarWidth - 1, sizes.TitleBarHeight),
        Size = UDim2.new(0, 1, 1, -sizes.TitleBarHeight),
        Parent = main,
    })
    Theme.style(sideEdge, function(line, style, colors)
        line.Visible = style == "Modern"
        line.BackgroundColor3 = colors.Text
        line.BackgroundTransparency = 0.92
    end)

    local searchFrame = Create("Frame", {
        Name = "SearchBox",
        BackgroundColor3 = Theme.Colors.TabSelected,
        BackgroundTransparency = Theme.TabTransparency.Normal,
        Size = UDim2.new(1, 0, 0, sizes.SidebarButtonHeight),
        LayoutOrder = -2,
        Parent = sidebar,
    }, { Create.corner(Theme.Sizes.Corner) })
    Theme.style(searchFrame, function(frame, style, colors)
        if style == "Modern" then
            frame.BackgroundColor3 = colors.Control
            frame.BackgroundTransparency = 0.45
        else
            frame.BackgroundColor3 = colors.TabSelected
            frame.BackgroundTransparency = Theme.TabTransparency.Normal
        end
        Style.edgeOf(frame, style, colors, 0.88)
    end)
    -- magnifier: a ring and a short handle
    local lens = Create("Frame", {
        Name = "Icon",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(5, 6),
        Size = UDim2.fromOffset(9, 9),
        Parent = searchFrame,
    }, { Create.corner(5), Create.stroke(Theme.Colors.TabText, 1.5) })
    Create("Frame", {
        Name = "Handle",
        BorderSizePixel = 0,
        BackgroundColor3 = Theme.Colors.TabText,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(10, 10),
        Size = UDim2.fromOffset(5, 2),
        Rotation = 45,
        Parent = lens,
    })
    local searchBox = Create("TextBox", {
        Name = "Search",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(21, 0),
        Size = UDim2.new(1, -23, 1, 0),
        Font = Theme.Fonts.Bold,
        PlaceholderText = "Search",
        PlaceholderColor3 = Theme.Colors.TabText,
        Text = "",
        TextColor3 = Theme.Colors.Text,
        TextSize = sizes.TabTextSize,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ClearTextOnFocus = false,
        Parent = searchFrame,
    })
    self.SearchBox = searchBox
    self.Maid:Give(searchBox:GetPropertyChangedSignal("Text"):Connect(function()
        self:Filter(searchBox.Text)
    end))
    Create("Frame", {
        Name = "Divider",
        BorderSizePixel = 0,
        BackgroundColor3 = Theme.Colors.SidebarDivider,
        Size = UDim2.new(1, 0, 0, 2),
        LayoutOrder = -1,
        Parent = sidebar,
    })

    -- Content area (tabs are parented here).
    self.Content = Create("Frame", {
        Name = "Content",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(sizes.SidebarWidth, sizes.TopBarHeight),
        Size = UDim2.new(1, -sizes.SidebarWidth, 1, -sizes.TopBarHeight),
        Parent = main,
    })

    -- [QoL] tab switch: a cover in the window colour fades out over the new
    -- page while it slides up (Tab:Select).
    self.TabCover = Create("Frame", {
        Name = "TabCover",
        BorderSizePixel = 0,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 100,
        Visible = false,
        Parent = self.Content,
    })
    Theme.bind(self.TabCover, "BackgroundColor3", "Window")

    -- Overlay layer (modals) above the content.
    self.Overlay = Create("Frame", {
        Name = "Overlay",
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.45,
        Size = UDim2.fromScale(1, 1),
        Visible = false,
        ZIndex = 20,
        Parent = main,
    })

    -- Resize grip (bottom-right corner) ----------------------------------
    local grip = Create("TextButton", {
        Name = "Resize",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, 0, 1, 0),
        Size = UDim2.fromOffset(14, 14),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 30,
        Parent = main,
    })
    do
        local resizing, startMouse, startSize
        self.Maid:Give(grip.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                resizing = true
                startMouse = input.Position
                startSize = self.Size
            end
        end))
        self.Maid:Give(Services.UserInputService.InputChanged:Connect(function(input)
            if resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                local delta = input.Position - startMouse
                local scale = self.Scale.Scale > 0 and self.Scale.Scale or 1
                self:SetSize(Vector2.new(startSize.X + delta.X / scale, startSize.Y + delta.Y / scale))
            end
        end))
        self.Maid:Give(Services.UserInputService.InputEnded:Connect(function(input)
            if resizing and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                resizing = false
                if self.OnResized then
                    task.spawn(self.OnResized, self.Size)
                end
            end
        end))
    end

    Notify.attach(gui)

    -- Mobile toggle button: the Atlas X badge (UI/Logo.lua) at the top of
    -- the screen, where Atlas puts its own [Atlas shot].
    self.ToggleButton = Create("TextButton", {
        Name = "ToggleButton",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 52),
        Size = UDim2.fromOffset(48, 48),
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        ZIndex = 5,
        Parent = gui,
    })
    -- The icon sits in a holder that the click animation squashes and turns.
    self.ToggleHolder = Create("Frame", {
        Name = "IconHolder",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(1, 1),
        ZIndex = 5,
        Parent = self.ToggleButton,
    })
    self.ToggleIcon = Logo.create({ Size = 48, ZIndex = 5, Parent = self.ToggleHolder })
    makeDraggable(self.Maid, self.ToggleButton, self.ToggleButton)
    do
        -- Only toggle on a click, not at the end of a drag.
        local pressPosition
        self.Maid:Give(self.ToggleButton.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                pressPosition = input.Position
                ClickBurst.press(self.ToggleHolder)
            end
        end))
        self.Maid:Give(self.ToggleButton.InputEnded:Connect(function(input)
            if pressPosition and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                if (input.Position - pressPosition).Magnitude < 8 then
                    self:SetVisible(not self.Visible)
                    ClickBurst.release(self.ToggleHolder, self.Visible, self.ToggleTheme)
                else
                    ClickBurst.settle(self.ToggleHolder) -- dragged: no show
                end
                pressPosition = nil
            end
        end))
    end

    -- Keyboard toggle.
    self.Maid:Give(Services.UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed then
            return
        end
        if input.KeyCode == self.ToggleKey then
            self:SetVisible(not self.Visible)
        elseif self.StopKey and input.KeyCode == self.StopKey and self.OnStopKey then
            task.spawn(self.OnStopKey)
        end
    end))

    -- Fit small screens (phones): shrink the window to the viewport.
    self.UserScale = 1
    local camera = workspace.CurrentCamera
    if camera then
        self.Maid:Give(camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            self:UpdateScale()
        end))
    end
    self:UpdateScale()

    return self
end

-- [Modern] a soft shadow under the window and a thin border whose accent
-- shine slowly turns. Classic (Atlas Blue) shows neither.
local SHADOW_IMAGE = "rbxassetid://6014261993" -- 500 x 500 blurred square
local SHADOW_SLICE = Rect.new(49, 49, 450, 450)
local SHADOW_SPREAD = 26 -- px the shadow reaches past the window

function Window:_buildChrome(gui, main)
    local shadow = Create("ImageLabel", {
        Name = "Shadow",
        BackgroundTransparency = 1,
        Image = SHADOW_IMAGE,
        ImageColor3 = Color3.new(0, 0, 0),
        ImageTransparency = 0.55,
        ScaleType = Enum.ScaleType.Slice,
        SliceCenter = SHADOW_SLICE,
        ZIndex = 0,
        Visible = false,
        Parent = gui,
    })
    self.Shadow = shadow
    local function place()
        local position, size = main.AbsolutePosition, main.AbsoluteSize
        shadow.Position = UDim2.fromOffset(position.X - SHADOW_SPREAD, position.Y - SHADOW_SPREAD + 4)
        shadow.Size = UDim2.fromOffset(size.X + SHADOW_SPREAD * 2, size.Y + SHADOW_SPREAD * 2)
        shadow.Visible = main.Visible and Theme.isModern()
    end
    self.Maid:Give(main:GetPropertyChangedSignal("AbsolutePosition"):Connect(place))
    self.Maid:Give(main:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
    self.Maid:Give(main:GetPropertyChangedSignal("Visible"):Connect(place))

    local border = Style.stroke(main)
    local shine = Style.gradient(border)
    local shineAnimated = true -- off in Lite Mode
    local spin
    Theme.style(main, function(_, style, colors)
        place()
        if style ~= "Modern" then
            border.Enabled = false
            if spin then
                spin:Cancel()
                spin = nil
            end
            return
        end
        border.Enabled = true
        border.Thickness = 1
        border.Color = Color3.new(1, 1, 1)
        border.Transparency = 0
        shine.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, colors.Accent),
            ColorSequenceKeypoint.new(0.5, colors.Text),
            ColorSequenceKeypoint.new(1, colors.Accent2),
        })
        shine.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.35),
            NumberSequenceKeypoint.new(0.5, 0.88),
            NumberSequenceKeypoint.new(1, 0.35),
        })
        if not spin and shineAnimated then
            shine.Rotation = 0
            spin = Services.TweenService:Create(shine, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 })
            spin:Play()
        end
    end)
    -- Lite Mode: the border's turning shine stops (and starts again when off).
    self.SetBorderAnimated = function(_, animated)
        shineAnimated = animated
        if not animated and spin then
            spin:Cancel()
            spin = nil
        elseif animated and not spin and border.Enabled then
            spin = Services.TweenService:Create(shine, TweenInfo.new(14, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = 360 })
            spin:Play()
        end
    end
    self.Maid:Give(function()
        if spin then
            spin:Cancel()
        end
    end)
end

function Window:UpdateScale()
    local camera = workspace.CurrentCamera
    local fit = 1
    if camera then
        local viewport = camera.ViewportSize
        local size = self.Size or Theme.Sizes.Window
        if viewport.X > 0 and viewport.Y > 0 then
            fit = math.min(1, (viewport.X - 20) / size.X, (viewport.Y - 20) / size.Y)
        end
    end
    self.Scale.Scale = math.max(0.4, fit * self.UserScale)
end

function Window:SetUserScale(scale)
    self.UserScale = math.clamp(scale, 0.5, 1.5)
    self:UpdateScale()
end

-- Lite Mode for the window: no turning logo rings, no turning border shine
-- (the animated background follows ui.animatedbg and Lite, see Tabs/Special).
function Window:SetLite(enabled)
    Logo.Still = enabled == true
    if self.SetBorderAnimated then
        self:SetBorderAnimated(enabled ~= true)
    end
end

function Window:SetVisible(visible)
    self.Visible = visible
    self.Main.Visible = visible
    self:HideTooltip()
    if visible and self.SelectedTab then
        self.SelectedTab:_refresh()
    end
end

-- Optional key that flips Stop Everything (QoL). nil or "None" clears it.
function Window:SetStopKey(keyName)
    if keyName == nil or keyName == "" or keyName == "None" then
        self.StopKey = nil
        return true
    end
    local ok, keyCode = pcall(function()
        return Enum.KeyCode[keyName]
    end)
    if ok and keyCode then
        self.StopKey = keyCode
        return true
    end
    return false
end

-- Missing Atlas features ("!" controls and folders) -------------------------
function Window:_trackMissing(frame)
    table.insert(self.MissingFrames, frame)
    if not self.ShowMissing then
        frame.Visible = false
    end
end

-- Shows or hides every "!" control and folder (Debug > Show Missing Features).
function Window:SetShowMissing(show)
    self.ShowMissing = show ~= false
    for _, frame in ipairs(self.MissingFrames) do
        if frame.Parent then
            frame.Visible = self.ShowMissing
        end
    end
    if self.SearchBox and self.SearchBox.Text ~= "" then
        self:Filter(self.SearchBox.Text)
    end
end

function Window:_isMissing(frame)
    return frame:GetAttribute("Missing") ~= nil
end

-- [Atlas shot] the title bar triangle points down while open and left
-- while the window is collapsed to its title bar.
function Window:SetMinimized(minimized)
    self.Minimized = minimized
    local height = minimized and Theme.Sizes.TitleBarHeight or self.Size.Y
    tween(self.Main, { Size = UDim2.fromOffset(self.Size.X, height) }, 0.2)
    tween(self.CollapseArrow, { Rotation = minimized and 90 or 0 }, Theme.SectionTweenTime)
end

-- Window size in pixels (before UI scale), clamped to Theme.Sizes.MinWindow.
function Window:SetSize(size)
    local minimum = Theme.Sizes.MinWindow
    size = Vector2.new(math.max(math.floor(size.X), minimum.X), math.max(math.floor(size.Y), minimum.Y))
    self.Size = size
    if not self.Minimized then
        self.Main.Size = UDim2.fromOffset(size.X, size.Y)
    end
    self:UpdateScale()
end

function Window:SetToggleKey(keyName)
    local ok, keyCode = pcall(function()
        return Enum.KeyCode[keyName]
    end)
    if ok and keyCode then
        self.ToggleKey = keyCode
        return true
    end
    return false
end

-- The picture on the toggle button: a name from Logo.Icons ("Atlas X" or any of the game's bees, "Windy Bee" ...).
function Window:SetToggleIcon(name)
    if self.ToggleIconName == name and self.ToggleIcon and self.ToggleIcon.Parent then
        return
    end
    if self.ToggleIcon then
        self.ToggleIcon:Destroy()
    end
    self.ToggleIconName = name
    self.ToggleTheme = Logo.themeFor(name) -- the click effect of this icon (nil = the Atlas X badge)
    self.ToggleIcon = Logo.createIcon(name, { Size = 48, ZIndex = 5, Parent = self.ToggleHolder })
end

function Window:SetToggleButtonVisible(visible)
    self.ToggleButton.Visible = visible
end

function Window:SetStatus(text)
    self.StatusLabel.Text = tostring(text or "")
end

function Window:Notify(title, text, duration)
    Notify.show(title, text, duration)
end

--[[
    [Atlas] tooltip (handler 233): a dark box in the bottom-right corner of
    the window with the control's name and its description. A new tooltip
    replaces the old one; each disappears after 4 s. `source` (optional) is the
    "?" button that asked for it, so that pressing it again hides the box.
]]
function Window:ShowTooltip(title, text, source)
    if text == nil then
        title, text = "", title -- ShowTooltip(text)
    end
    if not text or text == "" then
        return
    end
    self:HideTooltip()
    text = tostring(text)
    local _, lines = string.gsub(text, "\n", " ")
    local box = Create("Frame", {
        Name = "Tooltip",
        BackgroundColor3 = Theme.Colors.Tooltip,
        BackgroundTransparency = 0.3,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -8, 1, -8),
        Size = UDim2.fromOffset(lines ~= 2 and 250 or 270, lines == 2 and 80 or 60),
        AutomaticSize = Enum.AutomaticSize.Y, -- long Atlas X descriptions wrap instead of overflowing
        ZIndex = 40,
        Parent = self.Main,
    }, { Create.corner(Theme.Sizes.Corner), Create.padding(0, 0, 8, 7) })
    Create.text({
        Name = "Title",
        Text = tostring(title or ""),
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        TextColor3 = Theme.Colors.Text,
        Position = UDim2.fromOffset(10, lines > 0 and 7.5 or 10),
        Size = UDim2.fromOffset(230, 20),
        ZIndex = 41,
        Parent = box,
    })
    Create.text({
        Name = "Description",
        Text = text,
        Font = Theme.Fonts.Regular,
        TextSize = 13,
        TextColor3 = Theme.Colors.Text,
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        Position = UDim2.fromOffset(10, lines == 2 and 37.5 or (lines == 1 and 27.5 or 30)),
        Size = UDim2.fromOffset(230, 20),
        AutomaticSize = Enum.AutomaticSize.Y,
        ZIndex = 41,
        Parent = box,
    })
    self.Tooltip = box
    self.TooltipSource = source
    task.delay(4, function()
        if box.Parent then
            box:Destroy()
        end
        if self.Tooltip == box then
            self.Tooltip = nil
            self.TooltipSource = nil
        end
    end)
end

function Window:HideTooltip()
    if self.Tooltip then
        self.Tooltip:Destroy()
        self.Tooltip = nil
    end
    self.TooltipSource = nil
end

-- Hides every control whose label does not contain `query`. [QoL] Tabs with
-- matches show how many on their button, and when the open tab has none
-- the first tab that does is opened.
function Window:Filter(query)
    query = string.lower(query or "")
    local sectionHasMatch = {}
    local tabMatches = {}
    for _, entry in ipairs(self.Controls) do
        if entry.Frame.Parent then
            local missing = self:_isMissing(entry.Frame)
            local match = query == ""
                or string.find(string.lower(entry.Text), query, 1, true) ~= nil
                or string.find(string.lower(entry.Section.Name), query, 1, true) ~= nil
            if missing and not self.ShowMissing then
                match = false
            end
            entry.Frame.Visible = match
            if match then
                sectionHasMatch[entry.Section] = true
                tabMatches[entry.Section.Tab] = (tabMatches[entry.Section.Tab] or 0) + 1
            end
        end
    end
    local firstTab
    for _, tab in ipairs(self.Tabs) do
        for _, section in ipairs(tab.Sections) do
            local visible = query == "" or sectionHasMatch[section] == true
            if section.Missing and not self.ShowMissing then
                visible = false
            end
            section.Frame.Visible = visible
            if query ~= "" and sectionHasMatch[section] and section.Collapsed then
                section:SetCollapsed(false, true)
            end
        end
        local count = tabMatches[tab] or 0
        tab.Count.Text = (query ~= "" and count > 0) and tostring(count) or ""
        if query ~= "" and count > 0 and not firstTab then
            firstTab = tab
        end
    end
    if query ~= "" and firstTab and not tabMatches[self.SelectedTab] then
        firstTab:Select(true)
    end
end

function Window:Destroy()
    self.Maid:Clean()
end

-------------------------------------------------------------------------------
-- Tabs
-------------------------------------------------------------------------------

-- [Atlas] tab page: ScrollingFrame with a hidden 5 px scroll bar,
-- automatic canvas height and 5 px bottom padding. [Atlas shot] folders are
-- 5 px apart; the left pane's folders start 5 px in, the right pane's 3 px.
local function makeColumn(name, position, size, parent, paddingLeft, paddingRight)
    return Create("ScrollingFrame", {
        Name = name,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Position = position,
        Size = size,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 5,
        ScrollBarImageTransparency = 1,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        VerticalScrollBarInset = Enum.ScrollBarInset.None,
        Parent = parent,
    }, {
        Create.list(Theme.Sizes.SectionGap),
        Create.padding(1, paddingRight or 3, 5, paddingLeft or 5),
    })
end

--[[
    options:
        Name     tab title
        Split    true = two columns (sections choose a column)
        Selected true = open this tab (first tab is selected automatically)
        Custom   true = no columns; build your own content in tab.Frame
]]
-- [Loading] Creates the sidebar button and the empty page of a tab without
-- building its contents, so the whole sidebar appears at once. AddTab with
-- the same name later fills it in.
function Window:ReserveTab(options)
    local tab = self:_createTab(options)
    tab.Built = false
    tab.Placeholder = Create.text({
        Name = "Loading",
        Text = "Loading " .. options.Name .. "...",
        TextColor3 = Theme.Colors.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        Parent = tab.Frame,
    })
    return tab
end

function Window:AddTab(options)
    local reserved = self.TabsByName[options.Name]
    if reserved and not reserved.Built then
        reserved.Built = true
        if reserved.Placeholder then
            reserved.Placeholder:Destroy()
            reserved.Placeholder = nil
        end
        return reserved
    end
    local tab = self:_createTab(options)
    tab.Built = true
    return tab
end

function Window:_createTab(options)
    Pacer.step() -- [load spread] the tab counts as one UI op
    local tab = setmetatable({}, Tab)
    tab.Window = self
    tab.Name = options.Name
    tab.Sections = {}
    tab.Refreshers = {}

    -- [Atlas] / [Atlas shot] tab button: white at 0.96 transparency,
    -- GothamBold 12. Atlas X shows the name only (no letter icon in front).
    local button = Create("TextButton", {
        Name = options.Name,
        BackgroundColor3 = Theme.Colors.TabSelected,
        BackgroundTransparency = Theme.TabTransparency.Normal,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.SidebarButtonHeight),
        Font = Theme.Fonts.Bold,
        Text = options.Name,
        TextColor3 = Theme.Colors.TabText,
        TextSize = Theme.Sizes.TabTextSize,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        AutoButtonColor = false,
        LayoutOrder = #self.Tabs + 1,
        Parent = self.Sidebar,
    }, { Create.corner(Theme.Sizes.Corner), Create.padding(0, 0, 0, Theme.Sizes.TabTextInset) })
    -- [QoL] search result count
    tab.Count = Create.text({
        Name = "Count",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.SmallTextSize,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -5, 0, 0),
        Size = UDim2.new(0, 24, 1, 0),
        Parent = button,
    })
    Theme.bind(tab.Count, "TextColor3", "Text")
    -- [Modern] a short accent pill left of the selected tab's name
    tab.Indicator = Create("Frame", {
        Name = "Indicator",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, -Theme.Sizes.TabTextInset + 2, 0.5, 0),
        Size = UDim2.fromOffset(3, 12),
        Visible = false,
        ZIndex = 2,
        Parent = button,
    }, { Create.corner(2) })
    Theme.style(tab.Indicator, function(pill, _, colors)
        pill.BackgroundColor3 = Color3.new(1, 1, 1)
        local gradient = Style.gradient(pill)
        gradient.Color = ColorSequence.new(colors.Accent2, colors.Accent)
        gradient.Rotation = 90
    end)
    Theme.style(button, function(target, style, colors)
        if style == "Modern" then
            target.BackgroundColor3 = Color3.new(1, 1, 1)
            local gradient = Style.gradient(target)
            gradient.Color = ColorSequence.new(colors.Accent, Theme.mix(colors.Accent2, colors.Window, 0.5))
            gradient.Rotation = 0
            gradient.Enabled = true
        else
            Style.disable(target)
            target.BackgroundColor3 = colors.TabSelected
        end
        tab:_paint()
    end)
    Style.shieldText(button) -- the tab's gradient must not tint its name
    tab.Button = button
    tab.Label = button

    local frame = Create("Frame", {
        Name = "Tab_" .. options.Name,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Visible = false,
        Parent = self.Content,
    })
    tab.Frame = frame

    if not options.Custom then
        if options.Split then
            -- [Atlas] panes (0.5, -47) wide at x = 95 and x = (0.5, 48) of the
            -- window; inside the content area (which starts at x = 95) that is
            -- (0.5, 0.5) wide at x = 0 and x = (0.5, 0.5).
            tab.Left = makeColumn("Left", UDim2.new(), UDim2.new(0.5, 0.5, 1, 0), frame, 5, 3)
            tab.Right = makeColumn("Right", UDim2.new(0.5, 0.5, 0, 0), UDim2.new(0.5, 0.5, 1, 0), frame, 3, 4)
        else
            tab.Left = makeColumn("Page", UDim2.new(), UDim2.fromScale(1, 1), frame, 5, 4)
        end
        tab.Page = tab.Left
    end

    -- [Atlas] atlasCreateHoverHighlightHandler / atlasCreateHoverFadeHandler
    self.Maid:Give(button.MouseEnter:Connect(function()
        if self.SelectedTab ~= tab then
            tween(button, { BackgroundTransparency = Theme.TabTransparency.Hover })
        end
    end))
    self.Maid:Give(button.MouseLeave:Connect(function()
        if self.SelectedTab ~= tab then
            tween(button, { BackgroundTransparency = Theme.TabTransparency.Normal })
        end
    end))
    self.Maid:Give(button.MouseButton1Click:Connect(function()
        tab:Select(true)
        if self.State then
            self.State.set("tab", "selected", tab.Name)
        end
    end))

    table.insert(self.Tabs, tab)
    self.TabsByName[options.Name] = tab
    if options.Selected or #self.Tabs == 1 then
        tab:Select()
    end
    return tab
end

-- [Atlas] atlasSwitchSelectedTab: hide the old page, fade the old button
-- to 0.96, highlight the new one at 0.85 and show its page.
local TAB_SLIDE = 10 -- px a page rises while it fades in
local TAB_COVER_START = 0.25 -- cover transparency when a page starts to appear
local TAB_TIME = 0.22

-- `animate` (a click, a search jump): the new page slides up and fades in.
function Tab:Select(animate)
    local window = self.Window
    if window.SelectedTab == self then
        return
    end
    local previous = window.SelectedTab
    for _, other in ipairs(window.Tabs) do
        local selected = other == self
        other.Frame.Visible = selected
        if not selected then
            other.Frame.Position = UDim2.new()
        end
        if selected or other == previous then
            tween(other.Button, { BackgroundTransparency = selected and Theme.TabTransparency.Selected or Theme.TabTransparency.Normal })
        end
        if other.Indicator then
            other.Indicator.Visible = selected and Theme.isModern()
        end
    end
    window.SelectedTab = self

    if animate and previous and window.Visible then
        window.TabAnimation = (window.TabAnimation or 0) + 1
        local token = window.TabAnimation
        for _, running in ipairs(window.TabTweens or {}) do
            running:Cancel()
        end
        local cover = window.TabCover
        cover.BackgroundTransparency = TAB_COVER_START
        cover.Visible = true
        self.Frame.Position = UDim2.fromOffset(0, TAB_SLIDE)
        local slide = Animate.tween(self.Frame, { Position = UDim2.new() }, TAB_TIME)
        local fade = Animate.tween(cover, { BackgroundTransparency = 1 }, TAB_TIME)
        window.TabTweens = { slide, fade }
        fade.Completed:Connect(function(playback)
            if playback == Enum.PlaybackState.Completed and window.TabAnimation == token then
                cover.Visible = false
            end
        end)
    end

    if not self.Built and window.OnTabRequested then
        task.spawn(window.OnTabRequested, self) -- [Loading] build this tab next
    end
    self:_refresh()
end

-- Sets the tab button's look for its state right away (after a theme
-- change).
function Tab:_paint()
    local selected = self.Window.SelectedTab == self
    if self.Button then
        self.Button.BackgroundTransparency = selected and Theme.TabTransparency.Selected or Theme.TabTransparency.Normal
    end
    if self.Indicator then
        self.Indicator.Visible = selected and Theme.isModern()
    end
end

-- [Loading] status loops: `fn` runs every `interval` seconds, but only while
-- this tab is open and the window is shown, and once right away when the
-- tab is opened.
function Tab:Loop(name, interval, fn)
    table.insert(self.Refreshers, fn)
    TaskManager:Loop(name, interval, function()
        if self.Frame.Visible and self.Window.Visible then
            fn()
        end
    end)
end

function Tab:_refresh()
    for _, fn in ipairs(self.Refreshers) do
        task.spawn(fn)
    end
end

-- Creates a section ("folder"). `right` puts it in the right column of a
-- split tab; `collapsed` starts it closed (Atlas starts most folders closed).
--
-- options.Missing marks a folder Atlas X does not have yet: " !" after its
-- name. [QoL] a folder opened or closed by the user stays that way next time.
function Tab:AddSection(name, right, collapsed, options)
    Pacer.step() -- [load spread] pace section creation
    options = options or {}
    local column = (right and self.Right) or self.Left
    local section = setmetatable({}, Section)
    section.Name = name
    section.Tab = self
    section.Missing = options.Missing == true
    section.StateKey = self.Name .. "/" .. name
    local window = self.Window
    if window.State then
        local stored = window.State.get("folder", section.StateKey)
        if stored ~= nil then
            collapsed = stored == true
        end
    end
    section.Window = self.Window
    section.Collapsed = false

    -- [Atlas] folder: _G.background gives it 0.4 transparency, _G.uicolor
    -- recolours its header. [Atlas shot] a (42, 42, 42) header bar with the
    -- title in grey GothamBold 14 and a white triangle on the right, over a
    -- (27, 27, 29) body; no underline.
    local uicolor, background = Theme.atlasOverrides()
    local frame = Create("Frame", {
        Name = "Section_" .. name,
        BackgroundColor3 = Theme.Colors.Section,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = column,
    }, {
        Create.corner(Theme.Sizes.Corner),
        Create.list(0),
    })
    Theme.glass(frame, "Section", background and 0.4 or 0)
    section.Frame = frame

    local header = Create("TextButton", {
        Name = "TextButton",
        BackgroundColor3 = uicolor or Theme.Colors.SectionHeader,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.SectionHeaderHeight),
        Font = Theme.Fonts.Bold,
        Text = Theme.Sizes.TextIndent .. name .. (section.Missing and Controls.Missing.MARK or ""), -- [Atlas] "   " .. name
        TextColor3 = Theme.Colors.SubText,
        TextSize = Theme.Sizes.TextSize,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = false,
        LayoutOrder = 1,
        Parent = frame,
    }, { Create.corner(Theme.Sizes.Corner) })
    section.Header = header
    Style.shieldText(header) -- the header wash fades toward transparent: keep the title out of it
    -- squares off the header's bottom corners while the folder is open
    local fill = Create("Frame", {
        Name = "Fill",
        BorderSizePixel = 0,
        BackgroundColor3 = header.BackgroundColor3,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 0, 1, 0),
        Size = UDim2.new(1, 0, 0, Theme.Sizes.Corner),
        Parent = header,
    })
    section.HeaderFill = fill
    -- [Modern] glass card with a fine edge; the header is a soft accent
    -- wash with a thin line under it and an accent pill before the name.
    Style.edge(frame, 0.9)
    local divider = Create("Frame", {
        Name = "Divider",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        Parent = fill,
    })
    local pill = Create("Frame", {
        Name = "Pill",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 6, 0.5, 0),
        Size = UDim2.fromOffset(3, 12),
        ZIndex = 2,
        Parent = header,
    }, { Create.corner(2) })
    Theme.style(header, function(target, style, colors)
        local modern = style == "Modern"
        if modern then
            target.BackgroundColor3 = colors.Accent
            local gradient = Style.gradient(target)
            gradient.Color = ColorSequence.new(Color3.new(1, 1, 1))
            gradient.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0.8),
                NumberSequenceKeypoint.new(0.55, 0.95),
                NumberSequenceKeypoint.new(1, 1),
            })
            gradient.Enabled = true
        else
            Style.disable(target)
            target.BackgroundColor3 = uicolor or colors.SectionHeader
        end
        fill.BackgroundColor3 = target.BackgroundColor3
        fill.BackgroundTransparency = modern and 1 or 0
        divider.Visible = modern
        divider.BackgroundColor3 = colors.Text
        divider.BackgroundTransparency = 0.9
        pill.Visible = modern
        pill.BackgroundColor3 = Color3.new(1, 1, 1)
        local pillGradient = Style.gradient(pill)
        pillGradient.Color = ColorSequence.new(colors.Accent2, colors.Accent)
        pillGradient.Rotation = 90
    end)
    -- [Atlas shot] a 12 x 12 white triangle centred 15 px from the right
    local arrow = Create.triangle({
        Name = "Arrow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(1, -15, 0.5, 0),
        Rotation = 0, -- down = open; 90 (pointing left) = collapsed
        ZIndex = 2,
        Parent = header,
    }, 12)
    section.Arrow = arrow

    local padding = Theme.Sizes.SectionPadding
    local box = Create("Frame", {
        Name = "Box",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
        Parent = frame,
    }, {
        Create.list(Theme.Sizes.ControlGap),
        Create.padding(padding.Top, padding.Right, padding.Bottom, padding.Left),
    })
    section.Box = box

    self.Window.Maid:Give(header.MouseButton1Click:Connect(function()
        section:SetCollapsed(not section.Collapsed)
    end))

    table.insert(self.Sections, section)
    if section.Missing then
        frame:SetAttribute("Missing", name)
        window:_trackMissing(frame)
    end
    if collapsed then
        section.Collapsed = true
        box.Visible = false
        fill.Visible = false
        arrow.Rotation = 90
    end
    return section
end
Tab.AddFolder = Tab.AddSection -- Atlas name

-------------------------------------------------------------------------------
-- Sections
-------------------------------------------------------------------------------

-- [Atlas] atlasToggleCollapsibleSection: hide the contents and turn the
-- arrow in 0.1 s; a collapsed folder is 25 px high. [Atlas shot] the
-- triangle points down while open and left while collapsed.
-- `temporary` (search) does not remember the change.
function Section:SetCollapsed(collapsed, temporary)
    self.Collapsed = collapsed
    if temporary then
        -- search opening a folder: no animation
        Animate.set(self.Box, not collapsed)
        self.HeaderFill.Visible = not collapsed
    elseif collapsed then
        -- [QoL] the folder folds shut; the header keeps its square bottom
        -- corners until it is closed
        Animate.reveal(self.Box, false, function()
            if self.Collapsed then
                self.HeaderFill.Visible = false
            end
        end)
    else
        self.HeaderFill.Visible = true
        Animate.reveal(self.Box, true)
    end
    Animate.tween(self.Arrow, { Rotation = collapsed and 90 or 0 }, Theme.SectionTweenTime * 2)
    local state = self.Window.State
    if state and not temporary then
        state.set("folder", self.StateKey, collapsed)
    end
end

-- Registers a control for search and tooltips (used by UI/Controls/*).
function Section:_register(frame, text)
    -- A description is shown only by the control's "?" button (UI/Controls/Info), never by
    -- hovering or tapping the control: turning a switch on must not pop it up.
    table.insert(self.Window.Controls, { Text = tostring(text or ""), Frame = frame, Section = self })
end

function Section:AddLabel(textOrOptions)
    Pacer.step()
    return Controls.Label(self, type(textOrOptions) == "table" and textOrOptions or { Text = textOrOptions })
end

function Section:AddButton(options)
    Pacer.step()
    return Controls.Button(self, options)
end

function Section:AddSwitch(options)
    Pacer.step()
    return Controls.Switch(self, options)
end
Section.AddToggle = Section.AddSwitch

function Section:AddSlider(options)
    Pacer.step()
    return Controls.Slider(self, options)
end

function Section:AddTextbox(options)
    Pacer.step()
    return Controls.Textbox(self, options)
end

function Section:AddDropdown(options)
    Pacer.step()
    return Controls.Dropdown(self, options)
end

function Section:AddModal(options)
    Pacer.step()
    return Controls.Modal(self, options)
end

function Section:AddRow()
    Pacer.step()
    return Controls.Row(self)
end

-- An Atlas control Atlas X does not have yet (see UI/Controls/Missing.lua).
function Section:AddMissing(kind, name, options)
    Pacer.step()
    return Controls.Missing.build(self, kind, name, options)
end
Section.AddHorizontalAlignment = Section.AddRow -- Atlas name

Library.Window = Window
Library.Tab = Tab
Library.Section = Section
Library.Notify = Notify.show
Library.Logger = Logger

return Library
