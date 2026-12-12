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
    Values marked [Atlas] were read from the readable Atlas UI code
    (Misc/BSS/atlas/recovery-work/named/pass5-named.lua, handlers 233-236
    and the editable UI factories). Atlas builds most controls by cloning
    templates from its protected UI library, so the remaining colours are
    Atlas X's closest match and are marked [Atlas X].
]]
Theme.Colors = {
    Window = Color3.fromRGB(27, 27, 29), -- [Atlas] modal / panel background (0.1059, 0.1059, 0.1137)
    TopBar = Color3.fromRGB(22, 22, 24), -- [Atlas X]
    Sidebar = Color3.fromRGB(22, 22, 24), -- [Atlas X]
    Section = Color3.fromRGB(33, 33, 36), -- [Atlas X] folder background
    SectionHeader = Color3.fromRGB(38, 38, 42), -- [Atlas X]
    Control = Color3.fromRGB(45, 45, 50), -- [Atlas X] button / dropdown button background
    ControlHover = Color3.fromRGB(55, 55, 61), -- [Atlas X]
    Stroke = Color3.fromRGB(50, 50, 56), -- [Atlas X]
    Text = Color3.fromRGB(255, 255, 255), -- [Atlas] titles, buttons, notifications: Color3.new(1, 1, 1)
    SubText = Color3.fromRGB(200, 200, 200), -- [Atlas] dropdown items: Color3.new(0.784314, ...)
    Disabled = Color3.fromRGB(110, 110, 118), -- [Atlas X]
    TabSelected = Color3.fromRGB(255, 255, 255), -- [Atlas] tab buttons are white at 0.96 / 0.93 / 0.85 transparency
    Danger = Color3.fromRGB(255, 0, 0), -- [Atlas] console error colour Color3.new(1, 0, 0)
    Warning = Color3.fromRGB(255, 230, 30), -- [Atlas] console warn colour (1, 0.902, 0.118)
    Tooltip = Color3.fromRGB(1, 1, 1), -- [Atlas] tooltip box ImageColor3 (0.0039, 0.0039, 0.0039)
    Accent = Color3.fromRGB(86, 132, 255), -- [Atlas X] default; Atlas's _G.uicolor overrides it
}

-- Accent presets (Config > Interface > Theme).
Theme.Accents = {
    ["Atlas Blue"] = Color3.fromRGB(86, 132, 255),
    ["Honey"] = Color3.fromRGB(245, 180, 40),
    ["Mint"] = Color3.fromRGB(70, 200, 140),
    ["Rose"] = Color3.fromRGB(235, 90, 130),
    ["Violet"] = Color3.fromRGB(150, 105, 255),
    ["Ember"] = Color3.fromRGB(245, 110, 60),
}

Theme.Fonts = {
    Regular = Enum.Font.GothamSemibold, -- [Atlas] descriptions
    Medium = Enum.Font.GothamSemibold,
    Bold = Enum.Font.GothamBold, -- [Atlas] titles, buttons, dropdowns, modal buttons
    Console = Enum.Font.Ubuntu, -- [Atlas] console lines, TextSize 14
}

Theme.Sizes = {
    Window = Vector2.new(620, 400), -- [Atlas X] default; the window can be resized like Atlas's
    MinWindow = Vector2.new(470, 300), -- [Atlas X] smallest size when resizing
    TopBarHeight = 30, -- [Atlas] tab content starts 30 px from the top
    SidebarWidth = 95, -- [Atlas] tab content starts 95 px from the left
    ControlHeight = 20, -- [Atlas] buttons, sliders, dropdown buttons, textboxes: height 20
    ControlGap = 5, -- [Atlas] controls are stacked 25 px apart (y = 0, 25, 50)
    LabelHeight = 17, -- [Atlas] AddLabel: UDim2.new(1, 0, 0, 17)
    SectionHeaderHeight = 25, -- [Atlas] a collapsed folder is 25 px high
    TextSize = 13, -- [Atlas] buttons
    LabelTextSize = 14, -- [Atlas] labels, titles, dropdown items
    SmallTextSize = 11,
    Corner = 4, -- [Atlas] UICorner 4
    TabIndent = "        ", -- [Atlas] tab button text: 8 spaces before the name (icon sits there)
    TextIndent = "   ", -- [Atlas] section, slider and dropdown titles start with 3 spaces
}

Theme.TweenTime = 0.15 -- [Atlas] tab buttons: TweenInfo.new(0.15, Linear, In)
Theme.SectionTweenTime = 0.1 -- [Atlas] folder collapse / arrow rotation
Theme.SliderTweenTime = 0.08 -- [Atlas] slider indicator

-- [Atlas] tab button BackgroundTransparency (atlasCreateHoverFadeHandler,
-- atlasCreateHoverHighlightHandler, atlasSwitchSelectedTab).
Theme.TabTransparency = { Normal = 0.96, Hover = 0.93, Selected = 0.85 }

Theme.CheckMark = utf8.char(10003) -- [Atlas] toggles and list items show a check mark

-- [Atlas] TweenInfo used for every recovered UI tween: Linear, In.
function Theme.tweenInfo(duration)
    return TweenInfo.new(duration or Theme.TweenTime, Enum.EasingStyle.Linear, Enum.EasingDirection.In)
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
