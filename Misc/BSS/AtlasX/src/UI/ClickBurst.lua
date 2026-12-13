--[[
    UI/ClickBurst.lua
    The toggle button's click animation, in two parts:

        ClickBurst.press(holder)           the icon dips (squash) while held
        ClickBurst.release(holder, opened) pop back with overshoot, a turn of
                                           the icon, two gold rings and a
                                           spray of honey sparks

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
local AMBER = Color3.fromRGB(255, 126, 32)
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

local function spark(button, index)
    local angle = (index / SPARK_COUNT) * math.pi * 2 + math.random() * 0.4
    local distance = SPARK_DISTANCE * (0.75 + math.random() * 0.5)
    local size = 5 + math.random(0, 3)
    local part = Create("ImageLabel", {
        Name = "ClickSpark",
        BackgroundTransparency = 1,
        Image = GLOW_IMAGE,
        ImageColor3 = index % 2 == 0 and GOLD or AMBER,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(size * 2, size * 2),
        ZIndex = 6,
        Parent = button,
    })
    local life = 0.4 + math.random() * 0.2
    tween(part, life, {
        Position = UDim2.new(0.5, math.cos(angle) * distance, 0.5, math.sin(angle) * distance),
        Size = UDim2.fromOffset(1, 1),
        ImageTransparency = 1,
    }, Enum.EasingStyle.Quad)
    task.delay(life + 0.05, function()
        part:Destroy()
    end)
end

function ClickBurst.release(holder, opened)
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
        ring(button, 0, 96, 2.5, GOLD)
        ring(button, 0.09, 72, 1.5, AMBER)
        for index = 1, SPARK_COUNT do
            spark(button, index)
        end
    end
end

return ClickBurst
