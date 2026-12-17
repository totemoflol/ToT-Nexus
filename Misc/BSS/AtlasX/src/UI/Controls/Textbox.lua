--[[
    UI/Controls/Textbox.lua
    Text input (Atlas AddTextbox), a fixed-width grey box. The value is
    committed when focus is lost.

        section:AddTextbox({
            Text = "Webhook URL", Flag = "webhook.url",
            Placeholder = "https://discord.com/api/webhooks/...",
            Numeric = false,        -- true: only numbers are accepted
            Wide = false,           -- true: the whole row instead of 211 px
            Secret = false,         -- true: shows dots while not focused
            Callback = function(text) end,
        })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Binding = require("UI/Binding")
local Info = require("UI/Controls/Info")

return function(section, options)
    local control = { Section = section }
    local hasLabel = options.Text ~= nil and options.Text ~= ""

    -- [Atlas shot] a grey (52, 53, 57) box, 211 px wide (or the whole row
    -- with Wide = true), grey GothamBold 14 text after a 3-space indent. A
    -- named box shows its name on the left and the value on the right.
    local width = options.Wide and UDim.new(1, -Theme.Sizes.SliderInset) or UDim.new(0, options.Width or Theme.Sizes.ControlWidth)
    local frame = Create("Frame", {
        Name = "Textbox",
        BackgroundColor3 = Theme.Colors.Control,
        Size = UDim2.new(width.Scale, width.Offset, 0, Theme.Sizes.ControlHeight),
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.corner(Theme.Sizes.Corner) })
    Style.edge(frame, 0.88)
    control.Frame = frame

    if hasLabel then
        Create.text({
            Name = "Label",
            Text = Theme.Sizes.TextIndent .. tostring(options.Text),
            Font = Theme.Fonts.Bold,
            TextSize = Theme.Sizes.TextSize,
            TextColor3 = Theme.Colors.SubText,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Size = UDim2.new(options.Wide and 0.35 or 0.55, 0, 1, 0),
            Parent = frame,
        })
    end

    local box = Create("TextBox", {
        Name = "Input",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -(Info.has(options) and Info.SIZE + 6 or 0), 0, 0),
        Size = hasLabel and UDim2.new(options.Wide and 0.65 or 0.45, 0, 1, 0)
            or UDim2.new(1, -(Info.has(options) and Info.SIZE + 6 or 0), 1, 0),
        Font = Theme.Fonts.Bold,
        PlaceholderText = options.Placeholder or "",
        PlaceholderColor3 = Theme.Colors.SubText,
        Text = "",
        TextColor3 = Theme.Colors.Text,
        TextSize = Theme.Sizes.TextSize,
        TextXAlignment = hasLabel and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ClearTextOnFocus = options.ClearOnFocus == true,
        Parent = frame,
    }, { Create.padding(0, 9, 0, hasLabel and 4 or 9) })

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

    Info.attach(section, frame, options, { Position = UDim2.new(1, -4, 0.5, 0) })
    section:_register(frame, options.Text or options.Placeholder)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, value)
    end

    function control:Get()
        return value
    end

    return control
end
