--[[
    UI/Library.lua
    The Atlas X interface library.

    Layout follows the recovered Atlas UI (tab handler 236 and its section
    factory):
      * 30 px top bar, 95 px tab sidebar on the left.
      * Each tab is a scrolling page to the right of the sidebar; a tab can be
        split into two columns (Atlas "<tab>2" second pane).
      * A tab holds collapsible sections ("folders": header button + box).
      * Controls: Label, Button, Switch, Slider, Textbox, Dropdown, Modal and
        horizontal rows (AddHorizontalAlignment).
      * Tab buttons fade on hover and use 0.85 background transparency when
        selected, like Atlas.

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
    local info = TweenInfo.new(duration or Theme.TweenTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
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
        Create.corner(7),
        Create.stroke(Theme.Colors.Stroke),
    })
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
        Create.list(2),
        Create.padding(6, 6, 6, 6),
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

    -- Tooltip.
    self.Tooltip = Create.text({
        Name = "Tooltip",
        BackgroundColor3 = Theme.Colors.SectionHeader,
        BackgroundTransparency = 0,
        TextColor3 = Theme.Colors.Text,
        TextSize = sizes.SmallTextSize + 1,
        TextWrapped = true,
        AutomaticSize = Enum.AutomaticSize.Y,
        Size = UDim2.fromOffset(220, 0),
        Visible = false,
        ZIndex = 50,
        Parent = gui,
    }, nil)
    Create.corner(4).Parent = self.Tooltip
    Create.padding(5, 7, 5, 7).Parent = self.Tooltip
    Create.stroke(Theme.Colors.Stroke).Parent = self.Tooltip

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
        local size = Theme.Sizes.Window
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
    self.Tooltip.Visible = false
end

function Window:SetMinimized(minimized)
    self.Minimized = minimized
    local height = minimized and Theme.Sizes.TopBarHeight or Theme.Sizes.Window.Y
    tween(self.Main, { Size = UDim2.fromOffset(Theme.Sizes.Window.X, height) }, 0.2)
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

function Window:ShowTooltip(text)
    if not text or text == "" then
        self.Tooltip.Visible = false
        return
    end
    local mouse = Services.UserInputService:GetMouseLocation()
    self.Tooltip.Text = text
    self.Tooltip.Position = UDim2.fromOffset(mouse.X + 14, mouse.Y + 4)
    self.Tooltip.Visible = true
end

function Window:HideTooltip()
    self.Tooltip.Visible = false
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

local function makeColumn(name, position, size, parent)
    return Create("ScrollingFrame", {
        Name = name,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Position = position,
        Size = size,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Colors.Stroke,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        Parent = parent,
    }, {
        Create.list(6),
        Create.padding(6, 5, 6, 6),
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
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 26),
        Font = Theme.Fonts.Medium,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = #self.Tabs + 1,
        Parent = self.Sidebar,
    }, { Create.corner(4) })
    local icon = Create.text({
        Name = "TabIcon",
        Text = options.Icon or string.sub(options.Name, 1, 1),
        Font = Theme.Fonts.Bold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
        Position = UDim2.fromOffset(4, 4),
        Size = UDim2.fromOffset(18, 18),
        Parent = button,
    })
    Theme.bind(icon, "TextColor3", "Accent")
    local label = Create.text({
        Name = "Label",
        Text = options.Name,
        Font = Theme.Fonts.Medium,
        TextColor3 = Theme.Colors.SubText,
        TextSize = 12,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(26, 0),
        Size = UDim2.new(1, -28, 1, 0),
        Parent = button,
    })
    tab.Button = button
    tab.Label = label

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
            tab.Left = makeColumn("Left", UDim2.new(), UDim2.new(0.5, 0, 1, 0), frame)
            tab.Right = makeColumn("Right", UDim2.new(0.5, 0, 0, 0), UDim2.new(0.5, 0, 1, 0), frame)
        else
            tab.Left = makeColumn("Page", UDim2.new(), UDim2.fromScale(1, 1), frame)
        end
        tab.Page = tab.Left
    end

    self.Maid:Give(button.MouseEnter:Connect(function()
        if self.SelectedTab ~= tab then
            tween(button, { BackgroundTransparency = 0.95 })
        end
    end))
    self.Maid:Give(button.MouseLeave:Connect(function()
        if self.SelectedTab ~= tab then
            tween(button, { BackgroundTransparency = 1 })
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

function Tab:Select()
    local window = self.Window
    for _, other in ipairs(window.Tabs) do
        local selected = other == self
        other.Frame.Visible = selected
        tween(other.Button, { BackgroundTransparency = selected and 0.85 or 1 })
        other.Label.TextColor3 = selected and Theme.Colors.Text or Theme.Colors.SubText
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

    local frame = Create("Frame", {
        Name = "Section_" .. name,
        BackgroundColor3 = Theme.Colors.Section,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = column,
    }, {
        Create.corner(6),
        Create.stroke(Theme.Colors.Stroke, 1, 0.3),
        Create.list(0),
    })
    section.Frame = frame

    local header = Create("TextButton", {
        Name = "Header",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 26),
        Font = Theme.Fonts.Bold,
        Text = "   " .. name,
        TextColor3 = Theme.Colors.Text,
        TextSize = Theme.Sizes.TextSize,
        TextXAlignment = Enum.TextXAlignment.Left,
        AutoButtonColor = false,
        LayoutOrder = 1,
        Parent = frame,
    })
    local arrow = Create.text({
        Name = "Arrow",
        Text = "-",
        Font = Theme.Fonts.Bold,
        TextColor3 = Theme.Colors.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -4, 0, 0),
        Size = UDim2.fromOffset(20, 26),
        Parent = header,
    })
    section.Arrow = arrow

    local box = Create("Frame", {
        Name = "Box",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        Parent = frame,
    }, {
        Create.list(4),
        Create.padding(0, 8, 8, 8),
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

function Section:SetCollapsed(collapsed)
    self.Collapsed = collapsed
    self.Box.Visible = not collapsed
    self.Arrow.Text = collapsed and "+" or "-"
end

-- Registers a control for search and tooltips (used by UI/Controls/*).
function Section:_register(frame, text, tooltip)
    table.insert(self.Window.Controls, { Text = tostring(text or ""), Frame = frame, Section = self })
    if tooltip then
        local window = self.Window
        window.Maid:Give(frame.MouseEnter:Connect(function()
            window:ShowTooltip(tooltip)
        end))
        window.Maid:Give(frame.MouseLeave:Connect(function()
            window:HideTooltip()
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
