--[[
    UI/Controls/Switch.lua
    On/off toggle (Atlas AddSwitch).

        section:AddSwitch({
            Text = "Autofarm",
            Flag = "autofarm.enabled",   -- setting it reads/writes (optional)
            Default = false,             -- used when there is no Flag
            Tooltip = "Farms the selected field",
            Callback = function(enabled) end,  -- optional
        })

    Returns { Set(value), Get(), Frame }.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Binding = require("UI/Binding")

return function(section, options)
    local control = { Section = section }

    local frame = Create("TextButton", {
        Name = "Switch",
        BackgroundColor3 = Theme.Colors.Control,
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.corner(4) })
    control.Frame = frame

    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(2, 0),
        Size = UDim2.new(1, -50, 1, 0),
        Parent = frame,
    })

    local track = Create("Frame", {
        Name = "Track",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -2, 0.5, 0),
        Size = UDim2.fromOffset(36, 18),
        BackgroundColor3 = Theme.Colors.Control,
        Parent = frame,
    }, { Create.corner(9), Create.stroke(Theme.Colors.Stroke) })

    local knob = Create("Frame", {
        Name = "Knob",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 2, 0.5, 0),
        Size = UDim2.fromOffset(14, 14),
        BackgroundColor3 = Theme.Colors.SubText,
        Parent = track,
    }, { Create.corner(7) })

    local value = false

    local function render(animate)
        local info = TweenInfo.new(animate and Theme.TweenTime or 0)
        local goalTrack = { BackgroundColor3 = value and Theme.Colors.Accent or Theme.Colors.Control }
        local goalKnob = {
            Position = value and UDim2.new(1, -16, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
            BackgroundColor3 = value and Color3.new(1, 1, 1) or Theme.Colors.SubText,
        }
        Services.TweenService:Create(track, info, goalTrack):Play()
        Services.TweenService:Create(knob, info, goalKnob):Play()
    end

    local function apply(newValue)
        value = newValue == true
        render(true)
    end

    value = Binding.attach(control, options, apply) == true
    render(false)

    section.Window.Maid:Give(frame.MouseButton1Click:Connect(function()
        value = not value
        render(true)
        Binding.write(control, options, value)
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
