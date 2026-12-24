--[[
    UI/Controls/Textbox.lua
    Text input (Atlas AddTextbox): a grey box with the name on the left and the text on the
    right. The value is committed when focus is lost.

        section:AddTextbox({
            Text = "Webhook URL", Flag = "webhook.url",
            Placeholder = "https://discord.com/api/webhooks/...",
            Numeric = false,        -- true: only numbers are accepted (Min, Max)
            Short = false,          -- with Numeric: shown as "500M", and "500m" or "1.2b" can be typed
            Wide = false,           -- true: the whole row instead of 211 px (Classic)
            Secret = false,         -- true: shows dots while not focused
            Callback = function(text) end,
        })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Binding = require("UI/Binding")
local Field = require("UI/Controls/Field")
local Info = require("UI/Controls/Info")
local Util = require("Core/Util")

return function(section, options)
    local control = { Section = section }
    local name = options.Text ~= nil and options.Text ~= "" and tostring(options.Text) or nil
    local value = ""
    local box

    local frame = Create("Frame", {
        Name = "Textbox",
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local function display()
        if options.Secret and value ~= "" then
            box.Text = string.rep("*", math.min(#value, 16))
        elseif options.Short then
            box.Text = Util.formatNumber(value)
        else
            box.Text = tostring(value)
        end
    end

    local function set(newValue)
        if newValue == nil then
            newValue = ""
        end
        value = options.Numeric and (tonumber(newValue) or 0) or tostring(newValue)
    end

    local function apply(newValue)
        set(newValue)
        if not box:IsFocused() then
            display()
        end
    end

    local function commit()
        local text = box.Text
        if options.Numeric then
            local number = tonumber(text) or options.Short and Util.parseNumber(text)
            if not number then
                display() -- not a number: restore the previous value
                return
            end
            number = math.max(number, options.Min or number)
            value = math.min(number, options.Max or number)
        else
            value = text
        end
        display()
        Binding.write(control, options, value)
    end

    set(Binding.attach(control, options, apply))
    local focused = false
    Theme.bind(frame, "BackgroundColor3", "Control")

    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        local width = Field.width(options, modern)
        frame.Size = UDim2.new(width.Scale, width.Offset, 0, sizes.ControlHeight)
        Create.corner(sizes.Corner).Parent = frame
        local font = modern and Theme.Fonts.Regular or Theme.Fonts.Bold
        local left = 9
        if name then
            local length = Create.textWidth(name, sizes.TextSize, font)
            Create.text({
                Name = "Label",
                Text = name,
                Font = font,
                TextSize = sizes.TextSize,
                TextColor3 = modern and "@Hint" or "@SubText",
                Position = UDim2.fromOffset(left, 0),
                Size = UDim2.new(0, length, 1, 0),
                ZIndex = 2,
                Parent = frame,
            })
            left += length + 8
        end
        local right = 9 + (not modern and Info.has(options) and Info.SIZE + 2 or 0)
        box = Create("TextBox", {
            Name = "Input",
            BackgroundTransparency = 1,
            ClipsDescendants = true,
            Size = UDim2.fromScale(1, 1),
            Font = font,
            PlaceholderText = options.Placeholder or "",
            PlaceholderColor3 = "@Disabled",
            Text = "",
            TextColor3 = "@Text",
            TextSize = sizes.TextSize,
            TextXAlignment = name and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ClearTextOnFocus = options.ClearOnFocus == true,
            Parent = frame,
        }, { Create.padding(0, right, 0, left) })
        display()
        box.Focused:Connect(function()
            focused = true
            Theme.restyle(frame)
            if options.Secret then
                box.Text = tostring(value)
            end
        end)
        box.FocusLost:Connect(function()
            focused = false
            Theme.restyle(frame)
            commit()
        end)
        Info.attach(section, frame, options, { Position = UDim2.new(1, -4, 0.5, 0) })
    end)
    Theme.style(frame, function(_, style, colors)
        Style.paintEdge(frame, style, focused and colors.Accent or colors.Text, focused and 0.2 or 0.93)
    end)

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
