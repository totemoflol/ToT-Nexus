--[[
    UI/Section.lua
    A folder: a header that opens and closes it and a box with controls. Made by Tab:AddSection.

      Classic  [Atlas shot] a (42, 42, 42) header bar, title in grey GothamBold 14 after three
               spaces, a white triangle (down = open, left = closed), over a (27, 27, 29) body
      Modern   a glass card; a closed folder tells how many of its switches are on

        section:AddSwitch({ Text = "Enabled", Flag = "autofarm.enabled" })
        section:SetShown(control.Frame, false)    -- hide a control (the search leaves it out)

    A card (Tab:AddCard) is one that is always open: a title and its rows, no arrow. The page of a mini
    window (Section.page, see UI/Panel) has no header at all and takes the same controls.

    Each control lives in UI/Controls/<Name>.lua.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Beta = require("Configuration/Beta")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Pacer = require("Loading/Pacer")
local Search = require("UI/Search")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Controls = {
    Heading = require("UI/Controls/Heading"),
    Label = require("UI/Controls/Label"),
    Button = require("UI/Controls/Button"),
    Switch = require("UI/Controls/Switch"),
    Slider = require("UI/Controls/Slider"),
    Textbox = require("UI/Controls/Textbox"),
    Dropdown = require("UI/Controls/Dropdown"),
    Modal = require("UI/Controls/Modal"),
    Choice = require("UI/Controls/Choice"),
    Chips = require("UI/Controls/Chips"),
    Feature = require("UI/Controls/Feature"),
    Keybind = require("UI/Controls/Keybind"),
    Row = require("UI/Controls/Row"),
    Missing = require("UI/Controls/Missing"),
}

local Section = {}
Section.__index = Section

-- The column at the right edge of a card (Modern): the px it adds to the padding there, for the "?" alone and
-- when a feature row has its button in it (UI/Controls/Feature), and how wide a press on it may be.
local INFO_COLUMN, INFO_WIDTH = 13, 22
local OPEN_COLUMN, OPEN_WIDTH = 43, 50

Section.OPEN_WIDTH = OPEN_WIDTH

local function buildHeader(self)
    local uicolor = Theme.atlasOverrides() -- [Atlas] _G.uicolor recolours the header
    local header = Create("TextButton", {
        Name = "TextButton",
        BorderSizePixel = 0,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 1,
        Parent = self.Frame,
    }, { Create.corner("CardCorner") })
    self.Header = header
    -- squares off the header's bottom corners while the folder is open (Classic)
    self.HeaderFill = Create("Frame", {
        Name = "Fill",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Parent = header,
    })
    local title = Create.text({
        Name = "Title",
        Font = Theme.Fonts.Bold,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 2,
        Parent = header,
    })
    self.OnLabel = Create.text({
        Name = "On",
        Text = "",
        TextColor3 = "@Good",
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -30, 0, 0),
        Size = UDim2.new(0, 50, 1, 0),
        Visible = false,
        ZIndex = 2,
        Parent = header,
    })
    self.Arrow = Create.arrow({
        Name = "Arrow",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Rotation = 0, -- down = open; 90 (pointing left) = collapsed
        Visible = not self.Fixed,
        ZIndex = 2,
        Parent = header,
    })
    local name = self.Name .. (self.Missing and Controls.Missing.MARK or "")
    Theme.layout(header, function(_, sizes, modern)
        header.Size = UDim2.new(1, 0, 0, sizes.SectionHeaderHeight)
        header.BackgroundTransparency = modern and 1 or 0
        self.HeaderFill.Size = UDim2.new(1, 0, 0, sizes.CardCorner)
        title.Text = modern and name or Theme.TextIndent .. name -- [Atlas] "   " .. name
        title.TextSize = sizes.TextSize
        title.Position = UDim2.fromOffset(modern and sizes.SectionPadding.Left or 0, 0)
        title.Size = UDim2.new(1, modern and -90 or -30, 1, 0)
        -- [Atlas shot] centred 15 px from the right
        self.Arrow.Position = UDim2.new(1, modern and -17 or -15, 0.5, 0)
        self:_showState()
    end)
    Theme.style(header, function(_, style, colors)
        header.BackgroundColor3 = uicolor or colors.SectionHeader
        self.HeaderFill.BackgroundColor3 = header.BackgroundColor3
        title.TextColor3 = style == "Modern" and colors.Text or colors.SubText
        title.TextTransparency = (self.Missing and style == "Modern") and 0.5 or 0
    end)
    header.MouseButton1Click:Connect(function()
        if not self.Fixed then
            self:SetCollapsed(not self.Collapsed)
        end
    end)
end

-- The box the controls are stacked in.
local function buildBox(self, parent)
    local padding = Create.padding(0)
    self.Padding = padding
    self.Box = Create("Frame", {
        Name = "Box",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
        Parent = parent,
    }, { Create.controlList(), padding })
    Theme.layout(padding, function(_, sizes, modern)
        local around = sizes.SectionPadding
        local top = self.Panel and around.Top or modern and 1 or around.Top
        padding.PaddingTop = UDim.new(0, top)
        padding.PaddingRight = UDim.new(0, around.Right + (modern and self.Column or 0))
        padding.PaddingBottom = UDim.new(0, around.Bottom)
        padding.PaddingLeft = UDim.new(0, around.Left)
    end)
end

function Section.new(tab, name, column, collapsed, options)
    local window = tab.Window
    local self = setmetatable({
        Name = name,
        Tab = tab,
        Window = window,
        Missing = options.Missing == true,
        Fixed = options.Fixed == true,
        Details = {},
        StateKey = tab.Name .. "/" .. name,
        Collapsed = collapsed == true,
        On = 0, -- switches that are on
    }, Section)

    -- [Atlas] _G.background gives folders 0.4 transparency
    local _, background = Theme.atlasOverrides()
    self.Frame = Create("Frame", {
        Name = "Section_" .. name,
        BackgroundColor3 = "@Section",
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = column,
    }, { Create.corner("CardCorner"), Create.list(0) })
    Theme.glass(self.Frame, "Section", background and 0.4 or 0)
    Style.edge(self.Frame, 0.92)

    buildHeader(self)

    buildBox(self, self.Frame)
    self.Box.Visible = not self.Collapsed

    if self.Missing then
        self.Frame:SetAttribute("Missing", name)
        window:_trackMissing(self.Frame)
    end
    self:_showState()
    return self
end

-- The page of a mini window (UI/Panel); `column` 1 or 2 when it has two.
function Section.page(panel, column)
    local self = setmetatable({
        Name = panel.Title,
        Window = panel.Window,
        Tab = panel.From and panel.From.Tab,
        Panel = panel,
        Details = {},
        On = 0,
    }, Section)
    buildBox(self, panel.Scroll)
    if column then
        self.Box.Size = UDim2.fromScale(0.5, 0)
        self.Box.Position = UDim2.fromScale((column - 1) / 2, 0)
    end
    return self
end

-- The names that lead here, from the tab on: { "Farming", "Converting" }.
function Section:Path()
    if self.Panel then
        return self.Panel:Path()
    end
    return { self.Tab.Title, self.Name }
end

-- fn runs every `interval` seconds while this card or page is on screen, and once when it comes up.
function Section:Loop(name, interval, fn)
    local owner = self.Panel or self.Tab
    owner:Loop(name, interval, fn)
end

-- fn runs once now and whenever one of the settings changes.
function Section:Watch(flags, fn)
    for _, flag in ipairs(type(flags) == "table" and flags or { flags }) do
        self.Window.Maid:Give(Config.onChanged(flag, function()
            fn()
        end))
    end
    fn()
end

function Section:OnClose(fn)
    table.insert(self.Panel.Closers, fn)
end

-- The notes in the rows of a card or page (UI/Controls/Feature), brought up to date every second.
function Section:_detail(fn)
    local owner = self.Root or self
    table.insert(owner.Details, fn)
    if #owner.Details == 1 then
        self:Loop("ui.details." .. table.concat(owner:Path(), "."), 1, function()
            owner:RefreshDetails()
        end)
    end
end

function Section:RefreshDetails()
    for _, fn in ipairs((self.Root or self).Details) do
        fn()
    end
end

-- The header's look for open / closed, without animation.
function Section:_showState()
    self.HeaderFill.Visible = not self.Collapsed and not Theme.isModern()
    self.Arrow.Rotation = self.Collapsed and 90 or 0
    self:_showOn()
end

function Section:_showOn()
    local shown = self.Collapsed and self.On > 0 and Theme.isModern()
    self.OnLabel.Visible = shown
    if shown then
        self.OnLabel.Text = self.On .. " on"
    end
end

-- A switch of this folder went on (1) or off (-1).
function Section:_switched(change)
    local owner = self.Root or self
    owner.On += change
    if owner.OnLabel then
        owner:_showOn()
    end
end

-- [Modern] makes room for the column of "?" buttons at the right edge (UI/Controls/Info).
function Section:_infoColumn(mark)
    local owner = self.Root or self
    if not owner.Column then
        owner.Column = INFO_COLUMN
        owner.Padding.PaddingRight = UDim.new(0, Theme.Sizes.SectionPadding.Right + INFO_COLUMN)
    end
    owner.Marks = owner.Marks or {}
    table.insert(owner.Marks, mark)
    mark.Size = UDim2.new(0, owner.Column == OPEN_COLUMN and OPEN_WIDTH or INFO_WIDTH, 0, Theme.Sizes.ControlHeight)
end

-- Room for the button of a feature row; the "?" of the other rows stand in the middle of it.
function Section:_openColumn()
    local owner = self.Root or self
    if owner.Column ~= OPEN_COLUMN then
        owner.Column = OPEN_COLUMN
        owner.Padding.PaddingRight = UDim.new(0, Theme.Sizes.SectionPadding.Right + OPEN_COLUMN)
        for _, mark in ipairs(owner.Marks or {}) do
            mark.Size = UDim2.new(0, OPEN_WIDTH, 0, Theme.Sizes.ControlHeight)
        end
    end
end

-- [Atlas] atlasToggleCollapsibleSection: hide the contents and turn the arrow; ToT Hub folds the folder
-- smoothly and remembers it.
function Section:SetCollapsed(collapsed)
    if self.Fixed or collapsed == self.Collapsed then
        return
    end
    self.Collapsed = collapsed
    if collapsed then
        -- the header keeps its square bottom corners until the folder is closed
        Animate.reveal(self.Box, false, function()
            if self.Collapsed then
                self.HeaderFill.Visible = false
            end
        end)
    else
        self.HeaderFill.Visible = not Theme.isModern()
        Animate.reveal(self.Box, true)
    end
    Animate.tween(self.Arrow, { Rotation = collapsed and 90 or 0 }, Theme.SectionTweenTime * 2)
    self:_showOn()
    local state = self.Window.State
    if state then
        state.set("folder", self.StateKey, collapsed)
    end
end

-- Hides or shows one control or branch; a search leaves a hidden one out.
function Section:SetShown(frame, shown)
    Search.setShown(self.Window, frame, shown)
end

-- Registers a control for the search (used by UI/Controls/*).
function Section:_register(frame, text, tooltip)
    Search.add(self.Window, self, frame, text, tooltip)
end

-- What an experimental control (Configuration/Beta) gives back in the normal build, where it is not built: anything read from it
-- is itself, anything called on it does nothing, anything set on it is dropped.
local Skipped = setmetatable({}, {
    __index = function(self)
        return self
    end,
    __newindex = function() end,
    __call = function() end,
})
Section.Skipped = Skipped

-- One method per control. Each counts as one step of the paced start-up (Loading/Pacer). A control with `Experimental` is
-- marked " (EXP)" in the test build and left out of the normal one (Configuration/Beta).
for _, kind in ipairs({ "Button", "Switch", "Slider", "Textbox", "Dropdown", "Modal", "Choice", "Chips", "Feature", "Keybind", "Row" }) do
    local build = Controls[kind]
    Section["Add" .. kind] = function(self, options)
        Pacer.step()
        if type(options) == "table" and options.Experimental then
            options = Beta.control(options)
            if not options then
                return Skipped
            end
        end
        return build(self, options)
    end
end
Section.AddToggle = Section.AddSwitch
Section.AddHorizontalAlignment = Section.AddRow -- Atlas name

function Section:AddLabel(textOrOptions)
    Pacer.step()
    return Controls.Label(self, type(textOrOptions) == "table" and textOrOptions or { Text = textOrOptions })
end

function Section:AddHeading(text)
    Pacer.step()
    return Controls.Heading(self, text)
end

-- An Atlas control ToT Hub does not have yet (see UI/Controls/Missing.lua).
function Section:AddMissing(kind, name, options)
    Pacer.step()
    return Controls.Missing.build(self, kind, name, options)
end

-- A control that is switched off for now: its name struck through, `note` when it is pressed.
function Section:AddCrossed(kind, name, note)
    Pacer.step()
    return Controls.Missing.build(self, kind, name, { Crossed = true, Note = note })
end

return Section
