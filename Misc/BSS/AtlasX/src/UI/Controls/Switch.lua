--[[
    UI/Controls/Switch.lua
    On/off toggle drawn like Atlas's: a 20 px row with the title and a box
    that shows a check mark (utf8.char(10003)) when on (Atlas option
    toggles: checkmark.Text = enabled and "✓" or "").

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
    }, { Create.corner(Theme.Sizes.Corner) })
    control.Frame = frame

    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(2, 0),
        Size = UDim2.new(1, -28, 1, 0),
        Parent = frame,
    })

    local box = Create("Frame", {
        Name = "Box",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -2, 0.5, 0),
        Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = Theme.Colors.Control,
        Parent = frame,
    }, { Create.corner(Theme.Sizes.Corner) })
    local checkmark = Create.text({
        Name = "Checkmark",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        Parent = box,
    })
    Theme.bind(checkmark, "TextColor3", "Accent")

    local value = false

    local function render()
        checkmark.Text = value and Theme.CheckMark or ""
    end

    local function apply(newValue)
        value = newValue == true
        render()
    end

    value = Binding.attach(control, options, apply) == true
    render()

    section.Window.Maid:Give(frame.MouseButton1Click:Connect(function()
        value = not value
        render()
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
