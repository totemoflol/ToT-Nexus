--[[
    UI/Logo.lua
    The ToT Hub badge and the toggle-button pictures.

    Badge: the owner's picture (Assets/ToT.png through UI/Picture.lua), a green T in a glowing ring.
    Where it cannot be shown, and as the icon "Crying ToT", the drawn badge: the name is a crying face. On a yellow tile the two T are the eyes (dark lids, blue
    tears running down) and the o is the mouth. Drawn from plain frames, so it is sharp at every
    size. A glint runs down the tears and the mouth trembles a little.

        Logo.create({ Size = 44, Parent = button, ZIndex = 5 })
        Logo.createIcon("Windy Bee", { Size = 48, Parent = button })

    Icons (Logo.Icons): "ToT Hub" (the badge), "Crying ToT" or one of the special bees in
    UI/IconThemes.lua in the same ring. Bee pictures are the game's own
    thumbnails; each bee has its own theme there: ring, glow and face in the
    bee's colours, a ring speed, an optional pulse / bob, and its own click
    effect (UI/ClickBurst.lua reads Logo.themeFor(name)).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local ClickBurst = require("UI/ClickBurst")
local Create = require("UI/Create")
local IconThemes = require("UI/IconThemes")
local Picture = require("UI/Picture")
local Services = require("Core/Services")

local Logo = {}

Logo.Colors = {
    Gold = Color3.fromRGB(255, 200, 60),
    Amber = Color3.fromRGB(255, 126, 32),
    Face = Color3.fromRGB(20, 20, 26),
    FaceLight = Color3.fromRGB(42, 40, 50),
    TileTop = Color3.fromRGB(255, 222, 102),
    TileBottom = Color3.fromRGB(255, 184, 44),
    Ink = Color3.fromRGB(38, 28, 20),
    TearTop = Color3.fromRGB(34, 128, 240),
    TearBottom = Color3.fromRGB(64, 172, 255),
    Neon = Color3.fromRGB(86, 255, 40),
}

-- Base colour under gradients: a white no theme uses, so Theme.apply's
-- colour sweep leaves the badge alone.
local BASE = Color3.fromRGB(255, 254, 253)

Logo.Icons = IconThemes.names()

-- The theme of icon `name` (nil for the ToT Hub badge), also used by the click effect.
function Logo.themeFor(name)
    if name == IconThemes.CRYING then
        return { burst = ClickBurst.CRYING }
    end
    return IconThemes.get(name)
end

local GLOW_IMAGE = "rbxassetid://8992230677" -- soft round glow (checked in game)
local RING_SPEED = 70 -- degrees per second of the ring's shine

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

-- The glint on the tears and the trembling mouth, while `badge` exists (not in Lite Mode).
local TEAR_SECONDS = 2.4

local function cry(badge, glints, mouth)
    local elapsed = 0
    local connection
    connection = Services.RunService.Heartbeat:Connect(function(dt)
        if Logo.Still or not badge.Parent then
            return
        end
        elapsed += dt
        for index, glint in ipairs(glints) do
            local along = (elapsed / TEAR_SECONDS + (index - 1) * 0.45) % 1
            glint.Position = UDim2.fromScale(0.5, along * 1.3 - 0.15)
        end
        mouth.Size = UDim2.fromScale(1 + 0.05 * math.sin(elapsed * 9), 1 - 0.05 * math.sin(elapsed * 9))
    end)
    badge.Destroying:Connect(function()
        connection:Disconnect()
    end)
end

-- A plain part of the badge, placed by its middle in shares of the tile.
local function part(name, x, y, width, height, zIndex, parent, color, radius)
    return Create("Frame", {
        Name = name,
        BorderSizePixel = 0,
        BackgroundColor3 = color,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(x, y),
        Size = UDim2.fromScale(width, height),
        ZIndex = zIndex,
        Parent = parent,
    }, { Create("UICorner", { CornerRadius = UDim.new(radius or 0.5, 0) }) })
end

local function holder(options)
    local width = options.Size or 44
    return Create("Frame", {
        Name = "AtlasXLogo",
        BackgroundTransparency = 1,
        AnchorPoint = options.AnchorPoint or Vector2.new(0.5, 0.5),
        Position = options.Position or UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(width, width),
        ZIndex = options.ZIndex or 1,
        Parent = options.Parent,
    }), width, options.ZIndex or 1
end

-- The picture in `badge`, with a green glow that breathes behind it.
local function showPicture(badge, id, width, zIndex, animated)
    local glow
    if width >= 32 then
        glow = Create("ImageLabel", {
            Name = "Glow",
            BackgroundTransparency = 1,
            Image = GLOW_IMAGE,
            ImageColor3 = Logo.Colors.Neon,
            ImageTransparency = 0.6,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(1.7, 1.7),
            ZIndex = zIndex,
            Parent = badge,
        })
    end
    Create("ImageLabel", {
        Name = "Picture",
        BackgroundTransparency = 1,
        Image = id,
        ScaleType = Enum.ScaleType.Fit,
        Size = UDim2.fromScale(1, 1),
        ZIndex = zIndex + 1,
        Parent = badge,
    })
    if not glow or not animated then
        return
    end
    local elapsed = 0
    local connection
    connection = Services.RunService.Heartbeat:Connect(function(dt)
        if Logo.Still or not badge.Parent then
            return
        end
        elapsed += dt
        glow.ImageTransparency = 0.62 + 0.14 * math.sin(elapsed * 2)
    end)
    badge.Destroying:Connect(function()
        connection:Disconnect()
    end)
end

-- The crying face, drawn.
local function draw(options)
    local colors = Logo.Colors
    local badge, width, zIndex = holder(options)
    if width >= 32 then
        Create("ImageLabel", {
            Name = "Glow",
            BackgroundTransparency = 1,
            Image = GLOW_IMAGE,
            ImageColor3 = Color3.new(0, 0, 0),
            ImageTransparency = 0.45,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.56),
            Size = UDim2.fromScale(1.45, 1.45),
            ZIndex = zIndex,
            Parent = badge,
        })
    end
    local tile = part("Tile", 0.5, 0.5, 1, 1, zIndex + 1, badge, BASE, 0.3)
    Create("UIGradient", { Rotation = 90, Color = ColorSequence.new(colors.TileTop, colors.TileBottom), Parent = tile })
    local glints = {}
    for index, x in ipairs({ 0.27, 0.73 }) do
        local tear = part("Tear" .. index, x, 0.59, 0.12, 0.46, zIndex + 2, tile, BASE)
        tear.ClipsDescendants = true
        Create("UIGradient", { Rotation = 90, Color = ColorSequence.new(colors.TearTop, colors.TearBottom), Parent = tear })
        glints[index] = part("Glint", 0.5, 0.35, 0.6, 0.2, zIndex + 3, tear, Color3.fromRGB(214, 238, 255))
        part("Lid" .. index, x, 0.34, 0.33, 0.12, zIndex + 4, tile, colors.Ink)
    end
    local mouthBox = Create("Frame", {
        Name = "MouthBox",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.68),
        Size = UDim2.fromScale(0.21, 0.25),
        ZIndex = zIndex + 2,
        Parent = tile,
    })
    local mouth = part("Mouth", 0.5, 0.5, 1, 1, zIndex + 2, mouthBox, colors.Ink)
    part("Inside", 0.5, 0.5, 0.42, 0.42, zIndex + 3, mouth, Color3.fromRGB(255, 200, 70))
    if options.Animated ~= false then
        cry(badge, glints, mouth)
    end
    return badge
end

--[[
    options:
        Size        badge width in px, default 44
        Parent      where to put it (centred unless Position/AnchorPoint)
        ZIndex      base ZIndex, default 1
        Animated    false = nothing moves
    Returns the badge Frame.
]]
function Logo.create(options)
    options = options or {}
    local animated = options.Animated ~= false
    local id = Picture.get()
    if id then
        local badge, width, zIndex = holder(options)
        showPicture(badge, id, width, zIndex, animated)
        return badge
    end
    -- drawn first; the picture takes its place when it has been downloaded
    local badge, width, zIndex = holder(options)
    local drawn = draw({ Size = width, ZIndex = zIndex, Animated = animated, Parent = badge })
    Picture.whenReady(function(ready)
        if badge.Parent then
            drawn:Destroy()
            showPicture(badge, ready, width, zIndex, animated)
        end
    end)
    return badge
end

-- `name` from Logo.Icons; anything unknown gives the ToT Hub badge.
function Logo.createIcon(name, options)
    options = options or {}
    if name == IconThemes.CRYING then
        return draw(options)
    end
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
