--[[
    UI/Logo.lua
    The Atlas X badge and the toggle-button pictures.

    Badge: a dark round face inside a turning honey-gold ring, a faint
    honeycomb cell behind a heavy "AX" (A white, X with a gold-to-amber
    gradient) and a soft gold glow around it.

        Logo.create({ Size = 44, Parent = button, ZIndex = 5 })
        Logo.createIcon("Windy Bee", { Size = 48, Parent = button })

    Icons (Logo.Icons): "Atlas X" (the badge) or one of the special bees in
    UI/IconThemes.lua in the same ring. Bee pictures are the game's own
    thumbnails; each bee has its own theme there: ring, glow and face in the
    bee's colours, a ring speed, an optional pulse / bob, and its own click
    effect (UI/ClickBurst.lua reads Logo.themeFor(name)).

    Roblox has no polygon shapes, so the hexagon is three rectangles of
    side x side*sqrt(3) rotated 0, 60 and 120 degrees about the centre.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local IconThemes = require("UI/IconThemes")
local Services = require("Core/Services")

local Logo = {}

Logo.Colors = {
    Gold = Color3.fromRGB(255, 200, 60),
    Amber = Color3.fromRGB(255, 126, 32),
    Face = Color3.fromRGB(20, 20, 26),
    FaceLight = Color3.fromRGB(42, 40, 50),
    A = Color3.fromRGB(255, 254, 253),
}

-- Base colour under gradients: a white no theme uses, so Theme.apply's
-- colour sweep leaves the badge alone.
local BASE = Color3.fromRGB(255, 254, 253)

Logo.Icons = IconThemes.names()

-- The theme of icon `name` (nil for the Atlas X badge), also used by the click effect.
function Logo.themeFor(name)
    return IconThemes.get(name)
end

local GLOW_IMAGE = "rbxassetid://8992230677" -- soft round glow (checked in game)
local SQRT3 = math.sqrt(3)
local RING_SPEED = 70 -- degrees per second of the ring's shine

local function hexagon(width, color, transparency, zIndex, parent)
    local side = width / 2
    local holder = Create("Frame", {
        Name = "Hexagon",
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
            BackgroundTransparency = transparency,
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

-- Turns `gradient` while `owner` exists and, for a themed icon, pulses its glow and bobs it.
-- Logo.Still = true (Lite Mode) leaves everything standing still.
Logo.Still = false

local function spin(gradient, owner, theme, glow)
    local speed = theme and theme.spin or RING_SPEED
    local pulse = theme and theme.pulse or 0
    local bob = theme and theme.bob or 0
    local baseGlow = glow and glow.ImageTransparency or 0.55
    local basePosition = owner.Position
    local elapsed = 0
    local connection
    connection = Services.RunService.Heartbeat:Connect(function(dt)
        if not owner.Parent then
            connection:Disconnect()
            return
        end
        if Logo.Still then
            return
        end
        elapsed += dt
        gradient.Rotation = (gradient.Rotation + speed * dt) % 360
        if pulse > 0 and glow then
            glow.ImageTransparency = math.clamp(baseGlow - pulse * (0.5 + 0.5 * math.sin(elapsed * 5)), 0, 1)
        end
        if bob > 0 then
            owner.Position = basePosition + UDim2.fromOffset(0, math.sin(elapsed * 2.2) * bob)
        end
    end)
    owner.Destroying:Connect(function()
        connection:Disconnect()
    end)
end

-- The round frame shared by every icon: glow, ring, face. Returns badge, face.
local function shell(options, name, theme)
    local width = options.Size or 44
    local zIndex = options.ZIndex or 1
    local badge = Create("Frame", {
        Name = name,
        BackgroundTransparency = 1,
        AnchorPoint = options.AnchorPoint or Vector2.new(0.5, 0.5),
        Position = options.Position or UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(width, width),
        ZIndex = zIndex,
        Parent = options.Parent,
    })
    local glow
    if width >= 32 then
        glow = Create("ImageLabel", {
            Name = "Glow",
            BackgroundTransparency = 1,
            Image = GLOW_IMAGE,
            ImageColor3 = theme and theme.glow or Logo.Colors.Gold,
            ImageTransparency = 0.55,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(1.6, 1.6),
            ZIndex = zIndex,
            Parent = badge,
        })
    end
    local ringWidth = math.max(1.5, width * 0.065)
    local face = Create("Frame", {
        Name = "Face",
        BackgroundColor3 = BASE,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -ringWidth * 2, 1, -ringWidth * 2),
        ZIndex = zIndex + 1,
        ClipsDescendants = true,
        Parent = badge,
    }, {
        Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
        Create("UIGradient", {
            Rotation = 90,
            Color = ColorSequence.new(theme and theme.faceTop or Logo.Colors.FaceLight, theme and theme.faceBottom or Logo.Colors.Face),
        }),
    })
    local stroke = Create("UIStroke", {
        Color = BASE,
        Thickness = ringWidth,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = face,
    })
    local shine = Create("UIGradient", {
        Color = theme and theme.ring or ColorSequence.new({
            ColorSequenceKeypoint.new(0, Logo.Colors.Gold),
            ColorSequenceKeypoint.new(0.45, Logo.Colors.Amber),
            ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 240, 190)),
            ColorSequenceKeypoint.new(1, Logo.Colors.Gold),
        }),
        Parent = stroke,
    })
    if options.Animated ~= false then
        spin(shine, badge, theme, glow)
    end
    return badge, face, width, zIndex
end

local function letter(text, size, zIndex, parent, order)
    return Create("TextLabel", {
        Name = text,
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBlack,
        Text = text,
        TextColor3 = BASE,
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
        Size        badge width in px, default 44
        Parent      where to put it (centred unless Position/AnchorPoint)
        ZIndex      base ZIndex, default 1
        Animated    false = the ring does not turn
    Returns the badge Frame.
]]
function Logo.create(options)
    options = options or {}
    local badge, face, width, zIndex = shell(options, "AtlasXLogo")
    hexagon(width * 0.78, Logo.Colors.Gold, 0.9, zIndex + 1, face)
    local textSize = math.floor(width * 0.4 + 0.5)
    local word = Create("Frame", {
        Name = "Word",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.53),
        Size = UDim2.fromOffset(width, textSize),
        ZIndex = zIndex + 2,
        Parent = face,
    }, {
        Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal,
            HorizontalAlignment = Enum.HorizontalAlignment.Center,
            VerticalAlignment = Enum.VerticalAlignment.Center,
            SortOrder = Enum.SortOrder.LayoutOrder,
            Padding = UDim.new(0, -math.floor(width * 0.03)),
        }),
    })
    letter("A", textSize, zIndex + 2, word, 1).TextColor3 = Logo.Colors.A
    local x = letter("X", textSize, zIndex + 2, word, 2)
    Create("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(Logo.Colors.Gold, Logo.Colors.Amber),
        Parent = x,
    })
    return badge
end

-- `name` from Logo.Icons; anything unknown gives the Atlas X badge.
function Logo.createIcon(name, options)
    options = options or {}
    local theme = IconThemes.get(name)
    if not theme then
        return Logo.create(options)
    end
    local badge, face, _, zIndex = shell(options, "ToggleIcon", theme)
    Create("ImageLabel", {
        Name = "Bee",
        BackgroundTransparency = 1,
        Image = theme.image,
        ScaleType = Enum.ScaleType.Fit,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(0.86, 0.86),
        ZIndex = zIndex + 2,
        Parent = face,
    })
    return badge
end

return Logo
