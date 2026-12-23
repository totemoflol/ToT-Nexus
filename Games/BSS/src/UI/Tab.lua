--[[
    UI/Tab.lua
    A tab: its button in the sidebar and its page. Made by Window:AddTab / Window:ReserveTab.

      Classic  [Atlas] buttons are white at 0.96 transparency, 0.93 on hover and 0.85 when selected
               (0.15 s Linear tweens), GothamBold 12
      Modern   plain names; the open tab has a soft fill and an accent bar

    A split tab has two columns that scroll on their own.

        tab:AddSection("Autofarm", right, collapsed)
        tab:Loop("home.status", 1, fn)     -- runs only while the tab is on screen
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Pacer = require("Loading/Pacer")
local Section = require("UI/Section")
local Services = require("Core/Services")
local Style = require("UI/Style")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")

local Tab = {}
Tab.__index = Tab

local SLIDE = 8 -- px a page rises when its tab is opened
local SLIDE_TIME = 0.18

local function buildButton(self, order)
    local window = self.Window
    local button = Create("TextButton", {
        Name = self.Name,
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = order,
        Parent = window.Sidebar,
    }, { Create.corner("Corner") })
    self.Button = button
    self.Label = Create.text({
        Name = "Label",
        Text = self.Title,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Parent = button,
    })
    self.Count = Create.text({ -- how many matches a search has here
        Name = "Count",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 11,
        TextColor3 = "@Good",
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -7, 0, 0),
        Size = UDim2.new(0, 24, 1, 0),
        Parent = button,
    })
    self.Indicator = Create("Frame", {
        Name = "Indicator",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 2, 0.5, 0),
        Size = UDim2.fromOffset(3, 13),
        Visible = false,
        Parent = button,
    }, { Create.corner(2) })
    Style.accent(self.Indicator, "Accent", nil, 90)
    Theme.layout(button, function(_, sizes, modern)
        button.Size = UDim2.new(1, 0, 0, sizes.SidebarButtonHeight)
        self.Label.TextSize = sizes.TabTextSize
        self.Label.Position = UDim2.fromOffset(modern and 11 or 8, 0)
        self.Label.Size = UDim2.new(1, modern and -15 or -10, 1, 0)
    end)
    Theme.style(button, function()
        self:_paint()
    end)
    Style.hover(button, function(over)
        self.Over = over
        self:_paint(true)
    end)
    button.MouseButton1Click:Connect(function()
        self:Select(true)
        if window.State then
            window.State.set("tab", "selected", self.Name)
        end
    end)
end

-- [Atlas] a page scrolls with a hidden scroll bar; folders are 5 px apart, the left pane's start
-- 5 px in, the right pane's 3 px. Modern: 8 px apart, with a thin bar.
local function buildColumn(name, parent, left, right)
    local padding = Create.padding(0)
    local list = Create.list(0)
    local column = Create("ScrollingFrame", {
        Name = name,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        VerticalScrollBarInset = Enum.ScrollBarInset.None,
        ScrollBarImageColor3 = "@Text",
        Parent = parent,
    }, { list, padding })
    Theme.layout(column, function(_, sizes, modern)
        list.Padding = UDim.new(0, sizes.SectionGap)
        column.ScrollBarThickness = modern and 3 or 5
        column.ScrollBarImageTransparency = modern and 0.75 or 1
        padding.PaddingTop = UDim.new(0, 1)
        padding.PaddingBottom = UDim.new(0, modern and 8 or 5)
        padding.PaddingLeft = UDim.new(0, modern and (left and 1 or 4) or (left and 5 or 3))
        padding.PaddingRight = UDim.new(0, modern and (right and 9 or 4) or (right and 4 or 3))
        -- [Atlas] panes (0.5, 0.5) wide at x = 0 and x = (0.5, 0.5) of the content area
        if left and right then
            column.Size = UDim2.fromScale(1, 1)
        else
            column.Position = left and UDim2.new() or UDim2.fromScale(0.5, 0)
            column.Size = UDim2.fromScale(0.5, 1)
        end
    end)
    return column
end

function Tab.new(window, options)
    Pacer.step() -- [load spread] the tab counts as one step
    local self = setmetatable({
        Window = window,
        Name = options.Name,
        Title = options.Title or options.Name,
        Sections = {},
        Refreshers = {},
    }, Tab)
    buildButton(self, #window.Tabs + 1)
    self.Frame = Create("Frame", {
        Name = "Tab_" .. options.Name,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Visible = false,
        Parent = window.Content,
    })
    if not options.Custom then
        if options.Split then
            self.Left = buildColumn("Left", self.Frame, true, false)
            self.Right = buildColumn("Right", self.Frame, false, true)
        else
            self.Left = buildColumn("Page", self.Frame, true, true)
        end
        self.Page = self.Left
    end
    return self
end

function Tab:_paint(animate)
    local modern, colors = Theme.isModern(), Theme.Colors
    local selected = self.Window.SelectedTab == self
    local transparency
    if modern then
        self.Button.BackgroundColor3 = selected and colors.Control or colors.Text
        transparency = selected and 0.15 or (self.Over and 0.94 or 1)
        self.Label.Font = selected and Theme.Fonts.Bold or Theme.Fonts.Regular
        self.Label.TextColor3 = (selected or self.Over) and colors.Text or colors.TabText
    else
        self.Button.BackgroundColor3 = colors.TabSelected
        transparency = selected and 0.85 or (self.Over and 0.93 or 0.96)
        self.Label.Font = Theme.Fonts.Bold
        self.Label.TextColor3 = colors.TabText
    end
    self.Indicator.Visible = selected and modern
    if animate then
        Services.TweenService:Create(self.Button, Theme.tweenInfo(), { BackgroundTransparency = transparency }):Play()
    else
        self.Button.BackgroundTransparency = transparency
    end
end

function Tab:SetCount(count)
    self.Count.Text = count and tostring(count) or ""
end

-- Opens the tab. `animate` (a click, a search): the page slides up into place.
function Tab:Select(animate)
    local window = self.Window
    local previous = window.SelectedTab
    if previous == self then
        return
    end
    window.SelectedTab = self
    if previous then
        previous.Frame.Visible = false
        previous:_paint(true)
    end
    self:_paint(animate)
    self.Frame.Visible = true
    if animate and previous and window.Visible then
        self.Frame.Position = UDim2.fromOffset(0, SLIDE)
        Animate.tween(self.Frame, { Position = UDim2.new() }, SLIDE_TIME)
    end
    if not self.Built and window.OnTabRequested then
        task.spawn(window.OnTabRequested, self) -- [Loading] build this tab next
    end
    self:_refresh()
end

-- [Loading] status loops: `fn` runs every `interval` seconds, but only while this tab is open and
-- the window is shown, and once right away when the tab is opened.
function Tab:Loop(name, interval, fn)
    table.insert(self.Refreshers, fn)
    TaskManager:Loop(name, interval, function()
        if self.Frame.Visible and self.Window:IsOpen() then
            fn()
        end
    end)
end

function Tab:_refresh()
    for _, fn in ipairs(self.Refreshers) do
        task.spawn(fn)
    end
end

-- Creates a section ("folder"). `right` puts it in the right column of a split tab; `collapsed`
-- starts it closed (Atlas starts most folders closed). options.Missing marks a folder ToT Hub does
-- not have yet: " !" after its name. [QoL] a folder you opened or closed stays that way next time.
function Tab:AddSection(name, right, collapsed, options)
    Pacer.step() -- [load spread]
    options = options or {}
    local state = self.Window.State
    local stored = state and state.get("folder", self.Name .. "/" .. name)
    if stored ~= nil then
        collapsed = stored == true
    end
    local section = Section.new(self, name, (right and self.Right) or self.Left, collapsed, options)
    table.insert(self.Sections, section)
    return section
end
Tab.AddFolder = Tab.AddSection -- Atlas name

return Tab
