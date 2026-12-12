--[[
    UI/Library.lua
    The Atlas X interface library.

    Layout and behaviour follow the readable Atlas UI code (tab handler 236,
    tooltip handler 233 and the editable UI factories):
      * 30 px top bar, 95 px tab sidebar on the left; tab content at
        (0, 95, 0, 30) sized (1, -95, 1, -30). A split tab has two panes,
        (0.5, -47) wide, the second starting at (0.5, 48) (Atlas "<tab>2").
        Panes scroll with a hidden 5 px scroll bar and 5 px bottom padding.
      * Tab buttons are white at 0.96 transparency, 0.93 on hover and 0.85
        when selected (0.15 s Linear tweens); the name is indented by 8
        spaces with the icon in front.
      * A tab holds collapsible sections ("folders": "   " .. name header,
        a 25 px collapsed height, an arrow that turns between 90 and 180
        degrees in 0.1 s); _G.uicolor and _G.background work as in Atlas.
      * Controls are 20 px high and 25 px apart: Label (17 px), Button,
        check-mark toggle (Switch), Slider, Textbox, Dropdown, Modal and
        horizontal rows (AddHorizontalAlignment).
      * Hovering a control with a description shows Atlas's tooltip box in
        the bottom-right corner for 4 s.
      * The window can be resized from the bottom-right corner (Atlas
        "resize" drag, clamped to a minimum size).

    API
        local window = Library.new({ Title = "Atlas X", Version = "1.0.0" })
        local tab = window:AddTab({ Name = "Farming", Icon = "F", Split = true })
        local section = tab:AddSection("Autofarm")              -- left column
        local other = tab:AddSection("Convert", true)           -- right column
        section:AddSwitch({ Text = "Enabled", Flag = "autofarm.enabled" })

    Each control lives in UI/Controls/<Name>.lua.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Maid = require("Core/Maid")
local Logger = require("Core/Logger")
local Env = require("Core/Env")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Notify = require("UI/Notify")
local Pacer = require("Loading/Pacer")

local Controls = {
    Label = require("UI/Controls/Label"),
    Button = require("UI/Controls/Button"),
    Switch = require("UI/Controls/Switch"),
    Slider = require("UI/Controls/Slider"),
    Textbox = require("UI/Controls/Textbox"),
    Dropdown = require("UI/Controls/Dropdown"),
    Modal = require("UI/Controls/Modal"),
    Row = require("UI/Controls/Row"),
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

    local main = Create("Frame", {
        Name = "Main",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(sizes.Window.X, sizes.Window.Y),
        BackgroundColor3 = Theme.Colors.Window,
        ClipsDescendants = true,
        Parent = gui,
    }, {
        Create.corner(6),
        Create.stroke(Theme.Colors.Stroke),
    })
    self.Size = sizes.Window
    self.Main = main
    self.Scale = Create("UIScale", { Scale = 1, Parent = main })

    -- Top bar ---------------------------------------------------------------
    local topBar = Create("Frame", {
        Name = "TopBar",
        BackgroundColor3 = Theme.Colors.TopBar,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, sizes.TopBarHeight),
        Parent = main,
    })
    Create.text({
        Name = "Title",
        Text = options.Title or "Atlas X",
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(0, 70, 1, 0),
        Parent = topBar,
    })
    self.StatusLabel = Create.text({
        Name = "Status",
        Text = options.Version and ("v" .. options.Version) or "",
        TextColor3 = Theme.Colors.SubText,
        TextSize = sizes.SmallTextSize,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(84, 0),
        Size = UDim2.new(1, -330, 1, 0),
        Parent = topBar,
    })

    -- Search box (filters controls by label text, Atlas "search box over control list").
    local searchBox = Create("TextBox", {
        Name = "Search",
        BackgroundColor3 = Theme.Colors.Control,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -62, 0.5, 0),
        Size = UDim2.fromOffset(160, 20),
        Font = Theme.Fonts.Regular,
        PlaceholderText = "Search...",
        PlaceholderColor3 = Theme.Colors.SubText,
        Text = "",
        TextColor3 = Theme.Colors.Text,
        TextSize = sizes.SmallTextSize + 1,
        ClearTextOnFocus = false,
        Parent = topBar,
    }, { Create.corner(4), Create.padding(0, 6, 0, 6) })
    self.Maid:Give(searchBox:GetPropertyChangedSignal("Text"):Connect(function()
        self:Filter(searchBox.Text)
    end))

    local function topButton(name, text, offset, callback)
        local button = Create("TextButton", {
            Name = name,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, offset, 0.5, 0),
            Size = UDim2.fromOffset(22, 20),
            BackgroundColor3 = Theme.Colors.Control,
            BackgroundTransparency = 1,
            Font = Theme.Fonts.Bold,
            Text = text,
            TextColor3 = Theme.Colors.SubText,
            TextSize = 14,
            AutoButtonColor = false,
            Parent = topBar,
        }, { Create.corner(4) })
        self.Maid:Give(button.MouseEnter:Connect(function()
            tween(button, { BackgroundTransparency = 0 })
        end))
        self.Maid:Give(button.MouseLeave:Connect(function()
            tween(button, { BackgroundTransparency = 1 })
        end))
        self.Maid:Give(button.MouseButton1Click:Connect(callback))
        return button
    end
    topButton("Hide", "-", -32, function()
        self:SetVisible(false)
        Notify.show("Atlas X", "Hidden. Press " .. self.ToggleKey.Name .. " or the AX button to reopen.", 3)
    end)
    topButton("Minimize", "_", -8, function()
        self:SetMinimized(not self.Minimized)
    end)

    makeDraggable(self.Maid, topBar, main)

    -- Sidebar ---------------------------------------------------------------
    local sidebar = Create("ScrollingFrame", {
        Name = "Sidebar",
        BackgroundColor3 = Theme.Colors.Sidebar,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, sizes.TopBarHeight),
        Size = UDim2.new(0, sizes.SidebarWidth, 1, -sizes.TopBarHeight),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 0,
        Parent = main,
    }, {
        Create.list(3),
        Create.padding(5, 5, 5, 5),
    })
    self.Sidebar = sidebar

    -- Content area (tabs are parented here).
    self.Content = Create("Frame", {
        Name = "Content",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(sizes.SidebarWidth, sizes.TopBarHeight),
        Size = UDim2.new(1, -sizes.SidebarWidth, 1, -sizes.TopBarHeight),
        Parent = main,
    })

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
        Font = Theme.Fonts.Bold,
        Text = "//",
        TextColor3 = Theme.Colors.Disabled,
        TextSize = 10,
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

    -- Mobile / quick toggle button ("AX").
    self.ToggleButton = Create("TextButton", {
        Name = "ToggleButton",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 12, 0.45, 0),
        Size = UDim2.fromOffset(42, 42),
        BackgroundColor3 = Theme.Colors.Window,
        Font = Theme.Fonts.Bold,
        Text = "AX",
        TextSize = 14,
        AutoButtonColor = false,
        Parent = gui,
    }, { Create.corner(21) })
    Theme.bind(self.ToggleButton, "TextColor3", "Accent")
    local toggleStroke = Create.stroke(Theme.Colors.Accent, 1.5)
    toggleStroke.Parent = self.ToggleButton
    Theme.bind(toggleStroke, "Color", "Accent")
    makeDraggable(self.Maid, self.ToggleButton, self.ToggleButton)
    do
        -- Only toggle on a click, not at the end of a drag.
        local pressPosition
        self.Maid:Give(self.ToggleButton.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                pressPosition = input.Position
            end
        end))
        self.Maid:Give(self.ToggleButton.InputEnded:Connect(function(input)
            if pressPosition and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
                if (input.Position - pressPosition).Magnitude < 8 then
                    self:SetVisible(not self.Visible)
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

function Window:SetVisible(visible)
    self.Visible = visible
    self.Main.Visible = visible
    self:HideTooltip()
end

function Window:SetMinimized(minimized)
    self.Minimized = minimized
    local height = minimized and Theme.Sizes.TopBarHeight or self.Size.Y
    tween(self.Main, { Size = UDim2.fromOffset(self.Size.X, height) }, 0.2)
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
    replaces the old one; each disappears after 4 s.
]]
function Window:ShowTooltip(title, text)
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
    task.delay(4, function()
        if box.Parent then
            box:Destroy()
        end
        if self.Tooltip == box then
            self.Tooltip = nil
        end
    end)
end

function Window:HideTooltip()
    if self.Tooltip then
        self.Tooltip:Destroy()
        self.Tooltip = nil
    end
end

-- Hides every control whose label does not contain `query`.
function Window:Filter(query)
    query = string.lower(query or "")
    local sectionHasMatch = {}
    for _, entry in ipairs(self.Controls) do
        if entry.Frame.Parent then
            local match = query == ""
                or string.find(string.lower(entry.Text), query, 1, true) ~= nil
                or string.find(string.lower(entry.Section.Name), query, 1, true) ~= nil
            entry.Frame.Visible = match
            if match then
                sectionHasMatch[entry.Section] = true
            end
        end
    end
    for _, tab in ipairs(self.Tabs) do
        for _, section in ipairs(tab.Sections) do
            section.Frame.Visible = query == "" or sectionHasMatch[section] == true
            if query ~= "" and sectionHasMatch[section] then
                section:SetCollapsed(false)
            end
        end
    end
end

function Window:Destroy()
    self.Maid:Clean()
end

-------------------------------------------------------------------------------
-- Tabs
-------------------------------------------------------------------------------

-- [Atlas] tab page: ScrollingFrame with a hidden 5 px scroll bar,
-- automatic canvas height and 5 px bottom padding.
local function makeColumn(name, position, size, parent)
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
        Create.list(Theme.Sizes.ControlGap),
        Create.padding(5, 5, 5, 5),
    })
end

--[[
    options:
        Name     tab title
        Icon     one or two characters shown in the sidebar
        Split    true = two columns (sections choose a column)
        Selected true = open this tab (first tab is selected automatically)
        Custom   true = no columns; build your own content in tab.Frame
]]
function Window:AddTab(options)
    Pacer.step() -- [load spread] the tab counts as one UI op
    local tab = setmetatable({}, Tab)
    tab.Window = self
    tab.Name = options.Name
    tab.Sections = {}

    local button = Create("TextButton", {
        Name = options.Name,
        BackgroundColor3 = Theme.Colors.TabSelected,
        BackgroundTransparency = Theme.TabTransparency.Normal,
        Size = UDim2.new(1, 0, 0, 25),
        Font = Theme.Fonts.Bold,
        Text = Theme.Sizes.TabIndent .. options.Name, -- [Atlas] "        " .. name
        TextColor3 = Theme.Colors.Text,
        TextSize = Theme.Sizes.TextSize,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        AutoButtonColor = false,
        LayoutOrder = #self.Tabs + 1,
        Parent = self.Sidebar,
    }, { Create.corner(Theme.Sizes.Corner) })
    local icon = Create.text({
        Name = "TabIcon",
        Text = options.Icon or string.sub(options.Name, 1, 1),
        Font = Theme.Fonts.Bold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
        Position = UDim2.fromOffset(4, 0),
        Size = UDim2.new(0, 18, 1, 0),
        Parent = button,
    })
    Theme.bind(icon, "TextColor3", "Accent")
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
            tab.Left = makeColumn("Left", UDim2.new(), UDim2.new(0.5, 0.5, 1, 0), frame)
            tab.Right = makeColumn("Right", UDim2.new(0.5, 0.5, 0, 0), UDim2.new(0.5, 0.5, 1, 0), frame)
        else
            tab.Left = makeColumn("Page", UDim2.new(), UDim2.fromScale(1, 1), frame)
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
        tab:Select()
    end))

    table.insert(self.Tabs, tab)
    if options.Selected or #self.Tabs == 1 then
        tab:Select()
    end
    return tab
end

-- [Atlas] atlasSwitchSelectedTab: hide the old page, fade the old button
-- to 0.96, highlight the new one at 0.85 and show its page.
function Tab:Select()
    local window = self.Window
    if window.SelectedTab == self then
        return
    end
    for _, other in ipairs(window.Tabs) do
        local selected = other == self
        other.Frame.Visible = selected
        if selected or other == window.SelectedTab then
            tween(other.Button, { BackgroundTransparency = selected and Theme.TabTransparency.Selected or Theme.TabTransparency.Normal })
        end
    end
    window.SelectedTab = self
end

-- Creates a section. `right` puts it in the right column of a split tab.
function Tab:AddSection(name, right)
    Pacer.step() -- [load spread] pace section creation
    local column = (right and self.Right) or self.Left
    local section = setmetatable({}, Section)
    section.Name = name
    section.Tab = self
    section.Window = self.Window
    section.Collapsed = false

    -- [Atlas] folder: _G.background gives it 0.4 transparency, _G.uicolor
    -- recolours its bar ("Frame") and header ("TextButton").
    local uicolor, background = Theme.atlasOverrides()
    local frame = Create("Frame", {
        Name = "Section_" .. name,
        BackgroundColor3 = Theme.Colors.Section,
        BackgroundTransparency = background and 0.4 or 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = column,
    }, {
        Create.corner(Theme.Sizes.Corner),
        Create.list(0),
    })
    section.Frame = frame

    local header = Create("TextButton", {
        Name = "TextButton",
        BackgroundColor3 = uicolor or Theme.Colors.SectionHeader,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.SectionHeaderHeight),
        Font = Theme.Fonts.Bold,
        Text = Theme.Sizes.TextIndent .. name, -- [Atlas] "   " .. name
        TextColor3 = Theme.Colors.Text,
        TextSize = Theme.Sizes.LabelTextSize,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = false,
        LayoutOrder = 1,
        Parent = frame,
    }, { Create.corner(Theme.Sizes.Corner) })
    section.Header = header
    local bar = Create("Frame", {
        Name = "Frame",
        BorderSizePixel = 0,
        BackgroundColor3 = uicolor or Theme.Colors.Accent,
        Size = UDim2.new(1, 0, 0, 2),
        LayoutOrder = 2,
        Parent = frame,
    })
    if not uicolor then
        Theme.bind(bar, "BackgroundColor3", "Accent")
    end
    local arrow = Create.text({
        Name = "Arrow",
        Text = ">",
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        TextColor3 = Theme.Colors.Text,
        TextXAlignment = Enum.TextXAlignment.Center,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -6, 0.5, 0),
        Size = UDim2.fromOffset(16, 16),
        Rotation = 90, -- [Atlas] 90 = open, 180 = collapsed
        Parent = header,
    })
    section.Arrow = arrow

    local box = Create("Frame", {
        Name = "Box",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
        Parent = frame,
    }, {
        Create.list(Theme.Sizes.ControlGap),
        Create.padding(5, 8, 6, 8),
    })
    section.Box = box

    self.Window.Maid:Give(header.MouseButton1Click:Connect(function()
        section:SetCollapsed(not section.Collapsed)
    end))

    table.insert(self.Sections, section)
    return section
end
Tab.AddFolder = Tab.AddSection -- Atlas name

-------------------------------------------------------------------------------
-- Sections
-------------------------------------------------------------------------------

-- [Atlas] atlasToggleCollapsibleSection: hide the contents and turn the
-- arrow (90 open, 180 collapsed) in 0.1 s; a collapsed folder is 25 px high.
function Section:SetCollapsed(collapsed)
    self.Collapsed = collapsed
    self.Box.Visible = not collapsed
    tween(self.Arrow, { Rotation = collapsed and 180 or 90 }, Theme.SectionTweenTime)
end

-- Registers a control for search and tooltips (used by UI/Controls/*).
function Section:_register(frame, text, tooltip)
    table.insert(self.Window.Controls, { Text = tostring(text or ""), Frame = frame, Section = self })
    if tooltip then
        local window = self.Window
        window.Maid:Give(frame.MouseEnter:Connect(function()
            window:ShowTooltip(tostring(text or ""), tooltip)
        end))
    end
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
Section.AddHorizontalAlignment = Section.AddRow -- Atlas name

Library.Window = Window
Library.Tab = Tab
Library.Section = Section
Library.Notify = Notify.show
Library.Logger = Logger

return Library
