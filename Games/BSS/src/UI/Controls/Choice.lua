--[[
    UI/Controls/Choice.lua
    A few options side by side, one of them chosen (for more than five use a Dropdown).

        section:AddChoice({
            Text = "Hive Colour",                       -- small line above the buttons (optional)
            Options = { "Blue", "Red" },
            Dots = { Blue = Color3.new(...), ... },     -- a coloured dot before the name (optional)
            Flag = "...",                               -- or Compute = { Flags, Get, Set }
            Callback = function(option) end,
        })

    Returns { Set(value), Get(), Frame }.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binding = require("UI/Binding")
local Create = require("UI/Create")
local Info = require("UI/Controls/Info")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local GAP = 4
local CAPTION = 18
local DOT = 8

return function(section, options)
    local control = { Section = section }
    local names = options.Options
    local caption = options.Text ~= nil
    local value
    local buttons = {}

    local frame = Create("Frame", {
        Name = "Choice",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local function apply(newValue)
        value = newValue
        for _, button in pairs(buttons) do
            Theme.restyle(button)
        end
    end
    value = Binding.attach(control, options, apply)

    Theme.layout(frame, function(_, sizes)
        frame:ClearAllChildren()
        table.clear(buttons)
        local top = caption and CAPTION or 0
        frame.Size = UDim2.new(1, 0, 0, top + sizes.ControlHeight + 2)
        if caption then
            Create.text({
                Name = "Label",
                Text = options.Text,
                TextSize = sizes.SmallTextSize,
                TextColor3 = "@Hint",
                Size = UDim2.new(1, 0, 0, CAPTION - 2),
                Parent = frame,
            })
        end
        if Info.has(options) then
            Info.attach(section, frame, options)
        end
        for index, name in ipairs(names) do
            local button = Create("TextButton", {
                Name = "Choice_" .. name,
                Text = "",
                AutoButtonColor = false,
                BorderSizePixel = 0,
                Position = UDim2.new((index - 1) / #names, (index - 1) * GAP / #names, 0, top),
                Size = UDim2.new(1 / #names, -GAP * (#names - 1) / #names, 0, sizes.ControlHeight + 2),
                Parent = frame,
            }, { Create.corner(sizes.Corner) })
            buttons[name] = button
            local color = options.Dots and options.Dots[name]
            local label = Create.text({
                Name = "Label",
                Text = name,
                Font = Theme.Fonts.Bold,
                TextSize = sizes.TextSize,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Position = UDim2.fromOffset(color and DOT + 4 or 0, 0),
                Size = UDim2.new(1, color and -DOT - 4 or 0, 1, 0),
                ZIndex = 2,
                Parent = button,
            })
            if color then
                Create("Frame", {
                    Name = "Dot",
                    BackgroundColor3 = color,
                    BorderSizePixel = 0,
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.new(0, 9, 0.5, 0),
                    Size = UDim2.fromOffset(DOT, DOT),
                    ZIndex = 2,
                    Parent = button,
                }, { Create.corner(DOT / 2) })
            end
            local over = false
            Theme.style(button, function(_, style, colors)
                local chosen = value == name
                button.BackgroundColor3 = colors[chosen and "Accent" or "Control"]
                button.BackgroundTransparency = chosen and 0.68 or over and 0.1 or 0.4
                Style.paintEdge(button, style, colors[chosen and "Accent" or "Text"], chosen and 0.2 or 0.9)
                label.TextColor3 = colors[chosen and "Text" or "SubText"]
            end)
            Style.hover(button, function(on)
                over = on
                Theme.restyle(button)
            end)
            button.MouseButton1Click:Connect(function()
                control:Set(name)
            end)
        end
    end)
    section:_register(frame, (options.Text or "") .. " " .. table.concat(names, " "), options.Tooltip)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, newValue)
    end

    function control:Get()
        return value
    end

    return control
end
