--[[
    UI/Logo.lua
    The Atlas X badge and the toggle-button pictures.

    Badge: a dark round face inside a turning honey-gold ring, a faint
    honeycomb cell behind a heavy "AX" (A white, X with a gold-to-amber
    gradient) and a soft gold glow around it.

        Logo.create({ Size = 44, Parent = button, ZIndex = 5 })
        Logo.createIcon("Windy Bee", { Size = 48, Parent = button })

    Icons (Logo.Icons): "Atlas X" (the badge) or a bee picture in the same
    ring. Bee pictures are the game's own bee thumbnails, read from
    ReplicatedStorage.BeeTypes (GetTypes()[name].Thumbnail) with the ids
    seen live as a fallback.

    Roblox has no polygon shapes, so the hexagon is three rectangles of
    side x side*sqrt(3) rotated 0, 60 and 120 degrees about the centre.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Services = require("Core/Services")
local GameModules = require("Game/GameModules")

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

Logo.Icons = { "Atlas X", "Windy Bee", "Precise Bee", "Buoyant Bee" }

-- Bee type name in BeeTypes, and the thumbnail seen live (2026-12-13).
local BEES = {
    ["Windy Bee"] = { type = "Windy", image = "rbxassetid://2899099570" },
    ["Precise Bee"] = { type = "Precise", image = "rbxassetid://8247848624" },
    ["Buoyant Bee"] = { type = "Buoyant", image = "rbxassetid://8047010216" },
}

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

-- Turns `gradient` while `owner` exists.
-- Logo.Still = true (Lite Mode) leaves the rings standing still.
Logo.Still = false

local function spin(gradient, owner)
    local connection
    connection = Services.RunService.Heartbeat:Connect(function(dt)
        if not owner.Parent then
            connection:Disconnect()
            return
        end
        if Logo.Still then
            return
        end
        gradient.Rotation = (gradient.Rotation + RING_SPEED * dt) % 360
    end)
    owner.Destroying:Connect(function()
        connection:Disconnect()
    end)
end

-- The round frame shared by every icon: glow, ring, face. Returns badge, face.
local function shell(options, name)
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
    if width >= 32 then
        Create("ImageLabel", {
            Name = "Glow",
            BackgroundTransparency = 1,
            Image = GLOW_IMAGE,
            ImageColor3 = Logo.Colors.Gold,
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
            Color = ColorSequence.new(Logo.Colors.FaceLight, Logo.Colors.Face),
        }),
    })
    local stroke = Create("UIStroke", {
        Color = BASE,
        Thickness = ringWidth,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = face,
    })
    local shine = Create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Logo.Colors.Gold),
            ColorSequenceKeypoint.new(0.45, Logo.Colors.Amber),
            ColorSequenceKeypoint.new(0.55, Color3.fromRGB(255, 240, 190)),
            ColorSequenceKeypoint.new(1, Logo.Colors.Gold),
        }),
        Parent = stroke,
    })
    if options.Animated ~= false then
        spin(shine, badge)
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

local function beeImage(name)
    local bee = BEES[name]
    local types = GameModules.get("BeeTypes")
    if types and type(types.GetTypes) == "function" then
        local ok, all = pcall(types.GetTypes)
        local entry = ok and type(all) == "table" and all[bee.type]
        if type(entry) == "table" and type(entry.Thumbnail) == "string" and entry.Thumbnail ~= "" then
            return entry.Thumbnail
        end
    end
    return bee.image
end

-- `name` from Logo.Icons; anything unknown gives the Atlas X badge.
function Logo.createIcon(name, options)
    options = options or {}
    if not BEES[name] then
        return Logo.create(options)
    end
    local badge, face, _, zIndex = shell(options, "ToggleIcon")
    Create("ImageLabel", {
        Name = "Bee",
        BackgroundTransparency = 1,
        Image = beeImage(name),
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
