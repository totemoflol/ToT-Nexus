--[[
    UI/Controls/Slider.lua
    Numeric slider (Atlas AddSlider): one 20 px bar with the title inside.
    Drag with mouse or touch.

        section:AddSlider({
            Text = "Convert at", Flag = "convert.convertHoneyAt",
            Min = 10, Max = 100, Step = 5, Suffix = "%",
        })

    The config is written when the drag ends (not on every pixel).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Binding = require("UI/Binding")

local function round(value, step)
    return math.floor(value / step + 0.5) * step
end

local function format(value, step)
    if step >= 1 then
        return tostring(math.floor(value + 0.5))
    end
    local decimals = math.max(0, math.ceil(-math.log10(step)))
    return string.format("%." .. decimals .. "f", value)
end

return function(section, options)
    local control = { Section = section }
    local minimum = options.Min or 0
    local maximum = options.Max or 100
    local step = options.Step or 1
    local suffix = options.Suffix or ""

    -- [Atlas] one 20 px bar: the title ("   " .. name) sits inside it at
    -- (0, 0, 0.5, -10), the value on the right, and the "Indicator" fill
    -- tweens to the new width in 0.08 s (Linear, In).
    local frame = Create("Frame", {
        Name = "Slider",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local bar = Create("TextButton", {
        Name = "Bar",
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = Theme.Colors.Control,
        ClipsDescendants = true,
        Size = UDim2.fromScale(1, 1),
        Parent = frame,
    }, { Create.corner(Theme.Sizes.Corner) })
    local fill = Create("Frame", {
        Name = "Indicator",
        BorderSizePixel = 0,
        BackgroundTransparency = 0.35,
        Size = UDim2.fromScale(0, 1),
        Parent = bar,
    }, { Create.corner(Theme.Sizes.Corner) })
    Theme.bind(fill, "BackgroundColor3", "Accent")

    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.new(0, 10, 0.5, -10), -- [Atlas] "   " indent, (0, 0, 0.5, -10)
        Size = UDim2.new(1, -70, 0, 20),
        ZIndex = 2,
        Parent = bar,
    })
    local valueLabel = Create.text({
        Name = "Value",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -8, 0, 0),
        Size = UDim2.new(0, 60, 1, 0),
        ZIndex = 2,
        Parent = bar,
    })

    local value = minimum

    local rendered = false
    local function render()
        local alpha = maximum > minimum and (value - minimum) / (maximum - minimum) or 0
        local goal = UDim2.fromScale(math.clamp(alpha, 0, 1), 1)
        if rendered then
            Services.TweenService:Create(fill, Theme.tweenInfo(Theme.SliderTweenTime), { Size = goal }):Play()
        else
            fill.Size = goal
            rendered = true
        end
        valueLabel.Text = format(value, step) .. suffix
    end

    local function apply(newValue)
        value = math.clamp(round(tonumber(newValue) or minimum, step), minimum, maximum)
        render()
    end

    apply(Binding.attach(control, options, apply))

    local dragging = false
    local function updateFromX(x)
        local alpha = math.clamp((x - bar.AbsolutePosition.X) / math.max(bar.AbsoluteSize.X, 1), 0, 1)
        apply(minimum + (maximum - minimum) * alpha)
    end

    local maid = section.Window.Maid
    maid:Give(bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            updateFromX(input.Position.X)
        end
    end))
    maid:Give(Services.UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            updateFromX(input.Position.X)
        end
    end))
    maid:Give(Services.UserInputService.InputEnded:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            dragging = false
            Binding.write(control, options, value)
        end
    end))

    section:_register(frame, options.Text, options.Tooltip)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, value)
    end

    function control:Get()
        return value
    end

    return control
end
