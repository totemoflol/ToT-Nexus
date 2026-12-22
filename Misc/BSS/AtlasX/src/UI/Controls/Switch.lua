--[[
    UI/Controls/Switch.lua
    On/off switch; the whole row can be pressed. Classic: Atlas's check box on the left ([Atlas
    shot] 20 x 20, dark blue, a check mark when on) and the name after it. Modern: the name on the
    left and a sliding toggle on the right. Its description is shown by the "?" only.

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
local Toggle = require("UI/Toggle")
local Binding = require("UI/Binding")
local Info = require("UI/Controls/Info")

local DETAIL_WIDTH = 70

return function(section, options)
    local control = { Section = section }
    local value = false
    local toggle, detail
    local detailText = ""

    local frame = Create("TextButton", {
        Name = "Switch",
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local function apply(newValue)
        newValue = newValue == true
        if newValue ~= value then
            value = newValue
            section:_switched(value and 1 or -1)
        end
        toggle:Set(value, true)
    end

    value = Binding.attach(control, options, apply) == true
    if value then
        section:_switched(1)
    end

    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        frame.Size = UDim2.new(1, 0, 0, sizes.ControlHeight)
        local left, right -- px taken at both sides of the name
        if modern then
            toggle = Toggle.new(frame, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
            left, right = 0, Toggle.WIDTH + 8
        else
            toggle = Toggle.new(frame, {})
            left, right = sizes.ControlHeight + 5, Info.has(options) and 32 or 0
        end
        toggle:Set(value)
        if options.Detail then
            detail = Create.text({
                Name = "Detail",
                Text = detailText,
                TextSize = 11,
                TextColor3 = modern and "@Hint" or "@SubText",
                TextXAlignment = Enum.TextXAlignment.Right,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, -math.max(right, 8), 0, 0),
                Size = UDim2.new(0, DETAIL_WIDTH, 1, 0),
                Parent = frame,
            })
            right += DETAIL_WIDTH
        end
        local label = Create.text({
            Name = "Label",
            Text = tostring(options.Text or ""),
            TextSize = sizes.TextSize,
            TextColor3 = "@SubText",
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(left, 0),
            Size = UDim2.new(1, -left - right, 1, 0),
            Parent = frame,
        })
        Info.attach(section, frame, options, { Position = UDim2.new(1, -12, 0.5, 0) })
        if modern then
            Style.hover(label, function(over)
                label.TextColor3 = Theme.Colors[over and "Text" or "SubText"]
            end)
        end
    end)

    frame.MouseButton1Click:Connect(function()
        apply(not value)
        Binding.write(control, options, value)
    end)

    section:_register(frame, options.Text, options.Tooltip)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, value)
    end

    function control:Get()
        return value
    end

    function control:SetDetail(text)
        text = tostring(text)
        if detail and text ~= detailText then
            detailText = text
            detail.Text = text
        end
    end

    return control
end
