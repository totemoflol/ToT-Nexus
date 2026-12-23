--[[
    UI/Theme.lua
    Colours, fonts, sizes and timings used by the interface, matched to
    Atlas's UI.

    Change colours here, or add a theme to `Theme.Themes` (and `Theme.Order`)
    and it appears in Special > Appearance > Theme. Theme.apply(name) changes
    the whole window live: colours bound to a palette key (Theme.bind, or
    "@Key" in Create), glass surfaces (Theme.glass), dressing functions
    (Theme.style) and, between the Classic and the Modern style, sizes
    (Theme.Sizes and Theme.layout) are applied again.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Util = require("Core/Util")

local Theme = {}

--[[
    Where the values come from:
      [Atlas]       read from the readable Atlas UI code
                    (Research/BSS/atlas/recovery-work/named/pass5-named.lua,
                    handlers 233-236 and the editable UI factories);
      [Atlas shot]  measured from screenshots of Atlas v1.0 running in
                    Roblox (colours sampled from the pixels; sizes measured
                    against the 95 px sidebar and 30 px content offset);
      [ToT Hub]     ToT Hub's own choice where neither shows the value.
]]
Theme.Colors = {
    Window = Color3.fromRGB(21, 22, 24), -- [Atlas shot] window background between folders
    TopBar = Color3.fromRGB(42, 74, 123), -- [Atlas shot] blue title bar (follows the accent)
    Sidebar = Color3.fromRGB(30, 30, 30), -- [Atlas shot] tab sidebar
    SidebarDivider = Color3.fromRGB(56, 56, 56), -- [Atlas shot] line under the Search button
    Section = Color3.fromRGB(27, 27, 29), -- [Atlas] / [Atlas shot] folder body (0.1059, 0.1059, 0.1137)
    SectionHeader = Color3.fromRGB(42, 42, 42), -- [Atlas shot] folder header bar
    Control = Color3.fromRGB(52, 53, 57), -- [Atlas shot] dropdown, textbox and slider background
    ControlHover = Color3.fromRGB(60, 61, 66), -- [ToT Hub]
    SliderFill = Color3.fromRGB(66, 67, 71), -- [Atlas shot] slider indicator
    Stroke = Color3.fromRGB(45, 46, 50), -- [ToT Hub]
    Text = Color3.fromRGB(255, 255, 255), -- [Atlas] / [Atlas shot] labels, buttons, title
    SubText = Color3.fromRGB(207, 207, 209), -- [Atlas shot] folder titles, toggle names, dropdown and textbox text
    TabText = Color3.fromRGB(245, 245, 245), -- [Atlas shot] sidebar tab names and icons
    Disabled = Color3.fromRGB(110, 110, 118), -- [ToT Hub]
    TabSelected = Color3.fromRGB(255, 255, 255), -- [Atlas] tab buttons are white at 0.96 / 0.93 / 0.85 transparency
    Danger = Color3.fromRGB(255, 0, 0), -- [Atlas] console error colour Color3.new(1, 0, 0)
    Warning = Color3.fromRGB(255, 230, 30), -- [Atlas] console warn colour (1, 0.902, 0.118)
    Tooltip = Color3.fromRGB(1, 1, 1), -- [Atlas] tooltip box ImageColor3 (0.0039, 0.0039, 0.0039)
    Accent = Color3.fromRGB(42, 74, 123), -- [Atlas shot] title bar and buttons; Atlas's _G.uicolor overrides it
    ToggleBox = Color3.fromRGB(36, 57, 86), -- [Atlas shot] check box (the accent 40% of the way to the folder colour)
    -- [ToT Hub]
    Hint = Color3.fromRGB(207, 207, 209), -- notes and the names in "name: value" lines (Modern: dimmer)
    Good = Color3.fromRGB(74, 222, 128), -- running, done, balanced
    Caution = Color3.fromRGB(251, 191, 36), -- paused, attention
    Bad = Color3.fromRGB(248, 113, 113), -- failed, full, delete buttons
}

-- Theme presets are defined further down (Theme.Themes).

-- Fonts. Roblox draws Gotham with Montserrat.
Theme.Fonts = {
    Regular = Enum.Font.GothamMedium, -- [Atlas shot] labels and toggle names
    Medium = Enum.Font.GothamMedium,
    Bold = Enum.Font.GothamBold, -- [Atlas] / [Atlas shot] title, folder titles, buttons, dropdowns, sliders, tabs
    Console = Enum.Font.Ubuntu, -- [Atlas] console lines, TextSize 14
}

-- Sizes in px, one table per style. Theme.Sizes is the LIVE one: its values are swapped when a
-- theme of the other style is applied, so read it when you need it (never copy a value into a
-- constant) and place things that depend on it with Theme.layout().
local CLASSIC_SIZES = {
    Window = Vector2.new(790, 420), -- [Atlas shot] about 790 x 420
    MinWindow = Vector2.new(560, 300), -- [ToT Hub] smallest size when resizing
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
    CardCorner = 7,
    WindowCorner = 12, -- the main window (Atlas used 6)
    -- [Atlas shot] folder body: controls start 10 px from the left and top;
    -- text may run to 6 px from the right, sliders stop 16 px from it
    -- (SliderInset); 9 px below the last control.
    SectionPadding = { Top = 10, Right = 6, Bottom = 9, Left = 10 },
    SliderInset = 10,
}

-- The Modern style is roomier (easier to press on a phone) and lets every control run the full
-- width of its card, so the right edges line up.
local MODERN_SIZES = {
    Window = CLASSIC_SIZES.Window,
    MinWindow = CLASSIC_SIZES.MinWindow,
    TitleBarHeight = 40,
    TopBarHeight = 40,
    SidebarWidth = 126, -- 8 margin + 110 card + 8 gap
    SidebarButtonHeight = 23, -- all 13 tabs fit the default window
    SidebarButtonGap = 2,
    ControlHeight = 24,
    ControlGap = 6,
    LabelHeight = 16,
    SectionHeaderHeight = 32,
    SectionGap = 8,
    ControlWidth = 211, -- not used: Modern controls fill the card
    WideControlWidth = 263,
    ButtonPadding = 10,
    TextSize = 13,
    LabelTextSize = 13,
    TabTextSize = 13,
    TitleTextSize = 15,
    SmallTextSize = 12,
    Corner = 7,
    CardCorner = 10,
    WindowCorner = 14,
    SectionPadding = { Top = 9, Right = 11, Bottom = 11, Left = 11 },
    SliderInset = 0,
}

Theme.Sizes = table.clone(MODERN_SIZES)
Theme.TextIndent = "   " -- [Atlas] folder, slider and dropdown titles start with 3 spaces (Classic)

Theme.TweenTime = 0.15 -- [Atlas] tab buttons: TweenInfo.new(0.15, Linear, In)
Theme.SectionTweenTime = 0.1 -- [Atlas] folder collapse / arrow rotation
Theme.SliderTweenTime = 0.08 -- [Atlas] slider indicator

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
-- A theme is:
--   Colors    a full palette (every key of Theme.Colors, plus Accent2, the
--             second colour of gradients);
--   Style     "Modern", or "Classic" (a flat look no theme uses since 2026-12-23)
--             (roomier rows, floating cards on the scene, sliding toggles,
--             quiet buttons with one accent; see UI/Style.lua);
--   Glass     how see-through the sidebar and the cards are;
--   Backdrop  what UI/Backdrop.lua draws behind the window.

local function rgb(r, g, b)
    return Color3.fromRGB(r, g, b)
end

local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.new(1, 1, 1)

-- Builds a palette from a few base colours; every other surface is mixed
-- from them.
local function derive(spec)
    local text = spec.text or WHITE
    local accent = spec.accent
    return {
        Window = spec.window,
        TopBar = Theme.mix(spec.window, accent, 0.22),
        Sidebar = spec.sidebar,
        SidebarDivider = Theme.mix(spec.sidebar, text, 0.12),
        Section = spec.section,
        SectionHeader = spec.header,
        Control = spec.control,
        ControlHover = Theme.mix(spec.control, text, 0.07),
        SliderFill = Theme.mix(spec.control, text, 0.14),
        Stroke = Theme.mix(spec.control, spec.section, 0.5),
        Text = text,
        SubText = Theme.mix(text, spec.window, 0.08), -- toggle names, values: near full brightness so scenes behind never swallow them
        TabText = Theme.mix(text, spec.window, 0.03),
        Hint = Theme.mix(text, spec.window, 0.27),
        Disabled = Theme.mix(text, spec.window, 0.42),
        TabSelected = Theme.mix(accent, WHITE, 0.25),
        Danger = Theme.Colors.Danger,
        Warning = Theme.Colors.Warning,
        Tooltip = Theme.mix(spec.window, BLACK, 0.6),
        Accent = accent,
        Accent2 = spec.accent2 or accent,
        ToggleBox = Theme.mix(accent, spec.section, 0.4),
        Good = Theme.Colors.Good,
        Caution = Theme.Colors.Caution,
        Bad = Theme.Colors.Bad,
    }
end

-- The scene is seen between the cards and behind the title bar; the cards themselves let only a
-- hint of it through, so it never competes with the text on them.
local MODERN_GLASS = { Sidebar = 0.2, Section = 0.12 }
local BRIGHT_GLASS = { Sidebar = 0.12, Section = 0.07 } -- bright scenes

local function modern(spec, backdrop, glass)
    return { Colors = derive(spec), Style = "Modern", Glass = glass or MODERN_GLASS, Backdrop = backdrop }
end

Theme.Themes = {
    -- The default: graphite with the badge's yellow; one glow of its tear blue behind the window.
    ["ToT"] = modern({
        window = rgb(17, 17, 20), sidebar = rgb(25, 25, 29), section = rgb(29, 29, 34),
        header = rgb(40, 40, 46), control = rgb(54, 54, 62),
        accent = rgb(255, 200, 64), accent2 = rgb(255, 224, 130), text = rgb(250, 249, 245),
    }, {
        Kind = "ambient",
        Gradient = { rgb(30, 30, 35), rgb(15, 15, 18) },
        Rotation = 120,
        Orbs = { rgb(214, 158, 36), rgb(52, 140, 214) },
    }),

    -- Black and the green of the ToT Hub picture.
    ["Neon"] = modern({
        window = rgb(5, 9, 6), sidebar = rgb(10, 16, 11), section = rgb(13, 20, 14),
        header = rgb(20, 31, 21), control = rgb(29, 45, 31),
        accent = rgb(78, 228, 44), accent2 = rgb(178, 255, 120), text = rgb(240, 252, 238),
    }, {
        Kind = "ambient",
        Gradient = { rgb(9, 20, 10), rgb(2, 5, 3) },
        Rotation = 120,
        Orbs = { rgb(40, 190, 24), rgb(18, 120, 52) },
        Stars = 24,
    }),

    -- Animated scenes ----------------------------------------------------------
    ["Galaxy"] = modern({
        window = rgb(9, 7, 22), sidebar = rgb(14, 11, 33), section = rgb(17, 13, 40),
        header = rgb(25, 19, 56), control = rgb(35, 27, 74),
        accent = rgb(139, 92, 246), accent2 = rgb(236, 72, 153), text = rgb(241, 237, 255),
    }, {
        Kind = "galaxy",
        Gradient = { rgb(5, 4, 18), rgb(20, 9, 46), rgb(6, 9, 34) },
        Rotation = 55,
        Band = rgb(196, 181, 253),
        Nebulae = {
            { X = 0.18, Y = 0.28, Size = 380, Colors = { rgb(147, 51, 234), rgb(236, 72, 153) } },
            { X = 0.82, Y = 0.74, Size = 440, Colors = { rgb(37, 99, 235), rgb(99, 102, 241) } },
            { X = 0.58, Y = 0.06, Size = 260, Colors = { rgb(219, 39, 119), rgb(168, 85, 247) } },
        },
        Meteor = rgb(167, 139, 250),
    }),
    ["Aurora"] = modern({
        window = rgb(5, 14, 20), sidebar = rgb(8, 22, 30), section = rgb(9, 26, 34),
        header = rgb(13, 38, 48), control = rgb(19, 53, 65),
        accent = rgb(45, 212, 191), accent2 = rgb(167, 139, 250), text = rgb(236, 254, 250),
    }, {
        Kind = "aurora",
        Gradient = { rgb(3, 7, 20), rgb(6, 20, 34), rgb(9, 32, 40) },
        Rotation = 90,
        Bands = {
            { Y = 0.12, Low = rgb(74, 222, 128), High = rgb(167, 139, 250), Rays = 24 },
            { Y = 0.24, Low = rgb(45, 212, 191), High = rgb(56, 189, 248), Rays = 18 },
        },
        Mountains = { rgb(10, 26, 34), rgb(4, 12, 18) },
    }),
    ["Ocean"] = modern({
        window = rgb(4, 16, 28), sidebar = rgb(6, 24, 40), section = rgb(7, 29, 47),
        header = rgb(10, 41, 65), control = rgb(14, 55, 85),
        accent = rgb(14, 165, 233), accent2 = rgb(45, 212, 191), text = rgb(236, 248, 255),
    }, {
        Kind = "ocean",
        Gradient = { rgb(10, 70, 104), rgb(5, 34, 62), rgb(2, 12, 28) },
        Rotation = 90,
        Light = rgb(186, 230, 253),
    }),
    ["Sakura"] = modern({
        window = rgb(30, 18, 27), sidebar = rgb(40, 24, 36), section = rgb(45, 27, 41),
        header = rgb(61, 36, 55), control = rgb(79, 46, 71),
        accent = rgb(244, 114, 182), accent2 = rgb(251, 191, 136), text = rgb(255, 241, 246),
    }, {
        Kind = "sakura",
        Gradient = { rgb(98, 42, 82), rgb(60, 27, 60), rgb(30, 16, 33) },
        Rotation = 90,
        Moon = rgb(255, 228, 236),
        Petals = { rgb(255, 196, 214), rgb(251, 164, 194), rgb(255, 222, 232) },
        Bokeh = rgb(244, 114, 182),
    }),
    ["Inferno"] = modern({
        window = rgb(18, 8, 6), sidebar = rgb(28, 12, 9), section = rgb(33, 14, 10),
        header = rgb(49, 20, 13), control = rgb(67, 28, 18),
        accent = rgb(249, 115, 22), accent2 = rgb(250, 204, 21), text = rgb(255, 243, 235),
    }, {
        Kind = "inferno",
        Gradient = { rgb(10, 4, 5), rgb(28, 9, 7), rgb(66, 18, 6) },
        Rotation = 90,
        Heat = { rgb(239, 68, 68), rgb(249, 115, 22), rgb(250, 204, 21) },
    }),
    ["Honey"] = modern({
        window = rgb(22, 16, 8), sidebar = rgb(32, 23, 11), section = rgb(37, 26, 12),
        header = rgb(53, 37, 16), control = rgb(71, 50, 22),
        accent = rgb(245, 158, 11), accent2 = rgb(253, 224, 71), text = rgb(255, 248, 230),
    }, {
        Kind = "honey",
        Gradient = { rgb(50, 32, 10), rgb(31, 21, 8), rgb(19, 12, 5) },
        Rotation = 70,
        Comb = rgb(251, 191, 36),
        Pollen = rgb(253, 224, 71),
    }),

    -- Calm themes: a gradient and a few slow glows ------------------------------
    ["Midnight"] = modern({
        window = rgb(4, 4, 8), sidebar = rgb(10, 10, 15), section = rgb(13, 13, 19),
        header = rgb(21, 21, 29), control = rgb(31, 31, 42),
        accent = rgb(99, 102, 241), accent2 = rgb(56, 189, 248),
    }, {
        Kind = "ambient",
        Gradient = { rgb(3, 3, 8), rgb(8, 8, 18) },
        Rotation = 90,
        Orbs = { rgb(79, 70, 229), rgb(14, 116, 144) },
        Stars = 30,
    }),
    ["Mint"] = modern({
        window = rgb(8, 20, 17), sidebar = rgb(11, 29, 25), section = rgb(12, 34, 29),
        header = rgb(17, 48, 41), control = rgb(24, 65, 55),
        accent = rgb(16, 185, 129), accent2 = rgb(110, 231, 183), text = rgb(236, 253, 245),
    }, {
        Kind = "ambient",
        Gradient = { rgb(6, 26, 22), rgb(5, 16, 14) },
        Rotation = 120,
        Orbs = { rgb(16, 185, 129), rgb(20, 184, 166) },
    }),
    ["Rose"] = modern({
        window = rgb(22, 10, 16), sidebar = rgb(32, 14, 23), section = rgb(37, 16, 27),
        header = rgb(53, 22, 38), control = rgb(71, 30, 51),
        accent = rgb(225, 29, 72), accent2 = rgb(251, 113, 133), text = rgb(255, 241, 242),
    }, {
        Kind = "ambient",
        Gradient = { rgb(34, 12, 22), rgb(16, 7, 12) },
        Rotation = 120,
        Orbs = { rgb(225, 29, 72), rgb(219, 39, 119) },
    }),
    ["Violet"] = modern({
        window = rgb(15, 10, 26), sidebar = rgb(22, 15, 38), section = rgb(26, 18, 45),
        header = rgb(37, 25, 63), control = rgb(51, 34, 85),
        accent = rgb(124, 58, 237), accent2 = rgb(192, 132, 252), text = rgb(245, 240, 255),
    }, {
        Kind = "ambient",
        Gradient = { rgb(24, 14, 44), rgb(11, 7, 20) },
        Rotation = 120,
        Orbs = { rgb(124, 58, 237), rgb(192, 38, 211) },
    }),
    ["Ember"] = modern({
        window = rgb(20, 11, 8), sidebar = rgb(30, 16, 11), section = rgb(35, 18, 12),
        header = rgb(51, 26, 17), control = rgb(69, 35, 23),
        accent = rgb(234, 88, 12), accent2 = rgb(251, 146, 60), text = rgb(255, 244, 236),
    }, {
        Kind = "ambient",
        Gradient = { rgb(32, 14, 8), rgb(15, 8, 6) },
        Rotation = 120,
        Orbs = { rgb(234, 88, 12), rgb(220, 38, 38) },
    }),
    ["Sunset"] = modern({
        window = rgb(24, 12, 24), sidebar = rgb(34, 16, 32), section = rgb(39, 18, 37),
        header = rgb(57, 25, 51), control = rgb(77, 34, 67),
        accent = rgb(251, 113, 133), accent2 = rgb(251, 191, 36), text = rgb(255, 242, 240),
    }, {
        Kind = "sunset",
        Gradient = { rgb(46, 16, 52), rgb(92, 30, 60), rgb(150, 60, 50) },
        Rotation = 90,
        Sun = rgb(253, 186, 116),
        Orbs = { rgb(244, 63, 94), rgb(168, 85, 247) },
    }, BRIGHT_GLASS),
}

Theme.Order = {
    "ToT", "Neon", "Galaxy", "Aurora", "Ocean", "Sakura", "Inferno", "Honey",
    "Midnight", "Mint", "Rose", "Violet", "Ember", "Sunset",
}

Theme.Current = "ToT"
Theme.Style = Theme.Themes.ToT.Style
Theme.Glass = table.clone(Theme.Themes.ToT.Glass)
for colorKey, color in pairs(Theme.Themes.ToT.Colors) do
    Theme.Colors[colorKey] = color
end

-- Everything that follows the theme is registered here; Theme.apply walks these lists instead of
-- the whole window. Util.instanceMap keeps entries while the instance is on screen and drops
-- those of destroyed instances by itself (tooltips, list items, notifications come and go).
local bound = Util.instanceMap() -- instance -> { property = colour key }
local glassed = Util.instanceMap() -- instance -> { Key, Floor }
local styled = Util.instanceMap() -- instance -> { fn, ... }
local placed = Util.instanceMap() -- instance -> { fn, ... }
local listeners = {}

-- The colour property follows Theme.Colors[colorKey]. Create() does this for you: write
-- BackgroundColor3 = "@Section".
function Theme.bind(instance, property, colorKey)
    local properties = bound[instance]
    if not properties then
        properties = {}
        bound[instance] = properties
    end
    properties[property] = colorKey
    instance[property] = Theme.Colors[colorKey]
    return instance
end

-- Makes `instance` see-through by the theme's Glass[key] (at least `floor`).
function Theme.glass(instance, key, floor)
    glassed[instance] = { Key = key, Floor = floor or 0 }
    instance.BackgroundTransparency = math.max(floor or 0, Theme.Glass[key] or 0)
    return instance
end

local function add(registry, instance, fn)
    local list = registry[instance]
    if list then
        table.insert(list, fn)
    else
        registry[instance] = { fn }
    end
end

local function run(what, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        Logger.debug(("Theme %s failed: %s"):format(what, tostring(err)))
    end
end

-- fn(instance, style, colors) dresses `instance` for the current theme; it
-- runs now and after every theme change (and on Theme.restyle(instance)).
function Theme.style(instance, fn)
    add(styled, instance, fn)
    run("style", fn, instance, Theme.Style, Theme.Colors)
    return instance
end

function Theme.restyle(instance)
    for _, fn in ipairs(styled[instance] or {}) do
        run("style", fn, instance, Theme.Style, Theme.Colors)
    end
end

-- fn(instance, sizes, modern) places `instance`; it runs now and when a theme of the other style
-- (Classic / Modern) is applied: the two have different sizes.
function Theme.layout(instance, fn)
    add(placed, instance, fn)
    run("layout", fn, instance, Theme.Sizes, Theme.Style == "Modern")
    return instance
end

function Theme.isModern()
    return Theme.Style == "Modern"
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

-- Calls fn(instance, entry) for everything registered so far. A copy is walked: layout functions
-- rebuild parts of the window, which registers new instances while this runs.
local function each(registry, fn)
    for instance, entry in pairs(table.clone(registry)) do
        if instance.Parent then
            fn(instance, entry)
        end
    end
end

local function refresh(theme, styleChanged)
    if styleChanged then
        each(placed, function(instance, list)
            for _, fn in ipairs(list) do
                run("layout", fn, instance, Theme.Sizes, Theme.Style == "Modern")
            end
        end)
    end
    each(bound, function(instance, properties)
        for property, colorKey in pairs(properties) do
            instance[property] = Theme.Colors[colorKey]
        end
    end)
    each(glassed, function(instance, info)
        instance.BackgroundTransparency = math.max(info.Floor, Theme.Glass[info.Key] or 0)
    end)
    each(styled, function(instance, list)
        for _, fn in ipairs(list) do
            run("style", fn, instance, Theme.Style, Theme.Colors)
        end
    end)
    for _, listener in ipairs(table.clone(listeners)) do
        run("listener", listener, Theme.Current, theme)
    end
end

-- Themes that are gone, in saved configs.
Theme.Aliases = { ["Atlas Blue"] = "ToT", ["Classic Blue"] = "ToT" }

-- Switches to the theme called `name`. Returns false for an unknown one.
function Theme.apply(name)
    name = Theme.Aliases[name] or name
    local theme = Theme.Themes[name]
    if not theme then
        return false
    end
    if name == Theme.Current then
        return true
    end
    local styleChanged = theme.Style ~= Theme.Style
    Theme.Current = name
    Theme.Style = theme.Style
    for key, color in pairs(theme.Colors) do
        Theme.Colors[key] = color
    end
    for key, value in pairs(theme.Glass) do
        Theme.Glass[key] = value
    end
    if styleChanged then
        for key, value in pairs(theme.Style == "Modern" and MODERN_SIZES or CLASSIC_SIZES) do
            Theme.Sizes[key] = value
        end
    end
    refresh(theme, styleChanged)
    return true
end

function Theme.names()
    return table.clone(Theme.Order)
end

return Theme
