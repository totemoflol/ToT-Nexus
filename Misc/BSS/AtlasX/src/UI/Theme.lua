--[[
    UI/Theme.lua
    Colours, fonts, sizes and timings used by the interface, matched to
    Atlas's UI.

    Change colours here, or add a theme to `Theme.Themes` (and `Theme.Order`)
    and it appears in Config > Interface > Theme. Theme.apply(name) recolours
    the whole window live: every colour that belongs to the old palette is
    swapped for the matching colour of the new one.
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

-- Theme presets are defined further down (Theme.Themes).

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

-------------------------------------------------------------------------------
-- Themes
-------------------------------------------------------------------------------
-- A theme is a full palette (every key of Theme.Colors), a "Glass" table (how
-- see-through the sidebar and folder bodies are, so an animated backdrop
-- shows through) and an optional "Backdrop" description for UI/Backdrop.lua.
-- Atlas Blue is Atlas's own look (the values above) and is the default.

local function rgb(r, g, b)
    return Color3.fromRGB(r, g, b)
end

local BLACK = Color3.new(0, 0, 0)

-- Builds a palette from a few base colours; every other surface is mixed
-- from them.
local function derive(spec)
    local text = spec.text or rgb(255, 255, 255)
    local accent = spec.accent
    local palette = {
        Window = spec.window,
        TopBar = accent,
        Sidebar = spec.sidebar,
        SidebarDivider = Theme.mix(spec.sidebar, text, 0.12),
        Section = spec.section,
        SectionHeader = spec.header,
        Control = spec.control,
        ControlHover = Theme.mix(spec.control, text, 0.07),
        SliderFill = Theme.mix(spec.control, text, 0.14),
        Stroke = Theme.mix(spec.control, spec.section, 0.5),
        Text = text,
        SubText = Theme.mix(text, spec.window, 0.2),
        TabText = Theme.mix(text, spec.window, 0.04),
        Disabled = Theme.mix(text, spec.window, 0.55),
        TabSelected = text,
        Danger = Theme.Colors.Danger,
        Warning = Theme.Colors.Warning,
        Tooltip = Theme.mix(spec.window, BLACK, 0.7),
        Accent = accent,
        ToggleBox = Theme.mix(accent, spec.section, 0.4),
    }
    return palette
end

local function theme(spec, glass, backdrop)
    return { Colors = derive(spec), Glass = glass or { Sidebar = 0, Section = 0 }, Backdrop = backdrop }
end

local ATLAS = {}
for key, color in pairs(Theme.Colors) do
    ATLAS[key] = color
end

local GLASS = { Sidebar = 0.3, Section = 0.28 }

Theme.Themes = {
    ["Atlas Blue"] = { Colors = ATLAS, Glass = { Sidebar = 0, Section = 0 } },
    ["Midnight"] = theme({
        window = rgb(3, 3, 5), sidebar = rgb(11, 11, 14), section = rgb(8, 8, 11),
        header = rgb(24, 24, 30), control = rgb(32, 32, 40), accent = rgb(70, 110, 200),
    }),
    ["Honey"] = theme({
        window = rgb(24, 21, 16), sidebar = rgb(34, 30, 22), section = rgb(30, 26, 19),
        header = rgb(54, 46, 31), control = rgb(64, 55, 38), accent = rgb(150, 105, 25),
        text = rgb(255, 250, 238),
    }),
    ["Mint"] = theme({
        window = rgb(15, 23, 21), sidebar = rgb(22, 33, 30), section = rgb(19, 28, 25),
        header = rgb(32, 49, 43), control = rgb(38, 59, 52), accent = rgb(35, 120, 85),
        text = rgb(240, 255, 249),
    }),
    ["Ocean"] = theme({
        window = rgb(9, 21, 31), sidebar = rgb(13, 31, 45), section = rgb(11, 26, 38),
        header = rgb(20, 50, 72), control = rgb(26, 62, 88), accent = rgb(20, 120, 170),
        text = rgb(238, 248, 255),
    }),
    ["Rose"] = theme({
        window = rgb(24, 17, 21), sidebar = rgb(35, 23, 29), section = rgb(30, 20, 26),
        header = rgb(53, 33, 44), control = rgb(63, 40, 53), accent = rgb(140, 50, 80),
        text = rgb(255, 242, 247),
    }),
    ["Violet"] = theme({
        window = rgb(19, 17, 26), sidebar = rgb(27, 24, 38), section = rgb(24, 21, 33),
        header = rgb(41, 35, 59), control = rgb(49, 42, 71), accent = rgb(85, 60, 150),
        text = rgb(246, 242, 255),
    }),
    ["Ember"] = theme({
        window = rgb(24, 17, 15), sidebar = rgb(35, 23, 20), section = rgb(31, 21, 18),
        header = rgb(55, 35, 29), control = rgb(67, 43, 36), accent = rgb(150, 65, 35),
        text = rgb(255, 245, 238),
    }),
    ["Sunset"] = theme({
        window = rgb(26, 16, 28), sidebar = rgb(38, 22, 40), section = rgb(33, 19, 36),
        header = rgb(63, 32, 58), control = rgb(75, 38, 67), accent = rgb(205, 80, 95),
        text = rgb(255, 240, 240),
    }),
    -- Animated themes: the backdrop draws behind the window and shows
    -- through the sidebar and folder bodies.
    ["Galaxy"] = theme({
        window = rgb(8, 6, 20), sidebar = rgb(14, 10, 34), section = rgb(13, 9, 32),
        header = rgb(31, 21, 68), control = rgb(40, 28, 84), accent = rgb(112, 62, 204),
        text = rgb(242, 237, 255),
    }, GLASS, {
        Kind = "galaxy",
        Rotation = 60,
        Gradient = { rgb(6, 5, 22), rgb(24, 9, 52), rgb(7, 10, 40) },
        Nebulae = {
            { X = 0.2, Y = 0.3, Size = 330, Color = rgb(150, 60, 220) },
            { X = 0.78, Y = 0.7, Size = 380, Color = rgb(50, 90, 230) },
            { X = 0.55, Y = 0.1, Size = 240, Color = rgb(230, 70, 160) },
        },
        Stars = 55,
        Shooting = true,
    }),
    ["Aurora"] = theme({
        window = rgb(6, 15, 19), sidebar = rgb(10, 24, 30), section = rgb(9, 21, 27),
        header = rgb(18, 49, 57), control = rgb(24, 61, 71), accent = rgb(30, 150, 130),
        text = rgb(236, 255, 250),
    }, GLASS, {
        Kind = "aurora",
        Rotation = 90,
        Gradient = { rgb(4, 10, 24), rgb(6, 20, 30), rgb(5, 14, 20) },
        Bands = {
            { Color = rgb(60, 255, 150), Y = 0.12 },
            { Color = rgb(40, 220, 220), Y = 0.3 },
            { Color = rgb(150, 90, 255), Y = 0.2 },
        },
        Stars = 28,
        Shooting = false,
    }),
    ["Sakura"] = theme({
        window = rgb(27, 18, 25), sidebar = rgb(40, 26, 35), section = rgb(35, 23, 31),
        header = rgb(68, 40, 57), control = rgb(82, 48, 68), accent = rgb(200, 100, 140),
        text = rgb(255, 241, 246),
    }, GLASS, {
        Kind = "particles",
        Rotation = 90,
        Gradient = { rgb(36, 20, 36), rgb(24, 15, 26) },
        Direction = "down",
        Shape = "petal",
        Colors = { rgb(255, 183, 206), rgb(255, 160, 190), rgb(255, 214, 226) },
        Interval = 0.55,
        Max = 16,
        Time = { 6, 10 },
    }),
    ["Inferno"] = theme({
        window = rgb(20, 10, 8), sidebar = rgb(32, 15, 11), section = rgb(28, 13, 10),
        header = rgb(59, 26, 17), control = rgb(73, 32, 21), accent = rgb(212, 82, 22),
        text = rgb(255, 242, 232),
    }, GLASS, {
        Kind = "particles",
        Rotation = 90,
        Gradient = { rgb(12, 6, 8), rgb(30, 12, 8), rgb(70, 22, 8) },
        Direction = "up",
        Shape = "ember",
        Colors = { rgb(255, 150, 40), rgb(255, 100, 30), rgb(255, 205, 80) },
        Interval = 0.22,
        Max = 28,
        Time = { 3.5, 6.5 },
    }),
}

Theme.Order = {
    "Atlas Blue", "Midnight", "Honey", "Mint", "Ocean", "Rose", "Violet", "Ember", "Sunset",
    "Galaxy", "Aurora", "Sakura", "Inferno",
}

Theme.Glass = { Sidebar = 0, Section = 0 }
Theme.Current = "Atlas Blue"

-- Registry of instance properties that follow a theme colour.
local bound = setmetatable({}, { __mode = "k" })
-- Instances whose BackgroundTransparency follows Theme.Glass[key] (never
-- below `floor`).
local glassed = setmetatable({}, { __mode = "k" })
-- Roots whose descendants are recoloured when the theme changes.
local roots = setmetatable({}, { __mode = "k" })
local listeners = {}

function Theme.bind(instance, property, colorKey)
    bound[instance] = bound[instance] or {}
    bound[instance][property] = colorKey
    instance[property] = Theme.Colors[colorKey]
    return instance
end

-- Makes `instance` see-through by the theme's Glass[key] (at least `floor`).
function Theme.glass(instance, key, floor)
    glassed[instance] = { Key = key, Floor = floor or 0 }
    instance.BackgroundTransparency = math.max(floor or 0, Theme.Glass[key] or 0)
    return instance
end

function Theme.addRoot(instance)
    roots[instance] = true
end

-- fn(name, theme) runs after every theme change; returns a function that
-- removes it.
function Theme.onApply(fn)
    table.insert(listeners, fn)
    return function()
        local index = table.find(listeners, fn)
        if index then
            table.remove(listeners, index)
        end
    end
end

function Theme.current()
    return Theme.Themes[Theme.Current]
end

-- Colours are compared by their 0-255 values (an instance stores floats).
local function key(color)
    return math.floor(color.R * 255 + 0.5) * 65536 + math.floor(color.G * 255 + 0.5) * 256 + math.floor(color.B * 255 + 0.5)
end

local MAPPED = {
    "Window", "Sidebar", "SidebarDivider", "Section", "SectionHeader", "Control", "ControlHover",
    "SliderFill", "Stroke", "Text", "SubText", "TabText", "Disabled", "Tooltip", "Accent", "ToggleBox",
}

local SKIP = { Backdrop = true, AtlasXLogo = true }

local COLOR_PROPERTIES = {
    { "GuiObject", "BackgroundColor3" },
    { "TextLabel", "TextColor3" },
    { "TextButton", "TextColor3" },
    { "TextBox", "TextColor3" },
    { "TextBox", "PlaceholderColor3" },
    { "ImageLabel", "ImageColor3" },
    { "ImageButton", "ImageColor3" },
    { "ScrollingFrame", "ScrollBarImageColor3" },
    { "UIStroke", "Color" },
}

local function recolor(instance, map)
    for _, entry in ipairs(COLOR_PROPERTIES) do
        if instance:IsA(entry[1]) then
            local current = instance[entry[2]]
            local replacement = map[key(current)]
            if replacement then
                instance[entry[2]] = replacement
            end
        end
    end
    for _, child in ipairs(instance:GetChildren()) do
        if not SKIP[child.Name] then
            recolor(child, map)
        end
    end
end

-- Switches to the theme called `name`: every colour in the interface changes
-- to the matching colour of the new palette.
function Theme.apply(name)
    local new = Theme.Themes[name]
    if not new then
        return false
    end
    if name == Theme.Current then
        -- same palette: nothing to recolour, but backdrops may not be shown yet
        for _, listener in ipairs(listeners) do
            pcall(listener, name, new)
        end
        return true
    end
    local map = {}
    for _, colorKey in ipairs(MAPPED) do
        local oldKey = key(Theme.Colors[colorKey])
        if map[oldKey] == nil then
            map[oldKey] = new.Colors[colorKey]
        end
    end
    Theme.Current = name
    for colorKey, color in pairs(new.Colors) do
        Theme.Colors[colorKey] = color
    end
    Theme.Glass.Sidebar = new.Glass.Sidebar
    Theme.Glass.Section = new.Glass.Section
    for root in pairs(roots) do
        if root.Parent then
            pcall(recolor, root, map)
        end
    end
    for instance, properties in pairs(bound) do
        if instance.Parent then
            for property, colorKey in pairs(properties) do
                pcall(function()
                    instance[property] = Theme.Colors[colorKey]
                end)
            end
        end
    end
    for instance, info in pairs(glassed) do
        if instance.Parent then
            pcall(function()
                instance.BackgroundTransparency = math.max(info.Floor, Theme.Glass[info.Key] or 0)
            end)
        end
    end
    for _, listener in ipairs(listeners) do
        pcall(listener, name, new)
    end
    return true
end

Theme.setAccent = Theme.apply -- old name

function Theme.names()
    return table.clone(Theme.Order)
end

Theme.accentNames = Theme.names -- old name

return Theme
