--[[
    UI/Backdrop.lua
    The moving picture behind the window for the animated themes (Theme.lua,
    "Backdrop" of a theme):

        galaxy     a dark gradient, soft nebula glows, twinkling stars and a
                   shooting star every few seconds
        aurora     slow drifting light bands over a few twinkling stars
        particles  petals falling or embers rising

    It sits behind every other part of the window; the sidebar and folder
    bodies are see-through on these themes (Theme.glass), so it shows through.
    It is cheap on purpose (a few dozen frames, short tweens) and stops
    drawing new things while the window is hidden or collapsed.

        local backdrop = Backdrop.new(main, gui, window)
        backdrop:Set(Theme.current().Backdrop) -- nil = no backdrop
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Theme = require("UI/Theme")

local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local Backdrop = {}
Backdrop.__index = Backdrop

local random = Random.new()

local function between(low, high)
    return low + random:NextNumber() * (high - low)
end

local function pick(list)
    return list[random:NextInteger(1, #list)]
end

local function play(instance, info, goal)
    local tween = TweenService:Create(instance, info, goal)
    tween:Play()
    return tween
end

local function circle(parent, properties)
    properties.BorderSizePixel = 0
    properties.Parent = parent
    return Create("Frame", properties, { Create.corner(999) })
end

function Backdrop.new(main, gui, window)
    local self = setmetatable({}, Backdrop)
    self.Main = main
    self.Gui = gui
    self.Window = window
    self.Token = 0
    self.Threads = {}

    self.Root = Create("Frame", {
        Name = "Backdrop",
        Active = false,
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.new(1, 1, 1),
        Size = UDim2.fromScale(1, 1),
        ZIndex = 0,
        ClipsDescendants = true,
        Visible = false,
        Parent = main,
    }, {
        Create.corner(Theme.Sizes.WindowCorner),
    })
    self.Gradient = Create("UIGradient", { Parent = self.Root })
    self.Layer = Create("Frame", {
        Name = "Layer",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Parent = self.Root,
    })
    return self
end

-- True while the window is on screen and open (nothing new is drawn
-- otherwise).
function Backdrop:_active()
    local window = self.Window
    return self.Root.Visible and self.Main.Visible and not (window and window.Minimized) and self.Gui.Enabled
end

function Backdrop:_clear()
    self.Token += 1
    for _, thread in ipairs(self.Threads) do
        if coroutine.status(thread) ~= "dead" and thread ~= coroutine.running() then
            pcall(task.cancel, thread)
        end
    end
    self.Threads = {}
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

function Backdrop:_size()
    local size = self.Root.AbsoluteSize
    if size.X < 10 then
        size = Vector2.new(790, 420)
    end
    return size
end

-------------------------------------------------------------------------------
-- Effects
-------------------------------------------------------------------------------

local function addStars(self, count)
    local stars, bases = {}, {}
    for index = 1, count do
        local roll = random:NextNumber()
        local size = roll < 0.7 and 1 or (roll < 0.95 and 2 or 3)
        local tint = random:NextNumber()
        local color = tint < 0.7 and Color3.fromRGB(255, 255, 255)
            or (tint < 0.85 and Color3.fromRGB(190, 210, 255) or Color3.fromRGB(255, 232, 190))
        stars[index] = Create("Frame", {
            Name = "Star",
            BorderSizePixel = 0,
            BackgroundColor3 = color,
            BackgroundTransparency = between(0.1, 0.7),
            Position = UDim2.new(random:NextNumber(), 0, random:NextNumber(), 0),
            Size = UDim2.fromOffset(size, size),
            ZIndex = 2,
            Parent = self.Layer,
        })
        bases[index] = stars[index].BackgroundTransparency
    end
    -- a few stars twinkle at a time
    self:_run(function(alive)
        while alive() do
            task.wait(between(0.12, 0.3))
            if alive() and self:_active() and #stars > 0 then
                local index = random:NextInteger(1, #stars)
                local star, base = stars[index], bases[index]
                play(star, TweenInfo.new(between(0.25, 0.6), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 0, true), {
                    BackgroundTransparency = math.min(1, base + 0.5),
                })
            end
        end
    end)
end

local function addNebulae(self, nebulae)
    for _, nebula in ipairs(nebulae or {}) do
        local holder = Create("Frame", {
            Name = "Nebula",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(nebula.X, nebula.Y),
            Size = UDim2.fromOffset(nebula.Size, nebula.Size),
            ZIndex = 1,
            Parent = self.Layer,
        })
        -- a few stacked discs fake a soft glow
        for ring = 1, 6 do
            local scale = 1 - (ring - 1) * 0.15
            circle(holder, {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromScale(scale, scale),
                BackgroundColor3 = nebula.Color,
                BackgroundTransparency = 0.955,
            })
        end
        -- slow drift
        local start = holder.Position
        play(holder, TweenInfo.new(between(11, 17), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
            Position = UDim2.new(start.X.Scale, between(-26, 26), start.Y.Scale, between(-18, 18)),
        })
    end
end

-- One shooting star: a thin bright streak with a fading tail.
local function shoot(self)
    local size = self:_size()
    local goingRight = random:NextNumber() < 0.5
    local angle = goingRight and between(15, 38) or 180 - between(15, 38)
    local startX = goingRight and between(0, size.X * 0.55) or between(size.X * 0.45, size.X)
    local startY = between(0, size.Y * 0.45)
    local distance = between(260, 460)
    local radians = math.rad(angle)
    local length = between(60, 120)
    local travel = between(0.5, 0.9)
    local streak = Create("Frame", {
        Name = "ShootingStar",
        BorderSizePixel = 0,
        BackgroundColor3 = Color3.fromRGB(235, 240, 255),
        BackgroundTransparency = 0.05,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(startX, startY),
        Size = UDim2.fromOffset(length, 2),
        Rotation = angle,
        ZIndex = 3,
        Parent = self.Layer,
    }, {
        Create("UIGradient", {
            Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 1),
                NumberSequenceKeypoint.new(0.75, 0.55),
                NumberSequenceKeypoint.new(1, 0),
            }),
        }),
        Create.corner(1),
    })
    local info = TweenInfo.new(travel, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
    play(streak, info, {
        Position = UDim2.fromOffset(startX + math.cos(radians) * distance, startY + math.sin(radians) * distance),
    })
    play(streak, TweenInfo.new(travel * 0.35, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, travel * 0.65), {
        BackgroundTransparency = 1,
    })
    Debris:AddItem(streak, travel + 0.15)
end

local function addShootingStars(self)
    self:_run(function(alive)
        task.wait(1.2)
        while alive() do
            if self:_active() then
                shoot(self)
                if random:NextNumber() < 0.2 then
                    task.wait(between(0.15, 0.4))
                    if alive() then
                        shoot(self)
                    end
                end
            end
            task.wait(between(2.5, 6))
        end
    end)
end

local function buildGalaxy(self, spec)
    addNebulae(self, spec.Nebulae)
    addStars(self, spec.Stars or 50)
    if spec.Shooting ~= false then
        addShootingStars(self)
    end
end

local function buildAurora(self, spec)
    for index, band in ipairs(spec.Bands or {}) do
        local frame = Create("Frame", {
            Name = "Band",
            BorderSizePixel = 0,
            BackgroundColor3 = band.Color,
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.fromScale(0.5 + (index - 2) * 0.12, band.Y),
            Size = UDim2.fromScale(1.5, 0.5),
            Rotation = (index - 2) * 5,
            ZIndex = 1,
            Parent = self.Layer,
        }, {
            Create("UIGradient", {
                Rotation = 90,
                Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.45, 0.86),
                    NumberSequenceKeypoint.new(0.6, 0.9),
                    NumberSequenceKeypoint.new(1, 1),
                }),
            }),
        })
        local sway = TweenInfo.new(between(9, 15), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
        play(frame, sway, {
            Position = UDim2.fromScale(0.5 - (index - 2) * 0.1, band.Y + between(-0.08, 0.1)),
            Rotation = -(index - 2) * 6 + between(-4, 4),
            Size = UDim2.fromScale(1.5, between(0.35, 0.7)),
        })
    end
    addStars(self, spec.Stars or 24)
end

local function buildParticles(self, spec)
    local down = spec.Direction ~= "up"
    local petal = spec.Shape == "petal"
    local alive = 0
    self:_run(function(running)
        while running() do
            task.wait(spec.Interval * between(0.6, 1.4))
            if running() and self:_active() and alive < spec.Max then
                alive += 1
                local x = between(-0.05, 1.05)
                local drift = between(-0.2, 0.2)
                local time = between(spec.Time[1], spec.Time[2])
                local size = petal and Vector2.new(random:NextInteger(6, 9), random:NextInteger(4, 6))
                    or Vector2.new(random:NextInteger(2, 4), random:NextInteger(2, 4))
                local startY = down and -0.06 or 1.06
                local endY = down and 1.08 or -0.08
                local particle = circle(self.Layer, {
                    Name = "Particle",
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    BackgroundColor3 = pick(spec.Colors),
                    BackgroundTransparency = petal and between(0.05, 0.3) or between(0, 0.25),
                    Position = UDim2.fromScale(x, startY),
                    Size = UDim2.fromOffset(size.X, size.Y),
                    Rotation = between(0, 360),
                    ZIndex = 2,
                })
                local fall = TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
                play(particle, fall, {
                    Position = UDim2.fromScale(x + drift, endY),
                    Rotation = particle.Rotation + (petal and between(-260, 260) or 0),
                })
                if not petal then
                    -- embers die out as they rise
                    play(particle, TweenInfo.new(time * 0.5, Enum.EasingStyle.Linear, Enum.EasingDirection.In, 0, false, time * 0.5), {
                        BackgroundTransparency = 1,
                    })
                end
                task.delay(time + 0.1, function()
                    alive = math.max(0, alive - 1)
                    particle:Destroy()
                end)
            end
        end
    end)
end

local BUILDERS = {
    galaxy = buildGalaxy,
    aurora = buildAurora,
    particles = buildParticles,
}

-- Shows the backdrop described by `spec` (nil hides it).
function Backdrop:Set(spec)
    self:_clear()
    local builder = spec and BUILDERS[spec.Kind]
    if not builder then
        self.Root.Visible = false
        return
    end
    local keypoints = {}
    local count = #spec.Gradient
    for index, color in ipairs(spec.Gradient) do
        keypoints[index] = ColorSequenceKeypoint.new(count == 1 and 0 or (index - 1) / (count - 1), color)
    end
    if count == 1 then
        keypoints[2] = ColorSequenceKeypoint.new(1, spec.Gradient[1])
    end
    self.Gradient.Color = ColorSequence.new(keypoints)
    self.Gradient.Rotation = spec.Rotation or 90
    self.Root.Visible = true
    builder(self, spec)
end

function Backdrop:Destroy()
    self:_clear()
    self.Root:Destroy()
end

return Backdrop
