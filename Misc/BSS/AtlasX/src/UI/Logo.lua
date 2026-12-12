--[[
    UI/Logo.lua
    The Atlas X badge: a honeycomb cell (flat-top hexagon) with a honey-gold
    rim, a dark face and "AX" in the middle, the A white and the X gold.

    Roblox has no polygon shapes, so each hexagon is three rectangles of
    side x side*sqrt(3) rotated 0, 60 and 120 degrees about the centre:
    their corners are the hexagon's six vertices and together they fill it.

        Logo.create({ Size = 44, Parent = button, ZIndex = 5 })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")

local Logo = {}

Logo.Colors = {
    Rim = Color3.fromRGB(255, 190, 40), -- honey gold
    Face = Color3.fromRGB(22, 22, 27),
    A = Color3.fromRGB(255, 255, 255),
    X = Color3.fromRGB(255, 190, 40),
}

local RIM = 0.12 -- rim thickness as a fraction of the badge width
local SQRT3 = math.sqrt(3)

-- A flat-top hexagon `width` px from vertex to vertex, centred in `parent`.
local function hexagon(name, width, color, zIndex, parent)
    local side = width / 2
    local holder = Create("Frame", {
        Name = name,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(width, side * SQRT3),
        ZIndex = zIndex,
        Parent = parent,
    })
    for index, angle in ipairs({ 0, 60, 120 }) do
        Create("Frame", {
            Name = "Band" .. index,
            BorderSizePixel = 0,
            BackgroundColor3 = color,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(side, side * SQRT3),
            Rotation = angle,
            ZIndex = zIndex,
            Parent = holder,
        })
    end
    return holder
end

local function letter(text, color, order, size, zIndex, parent)
    return Create("TextLabel", {
        Name = text,
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBlack,
        Text = text,
        TextColor3 = color,
        TextSize = size,
        AutomaticSize = Enum.AutomaticSize.X,
        Size = UDim2.fromOffset(0, size),
        LayoutOrder = order,
        ZIndex = zIndex,
        Parent = parent,
    })
end

--[[
    options:
        Size    badge width in px (vertex to vertex), default 44
        Parent  where to put it (centred)
        ZIndex  base ZIndex, default 1
    Returns the badge Frame.
]]
function Logo.create(options)
    options = options or {}
    local width = options.Size or 44
    local zIndex = options.ZIndex or 1
    local badge = Create("Frame", {
        Name = "AtlasXLogo",
        BackgroundTransparency = 1,
        AnchorPoint = options.AnchorPoint or Vector2.new(0.5, 0.5),
        Position = options.Position or UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(width, width * SQRT3 / 2),
        ZIndex = zIndex,
        Parent = options.Parent,
    })
    local rim = math.max(2, math.floor(width * RIM + 0.5))
    hexagon("Rim", width, Logo.Colors.Rim, zIndex, badge)
    hexagon("Face", width - rim * 2, Logo.Colors.Face, zIndex + 1, badge)
    local textSize = math.floor(width * 0.36 + 0.5)
    local word = Create("Frame", {
        Name = "Word",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.52),
        Size = UDim2.fromOffset(width, textSize),
        ZIndex = zIndex + 2,
        Parent = badge,
    }, {
        Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            HorizontalAlignment = Enum.HorizontalAlignment.Center,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, 0),
        }),
    })
    letter("A", Logo.Colors.A, 1, textSize, zIndex + 2, word)
    letter("X", Logo.Colors.X, 2, textSize, zIndex + 2, word)
    return badge
end

return Logo
