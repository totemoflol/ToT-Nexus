--[[
    UI/Theme.lua
    Colours, fonts, sizes and timings used by the interface, matched to
    Atlas's UI.

    Change colours here, or add a theme to `Theme.Accents` and it appears in
    Config > Interface > Theme. Elements registered with Theme.bind() are
    recoloured live when the theme changes.
]]

local Theme = {}

--[[
    Where the values come from:
      [Atlas]       read from the readable Atlas UI code
                    (Misc/BSS/atlas/recovery-work/named/pass5-named.lua,
                    handlers 233-236 and the editable UI factories);
      [Atlas shot]  measured from screenshots of Atlas v1.0 running in
                    Roblox (colours sampled from the pixels; sizes measured
                    against the 95 px sidebar and 30 px content offset);
      [Atlas X]     Atlas X's own choice where neither shows the value.
]]
Theme.Colors = {
    Window = Color3.fromRGB(21, 22, 24), -- [Atlas shot] window background between folders
    TopBar = Color3.fromRGB(42, 74, 123), -- [Atlas shot] blue title bar (follows the accent)
    Sidebar = Color3.fromRGB(30, 30, 30), -- [Atlas shot] tab sidebar
    SidebarDivider = Color3.fromRGB(56, 56, 56), -- [Atlas shot] line under the Search button
    Section = Color3.fromRGB(27, 27, 29), -- [Atlas] / [Atlas shot] folder body (0.1059, 0.1059, 0.1137)
    SectionHeader = Color3.fromRGB(42, 42, 42), -- [Atlas shot] folder header bar
    Control = Color3.fromRGB(52, 53, 57), -- [Atlas shot] dropdown, textbox and slider background
    ControlHover = Color3.fromRGB(60, 61, 66), -- [Atlas X]
    SliderFill = Color3.fromRGB(66, 67, 71), -- [Atlas shot] slider indicator
    Stroke = Color3.fromRGB(45, 46, 50), -- [Atlas X]
    Text = Color3.fromRGB(255, 255, 255), -- [Atlas] / [Atlas shot] labels, buttons, title
    SubText = Color3.fromRGB(207, 207, 209), -- [Atlas shot] folder titles, toggle names, dropdown and textbox text
    TabText = Color3.fromRGB(245, 245, 245), -- [Atlas shot] sidebar tab names and icons
    Disabled = Color3.fromRGB(110, 110, 118), -- [Atlas X]
    TabSelected = Color3.fromRGB(255, 255, 255), -- [Atlas] tab buttons are white at 0.96 / 0.93 / 0.85 transparency
    Danger = Color3.fromRGB(255, 0, 0), -- [Atlas] console error colour Color3.new(1, 0, 0)
    Warning = Color3.fromRGB(255, 230, 30), -- [Atlas] console warn colour (1, 0.902, 0.118)
    Tooltip = Color3.fromRGB(1, 1, 1), -- [Atlas] tooltip box ImageColor3 (0.0039, 0.0039, 0.0039)
    Accent = Color3.fromRGB(42, 74, 123), -- [Atlas shot] title bar and buttons; Atlas's _G.uicolor overrides it
    ToggleBox = Color3.fromRGB(36, 57, 86), -- [Atlas shot] check box (the accent 40% of the way to the folder colour)
}

-- Accent presets (Config > Interface > Theme). The accent colours the title
-- bar, the buttons and (darkened) the check boxes.
Theme.Accents = {
    ["Atlas Blue"] = Color3.fromRGB(42, 74, 123),
    ["Honey"] = Color3.fromRGB(150, 105, 25),
    ["Mint"] = Color3.fromRGB(35, 120, 85),
    ["Rose"] = Color3.fromRGB(140, 50, 80),
    ["Violet"] = Color3.fromRGB(85, 60, 150),
    ["Ember"] = Color3.fromRGB(150, 65, 35),
}

-- Fonts. Roblox draws Gotham with Montserrat.
Theme.Fonts = {
    Regular = Enum.Font.GothamMedium, -- [Atlas shot] labels and toggle names
    Medium = Enum.Font.GothamMedium,
    Bold = Enum.Font.GothamBold, -- [Atlas] / [Atlas shot] title, folder titles, buttons, dropdowns, sliders, tabs
    Console = Enum.Font.Ubuntu, -- [Atlas] console lines, TextSize 14
}

Theme.Sizes = {
    Window = Vector2.new(790, 420), -- [Atlas shot] about 790 x 420
    MinWindow = Vector2.new(560, 300), -- [Atlas X] smallest size when resizing
    TitleBarHeight = 26, -- [Atlas shot] blue title bar
    TopBarHeight = 30, -- [Atlas] tab content starts 30 px from the top
    SidebarWidth = 95, -- [Atlas] tab content starts 95 px from the left
    SidebarButtonHeight = 24, -- [Atlas shot] Search and tab buttons
    SidebarButtonGap = 4, -- [Atlas shot] 28 px from one tab to the next
    ControlHeight = 20, -- [Atlas] buttons, sliders, dropdowns, textboxes, toggles: height 20
    ControlGap = 5, -- [Atlas] controls are stacked 25 px apart (y = 0, 25, 50)
    LabelHeight = 17, -- [Atlas] AddLabel: UDim2.new(1, 0, 0, 17)
    SectionHeaderHeight = 25, -- [Atlas] a collapsed folder is 25 px high
    SectionGap = 5, -- [Atlas shot] space between folders
    ControlWidth = 211, -- [Atlas shot] dropdowns and textboxes
    WideControlWidth = 263, -- [Atlas shot] wider dropdowns ("Movement: Tween", "Best Blue Field: ...")
    ButtonPadding = 9, -- [Atlas shot] button text is 9 px from each edge
    TextSize = 14, -- [Atlas shot] folder titles, labels, toggles, buttons, dropdowns
    LabelTextSize = 14, -- [Atlas] labels, titles, dropdown items
    TabTextSize = 12, -- [Atlas shot] sidebar tab names
    TitleTextSize = 15, -- [Atlas shot] "Atlas v1.0"
    SmallTextSize = 12,
    Corner = 7, -- controls and folders (Atlas used 4; rounder on the owner's request)
    WindowCorner = 12, -- the main window (Atlas used 6)
    TabTextInset = 8, -- px before the tab name (Atlas put a letter icon there)
    TextIndent = "   ", -- [Atlas] folder, slider and dropdown titles start with 3 spaces
    -- [Atlas shot] folder body: controls start 10 px from the left and top;
    -- text may run to 6 px from the right, sliders stop 16 px from it
    -- (SliderInset); 9 px below the last control.
    SectionPadding = { Top = 10, Right = 6, Bottom = 9, Left = 10 },
    SliderInset = 10,
}

Theme.TweenTime = 0.15 -- [Atlas] tab buttons: TweenInfo.new(0.15, Linear, In)
Theme.SectionTweenTime = 0.1 -- [Atlas] folder collapse / arrow rotation
Theme.SliderTweenTime = 0.08 -- [Atlas] slider indicator

-- [Atlas] tab button BackgroundTransparency (atlasCreateHoverFadeHandler,
-- atlasCreateHoverHighlightHandler, atlasSwitchSelectedTab); on the
-- (30, 30, 30) sidebar these give the (39, 39, 39) and (64, 64, 64) seen in
-- screenshots.
Theme.TabTransparency = { Normal = 0.96, Hover = 0.93, Selected = 0.85 }

Theme.CheckMark = utf8.char(10003) -- [Atlas] toggles and list items show a check mark

-- [Atlas] TweenInfo used for every recovered UI tween: Linear, In.
function Theme.tweenInfo(duration)
    return TweenInfo.new(duration or Theme.TweenTime, Enum.EasingStyle.Linear, Enum.EasingDirection.In)
end

-- Mixes two colours: alpha 0 = a, 1 = b.
function Theme.mix(a, b, alpha)
    return Color3.new(a.R + (b.R - a.R) * alpha, a.G + (b.G - a.G) * alpha, a.B + (b.B - a.B) * alpha)
end

-- Atlas's UI overrides: _G.uicolor (Color3: folder bar and header colour)
-- and _G.background (folders get 0.4 background transparency).
function Theme.atlasOverrides()
    local ok, globals = pcall(function()
        return _G
    end)
    if not ok or type(globals) ~= "table" then
        return nil, false
    end
    local color = rawget(globals, "uicolor")
    local background = rawget(globals, "background")
    return typeof(color) == "Color3" and color or nil, background and true or false
end

-- Registry of instance properties that follow a theme colour.
local bound = setmetatable({}, { __mode = "k" })

function Theme.bind(instance, property, colorKey)
    bound[instance] = bound[instance] or {}
    bound[instance][property] = colorKey
    instance[property] = Theme.Colors[colorKey]
    return instance
end

function Theme.setAccent(name)
    local color = Theme.Accents[name]
    if not color then
        return false
    end
    Theme.Colors.Accent = color
    Theme.Colors.TopBar = color
    Theme.Colors.ToggleBox = Theme.mix(color, Theme.Colors.Section, 0.4)
    for instance, properties in pairs(bound) do
        if instance.Parent then
            for property, colorKey in pairs(properties) do
                pcall(function()
                    instance[property] = Theme.Colors[colorKey]
                end)
            end
        end
    end
    return true
end

function Theme.accentNames()
    local names = {}
    for name in pairs(Theme.Accents) do
        table.insert(names, name)
    end
    table.sort(names)
    return names
end

return Theme
