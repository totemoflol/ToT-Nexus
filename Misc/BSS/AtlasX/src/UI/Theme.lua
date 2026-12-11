--[[
    UI/Theme.lua
    Colours, fonts and sizes used by the interface.

    Change colours here, or add a theme to `Theme.Accents` and it appears in
    Config > Interface > Theme. Elements registered with Theme.bind() are
    recoloured live when the theme changes.
]]

local Theme = {}

Theme.Colors = {
    Window = Color3.fromRGB(17, 17, 21),
    TopBar = Color3.fromRGB(13, 13, 16),
    Sidebar = Color3.fromRGB(13, 13, 16),
    Section = Color3.fromRGB(23, 23, 28),
    SectionHeader = Color3.fromRGB(27, 27, 33),
    Control = Color3.fromRGB(33, 33, 40),
    ControlHover = Color3.fromRGB(42, 42, 51),
    Stroke = Color3.fromRGB(45, 45, 54),
    Text = Color3.fromRGB(232, 232, 238),
    SubText = Color3.fromRGB(145, 145, 158),
    Disabled = Color3.fromRGB(90, 90, 100),
    TabSelected = Color3.fromRGB(255, 255, 255),
    Danger = Color3.fromRGB(230, 80, 80),
    Accent = Color3.fromRGB(86, 132, 255),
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
    Regular = Enum.Font.Gotham,
    Medium = Enum.Font.GothamMedium,
    Bold = Enum.Font.GothamBold,
}

Theme.Sizes = {
    Window = Vector2.new(600, 380),
    TopBarHeight = 30, -- Atlas: tab content starts 30px from the top
    SidebarWidth = 95, -- Atlas: tab content starts 95px from the left
    ControlHeight = 26,
    TextSize = 13,
    SmallTextSize = 11,
    Corner = 5,
}

Theme.TweenTime = 0.15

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
