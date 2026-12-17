--[[
    UI/Controls/Switch.lua
    On/off toggle drawn like Atlas's: a 20 px row with a check box on the
    left that shows a check mark (utf8.char(10003)) when on (Atlas option
    toggles: checkmark.Text = enabled and "✓" or ""), and the name after it.
    [Atlas shot] the box is 20 x 20, dark blue (the accent darkened), the
    name GothamMedium 14 in light grey; a toggle with a description has a
    round "?" on the right that shows it (the only way it is shown).

        section:AddSwitch({
            Text = "Autofarm",
            Flag = "autofarm.enabled",   -- setting it reads/writes (optional)
            Default = false,             -- used when there is no Flag
            Tooltip = "Farms the selected field",
            Callback = function(enabled) end,  -- optional
            Detail = true,                     -- optional: a small text on the right
        })

    Returns { Set(value), Get(), SetDetail(text), Frame }.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Binding = require("UI/Binding")
local Info = require("UI/Controls/Info")

return function(section, options)
    local control = { Section = section }
    local value = false

    local frame = Create("TextButton", {
        Name = "Switch",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local box = Create("Frame", {
        Name = "Box",
        Size = UDim2.fromOffset(Theme.Sizes.ControlHeight, Theme.Sizes.ControlHeight),
        Parent = frame,
    }, { Create.corner(Theme.Sizes.Corner) })
    Style.check(box, function()
        return value
    end)
    local checkmark = Create.text({
        Name = "Checkmark",
        Text = "",
        Font = Theme.Fonts.Medium,
        TextSize = 18,
        TextColor3 = Theme.Colors.Text,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        Parent = box,
    })

    local hasInfo = Info.has(options)
    local detailWidth = options.Detail and 62 or 0
    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        Font = Theme.Fonts.Regular,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(Theme.Sizes.ControlHeight + 5, 0),
        Size = UDim2.new(1, -(Theme.Sizes.ControlHeight + 5) - (hasInfo and 32 or 0) - detailWidth, 1, 0),
        Parent = frame,
    })

    -- a small text on the right (a timer, a count ...), set with control:SetDetail
    local detail
    if options.Detail then
        detail = Create.text({
            Name = "Detail",
            Text = "",
            Font = Theme.Fonts.Regular,
            TextSize = 11,
            TextColor3 = Theme.Colors.SubText,
            TextXAlignment = Enum.TextXAlignment.Right,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, hasInfo and -30 or -8, 0, 0),
            Size = UDim2.new(0, detailWidth, 1, 0),
            Parent = frame,
        })
    end

    -- round "?" button on the right: the only way the description is shown
    Info.attach(section, frame, options, { Position = UDim2.new(1, -12, 0.5, 0), ZIndex = 2 })

    local function render()
        checkmark.Text = value and Theme.CheckMark or ""
        Theme.restyle(box)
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

    section:_register(frame, options.Text)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, value)
    end

    function control:Get()
        return value
    end

    function control:SetDetail(text)
        if detail then
            detail.Text = tostring(text)
        end
    end

    return control
end
