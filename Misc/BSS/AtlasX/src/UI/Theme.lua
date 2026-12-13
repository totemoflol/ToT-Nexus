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
-- A theme is:
--   Colors    a full palette (every key of Theme.Colors, plus Accent2, the
--             second colour of gradients);
--   Style     "Classic" (Atlas's flat look; Atlas Blue only) or "Modern"
--             (window shadow and border, tinted title bar with an accent
--             line, glass cards with fine edges, a pill on the selected tab,
--             gradient buttons and check boxes; see UI/Style.lua);
--   Glass     how see-through the title bar, sidebar and folder bodies are,
--             so the backdrop shows through;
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
        Disabled = Theme.mix(text, spec.window, 0.42),
        TabSelected = Theme.mix(accent, WHITE, 0.25),
        Danger = Theme.Colors.Danger,
        Warning = Theme.Colors.Warning,
        Tooltip = Theme.mix(spec.window, BLACK, 0.6),
        Accent = accent,
        Accent2 = spec.accent2 or accent,
        ToggleBox = Theme.mix(accent, spec.section, 0.4),
    }
end

local MODERN_GLASS = { TopBar = 0.12, Sidebar = 0.34, Section = 0.26 }
-- bright scenes show less through, so text stays readable
local BRIGHT_GLASS = { TopBar = 0.08, Sidebar = 0.18, Section = 0.14 }
local NO_GLASS = { TopBar = 0, Sidebar = 0, Section = 0 }

local function modern(spec, backdrop, glass)
    return { Colors = derive(spec), Style = "Modern", Glass = glass or MODERN_GLASS, Backdrop = backdrop }
end

local ATLAS = {}
for colorKey, color in pairs(Theme.Colors) do
    ATLAS[colorKey] = color
end
ATLAS.Accent2 = ATLAS.Accent

Theme.Themes = {
    ["Classic Blue"] = { Colors = ATLAS, Style = "Classic", Glass = NO_GLASS },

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
    "Classic Blue", "Galaxy", "Aurora", "Ocean", "Sakura", "Inferno", "Honey",
    "Midnight", "Mint", "Rose", "Violet", "Ember", "Sunset",
}

Theme.Current = "Classic Blue"
Theme.Glass = table.clone(NO_GLASS)
Theme.Style = "Classic"
Theme.Colors.Accent2 = ATLAS.Accent2

-- Tab button transparency per style. [Atlas] Classic: white at 0.96 / 0.93 /
-- 0.85. Modern: the button is an accent gradient, hidden until hovered.
local TAB_TRANSPARENCY = {
    Classic = { Normal = 0.96, Hover = 0.93, Selected = 0.85 },
    Modern = { Normal = 1, Hover = 0.9, Selected = 0.62 },
}

-- The registries hold their instances strongly: a weak key would let Lua
-- collect an instance's wrapper while the instance is still on screen, and
-- its entry would silently vanish. Entries of destroyed instances (no
-- parent) are dropped on the next theme change.
-- Instance properties that follow a theme colour.
local bound = {}
-- Instances whose BackgroundTransparency follows Theme.Glass[key] (never
-- below `floor`).
local glassed = {}
-- Instances restyled by a function on every theme change (UI/Style.lua).
local styled = {}
-- Roots whose descendants are recoloured when the theme changes.
local roots = {}
local listeners = {}

local function prune(registry)
    for instance in pairs(registry) do
        if instance.Parent == nil then
            registry[instance] = nil
        end
    end
end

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

-- fn(instance, style, colors) dresses `instance` for the current theme; it
-- runs now and after every theme change (and on Theme.restyle(instance)).
function Theme.style(instance, fn)
    styled[instance] = fn
    pcall(fn, instance, Theme.Style, Theme.Colors)
    return instance
end

function Theme.restyle(instance)
    local fn = styled[instance]
    if fn then
        pcall(fn, instance, Theme.Style, Theme.Colors)
    end
end

function Theme.isModern()
    return Theme.Style == "Modern"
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

-- Which palette keys a property can hold, in priority order (when two keys
-- share a colour in the old palette, the first wins; anything ambiguous is
-- bound or styled explicitly, which runs after the sweep).
local MAPS = {
    Background = {
        "Window", "Sidebar", "SidebarDivider", "Section", "SectionHeader", "Control", "ControlHover",
        "SliderFill", "Stroke", "Text", "Tooltip", "Accent", "ToggleBox", "SubText", "TabText",
    },
    Text = { "Text", "SubText", "TabText", "Disabled", "Accent" },
    Stroke = { "Stroke", "Text", "SubText", "TabText", "Disabled", "Control", "Accent" },
}

local SKIP = { Backdrop = true, AtlasXLogo = true, Shadow = true }

local COLOR_PROPERTIES = {
    { "GuiObject", "BackgroundColor3", "Background" },
    { "TextLabel", "TextColor3", "Text" },
    { "TextButton", "TextColor3", "Text" },
    { "TextBox", "TextColor3", "Text" },
    { "TextBox", "PlaceholderColor3", "Text" },
    { "ImageLabel", "ImageColor3", "Text" },
    { "ImageButton", "ImageColor3", "Text" },
    { "ScrollingFrame", "ScrollBarImageColor3", "Stroke" },
    { "UIStroke", "Color", "Stroke" },
}

local function recolor(instance, maps)
    for _, entry in ipairs(COLOR_PROPERTIES) do
        if instance:IsA(entry[1]) then
            local replacement = maps[entry[3]][key(instance[entry[2]])]
            if replacement then
                instance[entry[2]] = replacement
            end
        end
    end
    for _, child in ipairs(instance:GetChildren()) do
        if not SKIP[child.Name] then
            recolor(child, maps)
        end
    end
end

local function refreshAll(new)
    prune(bound)
    prune(glassed)
    prune(styled)
    prune(roots)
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
    for instance, fn in pairs(styled) do
        if instance.Parent then
            pcall(fn, instance, Theme.Style, Theme.Colors)
        end
    end
    for _, listener in ipairs(listeners) do
        pcall(listener, Theme.Current, new)
    end
end

-- Switches to the theme called `name`: every colour in the interface changes
-- to the matching colour of the new palette, then bound, glass and styled
-- instances are refreshed.
-- Saved configs from before the rename.
Theme.Aliases = { ["Atlas Blue"] = "Classic Blue" }

function Theme.apply(name)
    name = Theme.Aliases[name] or name
    local new = Theme.Themes[name]
    if not new then
        return false
    end
    if name ~= Theme.Current then
        local maps = {}
        for property, keys in pairs(MAPS) do
            local map = {}
            for _, colorKey in ipairs(keys) do
                local oldKey = key(Theme.Colors[colorKey])
                if map[oldKey] == nil then
                    map[oldKey] = new.Colors[colorKey]
                end
            end
            maps[property] = map
        end
        Theme.Current = name
        for colorKey, color in pairs(new.Colors) do
            Theme.Colors[colorKey] = color
        end
        for glassKey, value in pairs(new.Glass) do
            Theme.Glass[glassKey] = value
        end
        Theme.Style = new.Style
        local tabs = TAB_TRANSPARENCY[new.Style]
        Theme.TabTransparency.Normal = tabs.Normal
        Theme.TabTransparency.Hover = tabs.Hover
        Theme.TabTransparency.Selected = tabs.Selected
        for root in pairs(roots) do
            if root.Parent then
                pcall(recolor, root, maps)
            end
        end
    end
    refreshAll(new)
    return true
end

Theme.setAccent = Theme.apply -- old name

function Theme.names()
    return table.clone(Theme.Order)
end

Theme.accentNames = Theme.names -- old name

return Theme
