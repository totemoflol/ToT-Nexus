--[[
    UI/Backdrop.lua
    The picture behind the window for the Modern themes (Theme.lua, a
    theme's "Backdrop"). Each kind is a small scene:

        galaxy   deep-space gradient, a Milky Way band full of dust, soft
                 two-tone nebulae, three layers of slowly drifting stars
                 (the brightest with a glow and a cross flare) and a
                 shooting star every few seconds
        aurora   night sky, swaying curtains of light rays (green below,
                 violet above), a horizon glow and mountain silhouettes
        ocean    light rays from the surface, drifting specks and bubbles
        sakura   dusk sky, a glowing moon, a blossom branch, bokeh and
                 fluttering petals
        inferno  a breathing heat glow, glowing embers and sparks rising
        honey    warm light, a honeycomb in the corner and floating pollen
        sunset   a sun on the horizon, haze bands and rounded hills
        ambient  a gradient with large slow glows, a light sheen now and
                 then and (optionally) stars

    Soft shapes use three images checked in-game: a round glow, a soft bar
    and a thin lens streak (all white, tinted with ImageColor3). Moving
    parts use looping tweens (run by the engine) and short-lived particles;
    nothing new is spawned while the window is hidden or collapsed, and
    with animation off (Special > Appearance) only the still picture is drawn.

        local backdrop = Backdrop.new(parent, gui) -- see UI/Chrome
        backdrop:Set(Theme.current().Backdrop) -- nil = no backdrop
        backdrop:SetAnimated(false)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Theme = require("UI/Theme")

local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local GLOW = "rbxassetid://8992230677" -- 196 x 196 soft round glow
local SOFT_BAR = "rbxassetid://5587865193" -- 270 x 407 blurred upright bar
local STREAK = "rbxassetid://241876428" -- 420 x 420 thin upright lens streak

local WHITE = Color3.new(1, 1, 1)
local SINE = Enum.EasingStyle.Sine
local LINEAR = Enum.EasingStyle.Linear
local IN_OUT = Enum.EasingDirection.InOut

local Backdrop = {}
Backdrop.__index = Backdrop

local random = Random.new()

local function between(low, high)
    return low + random:NextNumber() * (high - low)
end

local function pick(list)
    return list[random:NextInteger(1, #list)]
end

-- Roughly normal in [-1, 1].
local function bell()
    return (random:NextNumber() + random:NextNumber() + random:NextNumber()) / 1.5 - 1
end

local function play(instance, info, goal)
    local tween = TweenService:Create(instance, info, goal)
    tween:Play()
    return tween
end

local function sequence(points)
    local keypoints = {}
    for index, point in ipairs(points) do
        keypoints[index] = NumberSequenceKeypoint.new(point[1], point[2])
    end
    return NumberSequence.new(keypoints)
end

local function colors(list)
    local keypoints = {}
    local count = #list
    for index, color in ipairs(list) do
        keypoints[index] = ColorSequenceKeypoint.new(count == 1 and 0 or (index - 1) / (count - 1), color)
    end
    if count == 1 then
        keypoints[2] = ColorSequenceKeypoint.new(1, list[1])
    end
    return ColorSequence.new(keypoints)
end

local function gradient(parent, properties)
    properties.Parent = parent
    return Create("UIGradient", properties)
end

-- A soft round glow. `size` is a number (px) or a Vector2.
local function glow(parent, color, size, position, transparency, zIndex)
    if typeof(size) == "number" then
        size = Vector2.new(size, size)
    end
    return Create("ImageLabel", {
        Name = "Glow",
        BackgroundTransparency = 1,
        Image = GLOW,
        ImageColor3 = color,
        ImageTransparency = transparency or 0.5,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = position,
        Size = UDim2.fromOffset(size.X, size.Y),
        ZIndex = zIndex or 1,
        Parent = parent,
    })
end

-- A small round dot.
local function dot(parent, color, size, position, transparency, zIndex)
    return Create("Frame", {
        Name = "Dot",
        BorderSizePixel = 0,
        BackgroundColor3 = color,
        BackgroundTransparency = transparency or 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = position,
        Size = UDim2.fromOffset(size, size),
        ZIndex = zIndex or 1,
        Parent = parent,
    }, size > 2 and { Create.corner(999) } or nil)
end

local function holder(parent, name, zIndex, size, position)
    return Create("Frame", {
        Name = name,
        BackgroundTransparency = 1,
        Size = size or UDim2.fromScale(1, 1),
        Position = position or UDim2.new(),
        ZIndex = zIndex or 1,
        Parent = parent,
    })
end

-------------------------------------------------------------------------------
-- Object
-------------------------------------------------------------------------------

function Backdrop.new(parent, gui)
    local self = setmetatable({}, Backdrop)
    self.Main = parent
    self.Gui = gui
    self.Token = 0
    self.Threads = {}
    self.Sways = {} -- the looping tweens, held still while the window is hidden
    self.Running = true
    self.Animated = true

    self.Root = Create("Frame", {
        Name = "Backdrop",
        Active = false,
        BorderSizePixel = 0,
        BackgroundColor3 = WHITE,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 0,
        ClipsDescendants = true,
        Visible = false,
        Parent = parent,
    }, {
        Create.corner("WindowCorner"),
    })
    self.Gradient = Create("UIGradient", { Parent = self.Root })
    self.Layer = holder(self.Root, "Layer")
    return self
end

-- True while the window is on screen and open.
function Backdrop:_active()
    return self.Running and self.Root.Visible and self.Main.Visible and self.Gui.Enabled
end

function Backdrop:_clear()
    self.Token += 1
    for _, thread in ipairs(self.Threads) do
        if coroutine.status(thread) ~= "dead" and thread ~= coroutine.running() then
            pcall(task.cancel, thread)
        end
    end
    self.Threads = {}
    for _, tween in ipairs(self.Sways) do
        tween:Cancel()
    end
    self.Sways = {}
    self.Layer:ClearAllChildren()
end

-- Runs `body(alive)` in its own thread until the backdrop changes.
function Backdrop:_run(body)
    local token = self.Token
    local thread = task.spawn(function()
        body(function()
            return self.Token == token
        end)
    end)
    table.insert(self.Threads, thread)
end

-- Calls fn() every `low`..`high` seconds while the window is shown
-- (animated only).
function Backdrop:_every(low, high, fn, firstDelay)
    if not self.Animated then
        return
    end
    self:_run(function(alive)
        task.wait(firstDelay or between(low, high))
        while alive() do
            if self:_active() then
                local ok, err = pcall(fn)
                if not ok then
                    warn("[ToT Hub] backdrop: " .. tostring(err))
                    return
                end
            end
            task.wait(between(low, high))
        end
    end)
end

-- Spawns particles with spawn() every `low`..`high` seconds, at most `cap`
-- alive at once; spawn() returns the particle's lifetime in seconds.
function Backdrop:_spawner(low, high, cap, spawn, firstDelay)
    local alive = 0
    self:_every(low, high, function()
        if alive >= cap then
            return
        end
        alive += 1
        local lifetime = spawn()
        task.delay(lifetime or 1, function()
            alive -= 1
        end)
    end, firstDelay)
end

-- A looping back-and-forth tween (animated only).
function Backdrop:_sway(instance, duration, goal, style)
    if self.Animated then
        local tween = TweenService:Create(instance, TweenInfo.new(duration, style or SINE, IN_OUT, -1, true), goal)
        table.insert(self.Sways, tween)
        if self.Running then
            tween:Play()
        end
    end
end

-- False while the window is hidden or collapsed: the looping tweens stop where they are.
function Backdrop:SetRunning(running)
    if running == self.Running then
        return
    end
    self.Running = running
    for _, tween in ipairs(self.Sways) do
        if running then
            tween:Play()
        else
            tween:Pause()
        end
    end
end

function Backdrop:_size()
    local size = self.Root.AbsoluteSize
    if size.X < 10 then
        size = Vector2.new(790, 420)
    end
    return size
end

-------------------------------------------------------------------------------
-- Shared pieces
-------------------------------------------------------------------------------

local STAR_TINTS = { WHITE, WHITE, WHITE, Color3.fromRGB(199, 210, 254), Color3.fromRGB(254, 240, 200) }

-- Small stars in `area` (Rect in scale), on a layer that drifts `drift` px.
local function starField(self, count, sizes, transparency, drift, area, zIndex)
    area = area or Rect.new(0, 0, 1, 1)
    local layer = holder(self.Layer, "Stars", zIndex or 2, UDim2.new(1, drift, 1, 0))
    local stars = {}
    for index = 1, count do
        local size = pick(sizes)
        local position = UDim2.fromScale(between(area.Min.X, area.Max.X), between(area.Min.Y, area.Max.Y))
        stars[index] = dot(layer, pick(STAR_TINTS), size, position, between(transparency[1], transparency[2]), zIndex or 2)
    end
    if drift > 0 then
        self:_sway(layer, between(50, 80), { Position = UDim2.fromOffset(-drift, 0) }, LINEAR)
    end
    return stars
end

-- A few stars at a time fade out and back.
local function twinkle(self, stars)
    if #stars == 0 then
        return
    end
    local bases = {}
    for index, star in ipairs(stars) do
        bases[index] = star.BackgroundTransparency
    end
    self:_every(0.1, 0.25, function()
        local index = random:NextInteger(1, #stars)
        local base = bases[index]
        play(stars[index], TweenInfo.new(between(0.3, 0.7), SINE, IN_OUT, 0, true), {
            BackgroundTransparency = math.min(1, base + 0.55),
        })
    end)
end

-- A bright star: a white core, a tinted glow and a cross flare that pulse.
local function brightStar(self, parent, position, zIndex)
    local tint = pick({ Color3.fromRGB(199, 210, 254), Color3.fromRGB(233, 213, 255), WHITE })
    local size = between(12, 18)
    local halo = glow(parent, tint, size, position, 0.3, zIndex)
    local flares = {}
    for index, rotation in ipairs({ 0, 90 }) do
        flares[index] = Create("ImageLabel", {
            Name = "Flare",
            BackgroundTransparency = 1,
            Image = STREAK,
            ImageColor3 = tint,
            ImageTransparency = 0.25,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = position,
            Size = UDim2.fromOffset(size * 1.6, size * 1.6),
            Rotation = rotation,
            ZIndex = zIndex,
            Parent = parent,
        })
    end
    dot(parent, WHITE, 2, position, 0, zIndex)
    local period = between(2.2, 4.5)
    self:_sway(halo, period, { Size = UDim2.fromOffset(size * 0.7, size * 0.7), ImageTransparency = 0.5 })
    for _, flare in ipairs(flares) do
        self:_sway(flare, period, { ImageTransparency = 0.7, Size = UDim2.fromOffset(size, size) })
    end
end

-- A streak with a glowing head: a shooting star (down and sideways) or a
-- spark (`upward`). The streak is a rotated holder so the head leads.
local function meteor(self, color, upward)
    local size = self:_size()
    local angle, startX, startY, distance, travel, length, thickness, headSize
    if upward then
        angle = -90 + between(-28, 28)
        startX, startY = between(0.05, 0.95) * size.X, between(0.75, 1) * size.Y
        distance, travel = between(80, 170), between(0.35, 0.6)
        length, thickness, headSize = between(14, 30), 1, 7
    else
        local right = random:NextNumber() < 0.5
        angle = right and between(16, 38) or 180 - between(16, 38)
        startX = right and between(-0.05, 0.55) * size.X or between(0.45, 1.05) * size.X
        startY = between(-0.08, 0.38) * size.Y
        distance, travel = between(300, 520), between(0.55, 1)
        length, thickness, headSize = between(90, 150), 2, 16
    end
    local radians = math.rad(angle)
    local streak = Create("Frame", {
        Name = "Meteor",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(startX, startY),
        Size = UDim2.fromOffset(0, 0),
        Rotation = angle,
        ZIndex = 6,
        Parent = self.Layer,
    })
    local tail = Create("Frame", {
        Name = "Tail",
        BorderSizePixel = 0,
        BackgroundColor3 = WHITE,
        AnchorPoint = Vector2.new(1, 0.5),
        Size = UDim2.fromOffset(0, thickness),
        ZIndex = 6,
        Parent = streak,
    }, { Create.corner(1) })
    gradient(tail, {
        Color = colors({ color, Theme.mix(color, WHITE, 0.5), WHITE }),
        Transparency = sequence({ { 0, 1 }, { 0.65, 0.55 }, { 1, 0 } }),
    })
    local head = glow(streak, Theme.mix(color, WHITE, 0.6), headSize, UDim2.new(), 0.05, 7)
    play(tail, TweenInfo.new(travel * 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Size = UDim2.fromOffset(length, thickness),
    })
    play(streak, TweenInfo.new(travel, LINEAR), {
        Position = UDim2.fromOffset(startX + math.cos(radians) * distance, startY + math.sin(radians) * distance),
    })
    local fade = TweenInfo.new(travel * 0.4, LINEAR, Enum.EasingDirection.In, 0, false, travel * 0.6)
    play(tail, fade, { BackgroundTransparency = 1 })
    play(head, fade, { ImageTransparency = 1 })
    Debris:AddItem(streak, travel + 0.2)
end

-- Big soft glows that drift slowly.
local function orbs(self, list, zIndex)
    local spots = {
        { 0.14, 0.18, 560, 0.55 },
        { 0.88, 0.86, 640, 0.55 },
        { 0.62, 0.3, 380, 0.72 },
    }
    for index, spot in ipairs(spots) do
        local color = list[index] or Theme.mix(list[1], list[2] or list[1], 0.5)
        local orb = glow(self.Layer, color, spot[3], UDim2.fromScale(spot[1], spot[2]), spot[4], zIndex or 1)
        self:_sway(orb, between(18, 28), {
            Position = UDim2.new(spot[1], between(-60, 60), spot[2], between(-40, 40)),
            ImageTransparency = math.min(0.9, spot[4] + 0.12),
        })
    end
end

-- A faint diagonal band of light that sweeps across now and then.
local function sheen(self)
    self:_every(7, 11, function()
        local band = Create("Frame", {
            Name = "Sheen",
            BorderSizePixel = 0,
            BackgroundColor3 = WHITE,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(-0.2, 0.5),
            Size = UDim2.new(0, 140, 2, 0),
            Rotation = 20,
            ZIndex = 8,
            Parent = self.Layer,
        })
        gradient(band, { Transparency = sequence({ { 0, 1 }, { 0.5, 0.955 }, { 1, 1 } }) })
        play(band, TweenInfo.new(2.6, SINE, IN_OUT), { Position = UDim2.fromScale(1.2, 0.5) })
        Debris:AddItem(band, 2.8)
    end, between(3, 6))
end

-- Rounded or pointed silhouettes along the bottom (rotated squares).
local function ridge(self, color, count, sizes, rounded, zIndex, seed)
    local rng = Random.new(seed)
    for index = 1, count do
        local size = rng:NextNumber() * (sizes[2] - sizes[1]) + sizes[1]
        local x = (index - 0.5) / count + (rng:NextNumber() - 0.5) * 0.12
        Create("Frame", {
            Name = "Ridge",
            BorderSizePixel = 0,
            BackgroundColor3 = color,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(x, 0, 1, size * 0.45),
            Size = UDim2.fromOffset(size, size),
            Rotation = 45,
            ZIndex = zIndex,
            Parent = self.Layer,
        }, rounded and { Create.corner(math.floor(size * 0.32)) } or nil)
    end
    Create("Frame", {
        Name = "Ground",
        BorderSizePixel = 0,
        BackgroundColor3 = color,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 12),
        ZIndex = zIndex,
        Parent = self.Layer,
    })
end

-------------------------------------------------------------------------------
-- Scenes
-------------------------------------------------------------------------------

local function buildGalaxy(self, spec)
    -- the Milky Way: a soft diagonal band with clouds and dense dust
    local band = Create("Frame", {
        Name = "MilkyWay",
        BorderSizePixel = 0,
        BackgroundColor3 = spec.Band,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.48),
        Size = UDim2.new(1.8, 0, 0, 170),
        Rotation = -22,
        ZIndex = 1,
        Parent = self.Layer,
    })
    gradient(band, { Rotation = 90, Transparency = sequence({ { 0, 1 }, { 0.5, 0.83 }, { 1, 1 } }) })
    for _ = 1, 6 do
        glow(band, spec.Band, Vector2.new(between(180, 300), between(70, 120)), UDim2.fromScale(between(0.2, 0.8), 0.5 + bell() * 0.12), between(0.74, 0.84), 1)
    end
    for _ = 1, 70 do
        dot(band, pick(STAR_TINTS), random:NextNumber() < 0.85 and 1 or 2, UDim2.fromScale(between(0.15, 0.85), 0.5 + bell() * 0.3), between(0.3, 0.8), 2)
    end

    -- nebulae: two glows of different hues each, breathing and drifting
    for _, nebula in ipairs(spec.Nebulae) do
        local cloud = holder(self.Layer, "Nebula", 1, UDim2.fromOffset(nebula.Size, nebula.Size), UDim2.fromScale(nebula.X, nebula.Y))
        cloud.AnchorPoint = Vector2.new(0.5, 0.5)
        local outer = glow(cloud, nebula.Colors[1], nebula.Size, UDim2.fromScale(0.5, 0.5), 0.5, 1)
        local inner = glow(cloud, nebula.Colors[2], nebula.Size * 0.55, UDim2.fromScale(0.62, 0.42), 0.5, 1)
        self:_sway(cloud, between(16, 24), { Position = UDim2.new(nebula.X, between(-30, 30), nebula.Y, between(-20, 20)) })
        self:_sway(outer, between(7, 11), { ImageTransparency = 0.64 })
        self:_sway(inner, between(5, 9), { ImageTransparency = 0.66, Position = UDim2.fromScale(0.55, 0.48) })
    end

    -- three star layers; nearer ones drift further
    local far = starField(self, 70, { 1 }, { 0.35, 0.8 }, 14, nil, 2)
    local mid = starField(self, 26, { 2 }, { 0.1, 0.45 }, 30, nil, 3)
    local near = holder(self.Layer, "BrightStars", 4, UDim2.new(1, 50, 1, 0))
    for _ = 1, 6 do
        brightStar(self, near, UDim2.fromScale(between(0.04, 0.96), between(0.06, 0.94)), 4)
    end
    self:_sway(near, between(60, 80), { Position = UDim2.fromOffset(-50, 0) }, LINEAR)
    twinkle(self, far)
    twinkle(self, mid)

    -- shooting stars, sometimes two close together
    self:_every(2.5, 6, function()
        meteor(self, spec.Meteor, false)
        if random:NextNumber() < 0.22 then
            task.delay(between(0.15, 0.4), function()
                if self.Root.Parent then
                    meteor(self, spec.Meteor, false)
                end
            end)
        end
    end, 1.2)
end

local function buildAurora(self, spec)
    local stars = starField(self, 45, { 1, 1, 2 }, { 0.25, 0.75 }, 10, Rect.new(0, 0, 1, 0.65), 1)
    twinkle(self, stars)

    -- curtains: a glowing ribbon with soft streaks rising from it, green at
    -- the foot fading to violet at the top, swaying slowly
    for bandIndex, band in ipairs(spec.Bands) do
        local curtain = holder(self.Layer, "Curtain", 2, UDim2.fromScale(1.3, 0.62), UDim2.fromScale(0.5, band.Y))
        curtain.AnchorPoint = Vector2.new(0.5, 0)
        local phase = between(0, math.pi * 2)
        local function waveAt(t)
            return 0.72 + math.sin(t * math.pi * 2.2 + phase) * 0.13
        end
        for index = 1, 4 do
            local t = (index - 0.5) / 4
            local ribbon = glow(curtain, band.Low, Vector2.new(between(380, 520), between(70, 110)), UDim2.fromScale(t, waveAt(t)), between(0.4, 0.52), 2)
            self:_sway(ribbon, between(5, 9), { ImageTransparency = 0.75 })
        end
        for index = 1, band.Rays do
            local t = (index - 0.5) / band.Rays + between(-0.01, 0.01)
            local height = between(110, 210)
            local streak = Create("ImageLabel", {
                Name = "Streak",
                BackgroundTransparency = 1,
                Image = GLOW,
                ImageColor3 = WHITE,
                ImageTransparency = between(0.08, 0.3),
                AnchorPoint = Vector2.new(0.5, 0.82),
                Position = UDim2.fromScale(t, waveAt(t)),
                Size = UDim2.fromOffset(between(46, 74), height),
                ZIndex = 2,
                Parent = curtain,
            })
            gradient(streak, {
                Rotation = 90,
                Color = colors({ band.High, Theme.mix(band.High, band.Low, 0.55), band.Low }),
                Transparency = sequence({ { 0, 1 }, { 0.35, 0.6 }, { 0.75, 0.05 }, { 1, 0.5 } }),
            })
            self:_sway(streak, between(3, 7), {
                Size = UDim2.fromOffset(streak.Size.X.Offset, math.clamp(height + between(-60, 60), 80, 240)),
                ImageTransparency = between(0.45, 0.75),
            })
        end
        local direction = bandIndex % 2 == 0 and -1 or 1
        self:_sway(curtain, between(12, 18), {
            Position = UDim2.fromScale(0.5 + direction * 0.05, band.Y + 0.02),
            Rotation = direction * 2.5,
        })
    end

    glow(self.Layer, spec.Bands[1].Low, Vector2.new(1100, 200), UDim2.fromScale(0.5, 0.98), 0.72, 3)
    ridge(self, spec.Mountains[1], 4, { 260, 340 }, false, 4, 11)
    ridge(self, spec.Mountains[2], 5, { 160, 240 }, false, 5, 23)
end

local function bubble(self, color, static)
    local size = random:NextInteger(3, 11)
    local x = between(0.03, 0.97)
    local float = holder(self.Layer, "Bubble", 4, UDim2.fromOffset(size, size), UDim2.fromScale(x, static and between(0.1, 0.95) or 1.04))
    float.AnchorPoint = Vector2.new(0.5, 0.5)
    local ball = Create("Frame", {
        Name = "Ball",
        BorderSizePixel = 0,
        BackgroundColor3 = color,
        BackgroundTransparency = 0.88,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 4,
        Parent = float,
    }, {
        Create.corner(999),
        Create("UIStroke", { Color = color, Transparency = 0.3, Thickness = 1 }),
    })
    if size > 5 then
        dot(ball, WHITE, 2, UDim2.fromScale(0.32, 0.3), 0.25, 5)
    end
    if static then
        return
    end
    local time = between(5, 9)
    play(float, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
        Position = UDim2.fromScale(x + between(-0.05, 0.05), -0.05),
    })
    ball.Position = UDim2.fromOffset(-3, 0)
    play(ball, TweenInfo.new(between(0.7, 1.3), SINE, IN_OUT, -1, true), { Position = UDim2.fromOffset(3, 0) })
    Debris:AddItem(float, time + 0.1)
    return time
end

local function buildOcean(self, spec)
    glow(self.Layer, spec.Light, Vector2.new(1200, 260), UDim2.fromScale(0.5, -0.06), 0.45, 1)
    -- shimmer on the surface
    for _ = 1, 5 do
        local position = UDim2.fromScale(between(0, 1), between(-0.04, 0.04))
        local shimmer = glow(self.Layer, WHITE, Vector2.new(between(160, 280), between(26, 44)), position, 0.72, 2)
        self:_sway(shimmer, between(3, 6), { Position = position + UDim2.fromOffset(between(-50, 50), 0), ImageTransparency = 0.9 })
    end
    for _ = 1, 8 do
        local ray = Create("ImageLabel", {
            Name = "LightRay",
            BackgroundTransparency = 1,
            Image = SOFT_BAR,
            ImageColor3 = spec.Light,
            ImageTransparency = between(0.5, 0.68),
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.fromScale(between(0, 1), -0.12),
            Size = UDim2.new(0, between(60, 130), 1.3, 0),
            Rotation = between(-26, -12),
            ZIndex = 2,
            Parent = self.Layer,
        })
        gradient(ray, { Rotation = 90, Transparency = sequence({ { 0, 0.15 }, { 0.7, 0.8 }, { 1, 1 } }) })
        self:_sway(ray, between(6, 11), { Rotation = ray.Rotation + between(5, 9), ImageTransparency = 0.85 })
    end
    -- glowing plankton drifting about
    for _ = 1, 9 do
        local position = UDim2.fromScale(between(0.03, 0.97), between(0.3, 0.95))
        local mote = glow(self.Layer, spec.Light, between(6, 12), position, between(0.2, 0.5), 3)
        self:_sway(mote, between(6, 11), { Position = position + UDim2.fromOffset(between(-30, 30), between(-24, 24)), ImageTransparency = 0.8 })
    end
    local specks = starField(self, 36, { 1, 1, 2 }, { 0.45, 0.85 }, 24, nil, 3)
    twinkle(self, specks)
    if self.Animated then
        self:_spawner(0.5, 1, 10, function()
            return bubble(self, spec.Light, false)
        end, 0.3)
    else
        for _ = 1, 9 do
            bubble(self, spec.Light, true)
        end
    end
end

-- A blossom branch reaching in from the bottom-right corner: segments are
-- { parent segment, at (0-1 along it), length, angle (degrees), thickness }.
local BRANCH = {
    { 0, 0, 330, 204, 7 },
    { 1, 0.35, 120, 250, 4 },
    { 1, 0.6, 130, 172, 4 },
    { 1, 0.82, 90, 232, 3 },
    { 3, 0.6, 70, 140, 2 },
}

local function buildBranch(self, petals)
    local bark = Color3.fromRGB(46, 22, 38)
    local size = self:_size()
    local starts, directions, lengths = {}, {}, {}
    for index, segment in ipairs(BRANCH) do
        local parentIndex, at, length, angle, thickness = table.unpack(segment)
        local start
        if parentIndex == 0 then
            start = Vector2.new(size.X + 16, size.Y - 26)
        else
            start = starts[parentIndex] + directions[parentIndex] * lengths[parentIndex] * at
        end
        local radians = math.rad(angle)
        local direction = Vector2.new(math.cos(radians), math.sin(radians))
        starts[index], directions[index], lengths[index] = start, direction, length
        local middle = start + direction * length / 2
        Create("Frame", {
            Name = "Branch",
            BorderSizePixel = 0,
            BackgroundColor3 = bark,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(middle.X, middle.Y),
            Size = UDim2.fromOffset(length, thickness),
            Rotation = angle,
            ZIndex = 3,
            Parent = self.Layer,
        }, { Create.corner(math.ceil(thickness / 2)) })
        local blooms = math.floor(length / 20)
        for bloom = 1, blooms do
            local t = (bloom - 0.3 + random:NextNumber() * 0.6) / blooms
            local point = start + direction * length * t + Vector2.new(between(-9, 9), between(-9, 9))
            local bloomSize = random:NextInteger(6, 11)
            if random:NextNumber() < 0.4 then
                glow(self.Layer, petals[1], bloomSize * 3.2, UDim2.fromOffset(point.X, point.Y), 0.7, 3)
            end
            local flower = dot(self.Layer, pick(petals), bloomSize, UDim2.fromOffset(point.X, point.Y), between(0, 0.2), 4)
            gradient(flower, { Rotation = 45, Color = colors({ WHITE, pick(petals) }) })
        end
    end
end

local function petal(self, colorsList, static)
    local x = between(-0.05, 1.05)
    local fall = holder(self.Layer, "Petal", 5, UDim2.fromOffset(0, 0), UDim2.fromScale(x, static and between(0.05, 0.95) or -0.05))
    local leaf = Create("Frame", {
        Name = "Leaf",
        BorderSizePixel = 0,
        BackgroundColor3 = WHITE,
        BackgroundTransparency = between(0, 0.2),
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(9, 6),
        Rotation = between(0, 360),
        ZIndex = 5,
        Parent = fall,
    }, { Create.corner(999) })
    gradient(leaf, { Rotation = 90, Color = colors({ Theme.mix(pick(colorsList), WHITE, 0.45), pick(colorsList) }) })
    if static then
        return
    end
    local time = between(7, 11)
    play(fall, TweenInfo.new(time, LINEAR), { Position = UDim2.fromScale(x + between(0.06, 0.22), 1.06) })
    play(leaf, TweenInfo.new(between(0.45, 0.9), SINE, IN_OUT, -1, true), { Size = UDim2.fromOffset(3, 6) })
    play(leaf, TweenInfo.new(between(2, 4), SINE, IN_OUT, -1, true), { Rotation = leaf.Rotation + between(-110, 110), Position = UDim2.fromOffset(between(-14, 14), 0) })
    Debris:AddItem(fall, time + 0.1)
    return time
end

local function buildSakura(self, spec)
    local stars = starField(self, 18, { 1 }, { 0.4, 0.8 }, 0, Rect.new(0, 0, 1, 0.5), 1)
    twinkle(self, stars)
    -- the moon: a wide halo, an inner glow and a pale disc
    local moonPosition = UDim2.fromScale(0.56, 0.74)
    glow(self.Layer, spec.Moon, 300, moonPosition, 0.62, 1)
    local inner = glow(self.Layer, spec.Moon, 120, moonPosition, 0.35, 1)
    local disc = dot(self.Layer, spec.Moon, 44, moonPosition, 0.02, 2)
    gradient(disc, { Rotation = 45, Color = colors({ WHITE, spec.Moon }) })
    self:_sway(inner, 6, { ImageTransparency = 0.5 })
    -- bokeh
    for _ = 1, 7 do
        local size = between(40, 140)
        local light = glow(self.Layer, spec.Bokeh, size, UDim2.fromScale(between(0, 1), between(0.2, 1)), between(0.8, 0.9), 2)
        self:_sway(light, between(10, 18), { Position = light.Position + UDim2.fromOffset(between(-40, 40), between(-30, 30)) })
    end
    buildBranch(self, spec.Petals)
    if self.Animated then
        self:_spawner(0.5, 0.9, 12, function()
            return petal(self, spec.Petals, false)
        end, 0.2)
    else
        for _ = 1, 12 do
            petal(self, spec.Petals, true)
        end
    end
end

local function ember(self, heat, static)
    local x = between(0.02, 0.98)
    local rise = holder(self.Layer, "Ember", 4, UDim2.fromOffset(0, 0), UDim2.fromScale(x, static and between(0.35, 0.98) or 1.04))
    local spark = holder(rise, "Spark", 4, UDim2.fromOffset(0, 0))
    local size = between(7, 15)
    local halo = glow(spark, pick({ heat[2], heat[3] }), size, UDim2.new(), between(0.05, 0.3), 4)
    local core = dot(spark, Color3.fromRGB(255, 237, 196), 2, UDim2.new(), 0, 5)
    if static then
        return
    end
    local time = between(2.6, 5)
    play(rise, TweenInfo.new(time, SINE, Enum.EasingDirection.Out), {
        Position = UDim2.fromScale(x + between(-0.08, 0.08), between(0.1, 0.6)),
    })
    local fade = TweenInfo.new(time * 0.55, LINEAR, Enum.EasingDirection.In, 0, false, time * 0.45)
    play(halo, fade, { ImageTransparency = 1 })
    play(core, fade, { BackgroundTransparency = 1 })
    Debris:AddItem(rise, time + 0.1)
    return time
end

local function buildInferno(self, spec)
    local heat = spec.Heat
    local spots = {
        { heat[1], 0.22, 1.05, Vector2.new(560, 280), 0.42 },
        { heat[2], 0.72, 1.08, Vector2.new(640, 300), 0.38 },
        { heat[3], 0.48, 1.12, Vector2.new(420, 180), 0.4 },
    }
    for _, spot in ipairs(spots) do
        local light = glow(self.Layer, spot[1], spot[4], UDim2.fromScale(spot[2], spot[3]), spot[5], 1)
        self:_sway(light, between(2.5, 5), { ImageTransparency = spot[5] + 0.18 })
    end
    glow(self.Layer, heat[1], Vector2.new(900, 260), UDim2.fromScale(0.5, -0.12), 0.88, 1)
    if self.Animated then
        self:_spawner(0.2, 0.4, 14, function()
            return ember(self, heat, false)
        end, 0.1)
        self:_every(1.2, 3, function()
            meteor(self, heat[3], true)
        end)
    else
        for _ = 1, 16 do
            ember(self, heat, true)
        end
    end
end

-- A flat-top hexagon from three rotated rectangles (like UI/Logo.lua).
local function hexagon(parent, center, side, color, transparency, zIndex)
    local cell = holder(parent, "Cell", zIndex, UDim2.fromOffset(side * 2, side * math.sqrt(3)), center)
    cell.AnchorPoint = Vector2.new(0.5, 0.5)
    local parts = {}
    for index, rotation in ipairs({ 0, 60, 120 }) do
        parts[index] = Create("Frame", {
            Name = "Part",
            BorderSizePixel = 0,
            BackgroundColor3 = color,
            BackgroundTransparency = transparency,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(side, side * math.sqrt(3)),
            Rotation = rotation,
            ZIndex = zIndex,
            Parent = cell,
        })
    end
    return parts
end

local function buildHoney(self, spec)
    glow(self.Layer, spec.Pollen, Vector2.new(620, 440), UDim2.fromScale(0.1, 0.02), 0.62, 1)
    glow(self.Layer, spec.Comb, Vector2.new(560, 420), UDim2.fromScale(0.95, 1), 0.7, 1)

    -- a honeycomb that fades out from the bottom-right corner
    local size = self:_size()
    local radius = 30
    local anchor = Vector2.new(size.X * 0.97, size.Y * 0.95)
    local reach = 210
    local filled = 0
    for q = -9, 9 do
        for r = -9, 9 do
            local x = anchor.X + radius * 1.5 * q
            local y = anchor.Y + radius * math.sqrt(3) * (r + q / 2)
            local distance = (Vector2.new(x, y) - anchor).Magnitude
            if distance < reach and x > -radius and y > -radius and x < size.X + radius and y < size.Y + radius then
                local fade = distance / reach
                local isHoney = filled < 4 and random:NextNumber() < 0.18
                local transparency = isHoney and 0.68 or (0.86 + fade * 0.12)
                local parts = hexagon(self.Layer, UDim2.fromOffset(x, y), radius * 0.88, spec.Comb, transparency, 2)
                if isHoney then
                    filled += 1
                    for _, part in ipairs(parts) do
                        self:_sway(part, between(3, 5), { BackgroundTransparency = 0.8 })
                    end
                end
            end
        end
    end

    -- floating pollen
    for _ = 1, 18 do
        local position = UDim2.fromScale(between(0.02, 0.98), between(0.04, 0.96))
        local mote = glow(self.Layer, spec.Pollen, between(5, 10), position, between(0.15, 0.5), 3)
        self:_sway(mote, between(5, 9), {
            Position = position + UDim2.fromOffset(between(-22, 22), between(-26, 10)),
            ImageTransparency = between(0.5, 0.8),
        })
    end
end

local function buildSunset(self, spec)
    local stars = starField(self, 14, { 1 }, { 0.45, 0.85 }, 0, Rect.new(0, 0, 1, 0.3), 1)
    twinkle(self, stars)
    orbs(self, spec.Orbs, 1)
    -- the sun sitting on the horizon
    glow(self.Layer, spec.Sun, 560, UDim2.fromScale(0.5, 0.98), 0.25, 2)
    local sun = dot(self.Layer, spec.Sun, 120, UDim2.fromScale(0.5, 1.02), 0.02, 3)
    gradient(sun, { Rotation = 90, Color = colors({ Theme.mix(spec.Sun, WHITE, 0.5), spec.Sun, spec.Orbs[1] }) })
    -- haze bands drifting across
    for index = 1, 4 do
        local band = glow(self.Layer, Theme.mix(spec.Sun, spec.Orbs[1], index / 4), Vector2.new(between(700, 1000), between(18, 30)), UDim2.fromScale(between(0.3, 0.7), 0.42 + index * 0.1), 0.8, 3)
        self:_sway(band, between(14, 22), { Position = band.Position + UDim2.fromOffset(between(-80, 80), 0) })
    end
    ridge(self, Color3.fromRGB(58, 18, 48), 5, { 200, 300 }, true, 4, 5)
    ridge(self, Color3.fromRGB(30, 10, 28), 6, { 130, 210 }, true, 5, 9)
end

local function buildAmbient(self, spec)
    orbs(self, spec.Orbs, 1)
    if spec.Stars and spec.Stars > 0 then
        twinkle(self, starField(self, spec.Stars, { 1, 1, 2 }, { 0.4, 0.85 }, 16, nil, 2))
    end
    sheen(self)
end

local BUILDERS = {
    galaxy = buildGalaxy,
    aurora = buildAurora,
    ocean = buildOcean,
    sakura = buildSakura,
    inferno = buildInferno,
    honey = buildHoney,
    sunset = buildSunset,
    ambient = buildAmbient,
}

-- Shows the backdrop described by `spec` (nil hides it).
function Backdrop:Set(spec)
    self:_clear()
    self.Spec = spec
    local builder = spec and BUILDERS[spec.Kind]
    if not builder then
        self.Root.Visible = false
        return
    end
    self.Gradient.Color = colors(spec.Gradient)
    self.Gradient.Rotation = spec.Rotation or 90
    self.Root.Visible = true
    local ok, err = pcall(builder, self, spec)
    if not ok then
        warn("[ToT Hub] backdrop " .. tostring(spec.Kind) .. ": " .. tostring(err))
    end
end

-- Animation on/off (Special > Appearance > Animated Background). Off draws
-- the still picture only.
function Backdrop:SetAnimated(animated)
    animated = animated ~= false
    if animated == self.Animated then
        return
    end
    self.Animated = animated
    if self.Spec then
        self:Set(self.Spec)
    end
end

function Backdrop:Destroy()
    self:_clear()
    self.Root:Destroy()
end

return Backdrop
