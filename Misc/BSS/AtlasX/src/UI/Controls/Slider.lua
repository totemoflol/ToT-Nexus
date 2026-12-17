--[[
    UI/Controls/Slider.lua
    Numeric slider (Atlas AddSlider): one grey 20 px bar with the title and
    the value inside and a lighter fill.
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
local Style = require("UI/Style")
local Binding = require("UI/Binding")
local Info = require("UI/Controls/Info")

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
        Size = UDim2.new(1, -Theme.Sizes.SliderInset, 0, Theme.Sizes.ControlHeight),
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    -- a slider with a description is a little shorter: the "?" button sits to the right of the bar
    local hasInfo = Info.has(options)
    local bar = Create("TextButton", {
        Name = "Bar",
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = Theme.Colors.Control,
        ClipsDescendants = true,
        Size = hasInfo and UDim2.new(1, -(Info.SIZE + 6), 1, 0) or UDim2.fromScale(1, 1),
        Parent = frame,
    }, { Create.corner(Theme.Sizes.Corner) })
    Info.attach(section, frame, options, { Position = UDim2.new(1, -2, 0.5, 0) })
    -- [Atlas shot] (52, 53, 57) bar with a (66, 67, 71) fill; the name and
    -- the value in grey GothamBold 14.
    local fill = Create("Frame", {
        Name = "Indicator",
        BorderSizePixel = 0,
        BackgroundColor3 = Theme.Colors.SliderFill,
        Size = UDim2.fromScale(0, 1),
        Parent = bar,
    }, { Create.corner(Theme.Sizes.Corner) })
    Style.edge(bar, 0.88)
    Style.fill(fill)

    Create.text({
        Name = "Label",
        Text = Theme.Sizes.TextIndent .. tostring(options.Text or ""), -- [Atlas] "   " .. name
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.new(0, 0, 0.5, -10), -- [Atlas] (0, 0, 0.5, -10)
        Size = UDim2.new(1, -70, 0, 20),
        ZIndex = 2,
        Parent = bar,
    })
    local valueLabel = Create.text({
        Name = "Value",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -15, 0, 0),
        Size = UDim2.new(0, 70, 1, 0),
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

    section:_register(frame, options.Text)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, value)
    end

    function control:Get()
        return value
    end

    return control
end
