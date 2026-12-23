--[[
    UI/ClickBurst.lua
    The toggle button's click animation, in two parts:

        ClickBurst.press(holder)           the icon dips (squash) while held
        ClickBurst.release(holder, opened) pop back with overshoot, a turn of
                                           the icon, two rings and a spray of
                                           sparks

    The sparks and rings come from the icon's theme (UI/IconThemes.lua, passed
    to release): their colours and one of these shapes:
        dot      round glows that fly out (the default)
        streak   thin bars that shoot out along their direction (wind, bolts)
        bubble   hollow circles that drift up and out
        ember    small glows that rise with a flicker
        diamond  small turning squares (shards)
        cross    little plus signs (a crosshair; "turn" spins them)
        pixel    small hard-edged squares that jump out in steps (the Digital Bee)
    `holder` is a transparent Frame filling the button that holds the icon;
    it gets a UIScale and Rotation. Rings and sparks are parented to the
    button (holder.Parent) so they are not scaled or clipped, and destroy
    themselves. `opened` picks the spin direction (open turns right, hide
    turns left). Everything is tweened (no per-frame loop), so a rapid
    double click just restarts the tweens.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Create = require("UI/Create")

local ClickBurst = {}

local TweenService = Services.TweenService

local GOLD = Color3.fromRGB(255, 200, 60)
local TEAR = Color3.fromRGB(64, 172, 255)
local NEON = Color3.fromRGB(86, 255, 40) -- the ToT Hub picture's green
local PALE = Color3.fromRGB(214, 255, 196)
local GLOW_IMAGE = "rbxassetid://8992230677"
local SPARK_COUNT = 8
local SPARK_DISTANCE = 44 -- px the sparks fly
local PRESS_SCALE = 0.84

local function scaleOf(holder)
    local scale = holder:FindFirstChildOfClass("UIScale")
    if not scale then
        scale = Create("UIScale", { Scale = 1, Parent = holder })
    end
    return scale
end

local function tween(instance, seconds, properties, style, direction)
    local t = TweenService:Create(
        instance,
        TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
        properties
    )
    t:Play()
    return t
end

function ClickBurst.press(holder)
    tween(scaleOf(holder), 0.08, { Scale = PRESS_SCALE }, Enum.EasingStyle.Quad)
end

-- Back to full size without the show (the press turned into a drag).
function ClickBurst.settle(holder)
    tween(scaleOf(holder), 0.15, { Scale = 1 }, Enum.EasingStyle.Quad)
end

local function ring(button, delay, size, thickness, color)
    task.delay(delay, function()
        if not button.Parent then
            return
        end
        local frame = Create("Frame", {
            Name = "ClickRing",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(size * 0.5, size * 0.5),
            ZIndex = 4,
            Parent = button,
        }, {
            Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
            Create("UIStroke", { Color = color, Thickness = thickness, Transparency = 0.1 }),
        })
        local stroke = frame:FindFirstChildOfClass("UIStroke")
        tween(frame, 0.55, { Size = UDim2.fromOffset(size, size) }, Enum.EasingStyle.Cubic)
        tween(stroke, 0.55, { Transparency = 1, Thickness = 0.5 }, Enum.EasingStyle.Quad)
        task.delay(0.6, function()
            frame:Destroy()
        end)
    end)
end

local function plainBurst(first, second)
    return {
        style = "dot",
        count = SPARK_COUNT,
        distance = SPARK_DISTANCE,
        colors = { first, second },
        rings = {
            { size = 96, thickness = 2.5, color = first, delay = 0 },
            { size = 72, thickness = 1.5, color = second, delay = 0.09 },
        },
    }
end
local DEFAULT_BURST = plainBurst(NEON, PALE)
ClickBurst.CRYING = plainBurst(GOLD, TEAR) -- for the drawn badge (UI/Logo.lua)

local function bar(parent, length, thickness, color, rotation)
    return Create("Frame", {
        Name = "ClickSpark",
        BackgroundColor3 = color,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(length, thickness),
        Rotation = rotation or 0,
        ZIndex = 6,
        Parent = parent,
    }, { Create("UICorner", { CornerRadius = UDim.new(1, 0) }) })
end

-- One spark of `burst.style`; index/count spread them round the icon.
local function spark(button, index, burst)
    local style = burst.style
    local count = burst.count or SPARK_COUNT
    local color = burst.colors[(index % #burst.colors) + 1]
    local angle = (index / count) * math.pi * 2 + math.random() * 0.4
    local distance = (burst.distance or SPARK_DISTANCE) * (0.75 + math.random() * 0.5)
    local life = 0.4 + math.random() * 0.2
    local dx, dy = math.cos(angle) * distance, math.sin(angle) * distance
    local part
    local fade = {}
    local move = {}

    if style == "streak" then
        local length = 10 + math.random(0, 8)
        part = bar(button, length, 2, color, math.deg(angle))
        dx, dy = dx * 1.25, dy * 1.25
        life = 0.28 + math.random() * 0.12
        move = { Size = UDim2.fromOffset(2, 2) }
        fade = { BackgroundTransparency = 1 }
    elseif style == "bubble" then
        local size = 6 + math.random(0, 5)
        part = Create("Frame", {
            Name = "ClickSpark",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(size, size),
            ZIndex = 6,
            Parent = button,
        }, {
            Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
            Create("UIStroke", { Color = color, Thickness = 1.5, Transparency = 0.1 }),
        })
        dy = dy - distance * 0.6 -- they float up
        life = 0.55 + math.random() * 0.25
        move = { Size = UDim2.fromOffset(size + 6, size + 6) }
        fade = { _stroke = true }
    elseif style == "ember" then
        local size = 4 + math.random(0, 3)
        part = Create("ImageLabel", {
            Name = "ClickSpark",
            BackgroundTransparency = 1,
            Image = GLOW_IMAGE,
            ImageColor3 = color,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(size * 2, size * 2),
            ZIndex = 6,
            Parent = button,
        })
        dx = dx * 0.6 + (math.random() - 0.5) * 14
        dy = -math.abs(dy) - distance * 0.4 -- embers rise
        life = 0.5 + math.random() * 0.3
        move = { Size = UDim2.fromOffset(1, 1) }
        fade = { ImageTransparency = 1 }
    elseif style == "pixel" then
        local size = 4 + math.random(0, 2)
        part = Create("Frame", {
            Name = "ClickSpark",
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(size, size),
            ZIndex = 6,
            Parent = button,
        })
        -- on a coarse grid, so they jump from cell to cell like pixels
        dx, dy = math.floor(dx / 6 + 0.5) * 6, math.floor(dy / 6 + 0.5) * 6
        life = 0.3 + math.random() * 0.15
        fade = { BackgroundTransparency = 1 }
    elseif style == "diamond" then
        local size = 5 + math.random(0, 3)
        part = Create("Frame", {
            Name = "ClickSpark",
            BackgroundColor3 = color,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(size, size),
            Rotation = 45,
            ZIndex = 6,
            Parent = button,
        })
        move = { Size = UDim2.fromOffset(1, 1), Rotation = 45 + (math.random() < 0.5 and 180 or -180) }
        fade = { BackgroundTransparency = 1 }
    elseif style == "cross" then
        local size = 8 + math.random(0, 3)
        part = Create("Frame", {
            Name = "ClickSpark",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(size, size),
            ZIndex = 6,
            Parent = button,
        })
        local across = bar(part, size, 1.5, color)
        local upright = bar(part, 1.5, size, color)
        if burst.turn then
            move = { Rotation = (math.random() < 0.5 and 1 or -1) * 270 }
        end
        fade = { _children = { across, upright } }
    else -- dot
        local size = 5 + math.random(0, 3)
        part = Create("ImageLabel", {
            Name = "ClickSpark",
            BackgroundTransparency = 1,
            Image = GLOW_IMAGE,
            ImageColor3 = color,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(size * 2, size * 2),
            ZIndex = 6,
            Parent = button,
        })
        move = { Size = UDim2.fromOffset(1, 1) }
        fade = { ImageTransparency = 1 }
    end

    local goal = { Position = UDim2.new(0.5, dx, 0.5, dy) }
    for key, value in pairs(move) do
        goal[key] = value
    end
    if not fade._stroke and not fade._children then
        for key, value in pairs(fade) do
            goal[key] = value
        end
    end
    tween(part, life, goal, Enum.EasingStyle.Quad)
    if fade._stroke then
        tween(part:FindFirstChildOfClass("UIStroke"), life, { Transparency = 1 }, Enum.EasingStyle.Quad)
    elseif fade._children then
        for _, child in ipairs(fade._children) do
            tween(child, life, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
        end
    end
    task.delay(life + 0.05, function()
        part:Destroy()
    end)
end

function ClickBurst.release(holder, opened, theme)
    local button = holder.Parent
    local scale = scaleOf(holder)
    -- pop with overshoot (Back) from the dipped size
    scale.Scale = math.min(scale.Scale, PRESS_SCALE)
    tween(scale, 0.38, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
    -- one turn, easing out
    holder.Rotation = 0
    tween(holder, 0.55, { Rotation = opened and 360 or -360 }, Enum.EasingStyle.Quint)
    task.delay(0.6, function()
        if holder.Parent then
            holder.Rotation = 0
        end
    end)
    if button then
        local burst = theme and theme.burst or DEFAULT_BURST
        for _, entry in ipairs(burst.rings) do
            ring(button, entry.delay, entry.size, entry.thickness, entry.color)
        end
        for index = 1, burst.count or SPARK_COUNT do
            spark(button, index, burst)
        end
    end
end

return ClickBurst
