--[[
    UI/Controls/Textbox.lua
    Text input (Atlas AddTextbox). The value is committed when focus is lost.

        section:AddTextbox({
            Text = "Webhook URL", Flag = "webhook.url",
            Placeholder = "https://discord.com/api/webhooks/...",
            Numeric = false,        -- true: only numbers are accepted
            Secret = false,         -- true: shows dots while not focused
            Callback = function(text) end,
        })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Binding = require("UI/Binding")

return function(section, options)
    local control = { Section = section }
    local hasLabel = options.Text ~= nil and options.Text ~= ""

    local frame = Create("Frame", {
        Name = "Textbox",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    if hasLabel then
        Create.text({
            Name = "Label",
            Text = tostring(options.Text),
            Font = Theme.Fonts.Bold,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(2, 0),
            Size = UDim2.new(0.45, -4, 1, 0),
            Parent = frame,
        })
    end

    local box = Create("TextBox", {
        Name = "Input",
        BackgroundColor3 = Theme.Colors.Control,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 0, 0, 0),
        Size = hasLabel and UDim2.new(0.55, 0, 1, 0) or UDim2.fromScale(1, 1),
        Font = Theme.Fonts.Regular,
        PlaceholderText = options.Placeholder or "",
        PlaceholderColor3 = Theme.Colors.SubText,
        Text = "",
        TextColor3 = Theme.Colors.Text,
        TextSize = Theme.Sizes.TextSize,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ClearTextOnFocus = options.ClearOnFocus == true,
        Parent = frame,
    }, { Create.corner(Theme.Sizes.Corner), Create.padding(0, 6, 0, 6) })

    local value = ""

    local function display()
        if options.Secret and value ~= "" then
            box.Text = string.rep("*", math.min(#value, 16))
        else
            box.Text = tostring(value)
        end
    end

    local function apply(newValue)
        if newValue == nil then
            newValue = ""
        end
        value = options.Numeric and (tonumber(newValue) or 0) or tostring(newValue)
        if not box:IsFocused() then
            display()
        end
    end

    apply(Binding.attach(control, options, apply))

    local maid = section.Window.Maid
    maid:Give(box.Focused:Connect(function()
        if options.Secret then
            box.Text = tostring(value)
        end
    end))
    maid:Give(box.FocusLost:Connect(function()
        local text = box.Text
        if options.Numeric then
            local number = tonumber(text)
            if not number then
                display() -- reject: restore the previous value
                return
            end
            if options.Min then
                number = math.max(number, options.Min)
            end
            if options.Max then
                number = math.min(number, options.Max)
            end
            value = number
        else
            value = text
        end
        display()
        Binding.write(control, options, value)
    end))

    section:_register(frame, options.Text or options.Placeholder, options.Tooltip)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, value)
    end

    function control:Get()
        return value
    end

    return control
end
