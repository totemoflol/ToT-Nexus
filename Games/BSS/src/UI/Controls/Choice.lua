--[[
    UI/Controls/Choice.lua
    A few options in one bar, one of them chosen (for more than five use a Dropdown). The chosen
    part is filled and slides to where you press.

        section:AddChoice({
            Text = "Hive Colour",                       -- small line above the bar (optional)
            Options = { "Blue", "Red" },
            Fills = { Blue = Color3.new(...), ... },    -- the fill of an option (optional, else a plain grey)
            Flag = "...",                               -- or Compute = { Flags, Get, Set }
            Callback = function(option) end,
        })

    Returns { Set(value), Get(), Frame }.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Binding = require("UI/Binding")
local Create = require("UI/Create")
local Info = require("UI/Controls/Info")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local CAPTION = 18
local INSET = 2 -- px between the bar's edge and the fill

return function(section, options)
    local control = { Section = section }
    local names = options.Options
    local caption = options.Text ~= nil
    local value
    local fill, labels = nil, {}

    local frame = Create("Frame", {
        Name = "Choice",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local function colorOf(name)
        return options.Fills and options.Fills[name] or Theme.mix(Theme.Colors.Control, Theme.Colors.Text, 0.12)
    end
    -- A value that is no option (a route of the player's own) leaves the bar without a fill.
    local function paint(animate)
        local index = table.find(names, value)
        if index then
            local goal = {
                Position = UDim2.new((index - 1) / #names, INSET, 0, INSET),
                BackgroundColor3 = colorOf(value),
            }
            if animate and fill.Visible then
                Animate.tween(fill, goal, 0.16)
            else
                fill.Position, fill.BackgroundColor3 = goal.Position, goal.BackgroundColor3
            end
        end
        fill.Visible = index ~= nil
        for _, label in pairs(labels) do
            Theme.restyle(label)
        end
    end
    local function apply(newValue)
        local changed = newValue ~= value
        value = newValue
        if fill and changed then
            paint(true)
        end
    end
    value = Binding.attach(control, options, apply)

    Theme.layout(frame, function(_, sizes)
        frame:ClearAllChildren()
        table.clear(labels)
        local top = caption and CAPTION or 0
        local height = sizes.ControlHeight + 4
        frame.Size = UDim2.new(1, 0, 0, top + height)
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
        local bar = Create("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(0, top),
            Size = UDim2.new(1, 0, 0, height),
            Parent = frame,
        }, { Create.corner(sizes.Corner) })
        Theme.style(bar, function(_, _, colors)
            bar.BackgroundColor3 = Theme.mix(colors.Section, colors.Window, 0.55)
        end)
        fill = Create("Frame", {
            Name = "Fill",
            BorderSizePixel = 0,
            Size = UDim2.new(1 / #names, -2 * INSET, 1, -2 * INSET),
            Parent = bar,
        }, { Create.corner(sizes.Corner - INSET) })
        for index, name in ipairs(names) do
            local button = Create("TextButton", {
                Name = "Choice_" .. name,
                BackgroundTransparency = 1,
                Text = "",
                AutoButtonColor = false,
                Position = UDim2.fromScale((index - 1) / #names, 0),
                Size = UDim2.fromScale(1 / #names, 1),
                ZIndex = 2,
                Parent = bar,
            })
            local label = Create.text({
                Name = "Label",
                Text = name,
                Font = Theme.Fonts.Medium,
                TextSize = sizes.TextSize,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Size = UDim2.fromScale(1, 1),
                ZIndex = 2,
                Parent = button,
            })
            labels[name] = label
            local over = false
            Theme.style(label, function(_, _, colors)
                if value == name then
                    local color = colorOf(name)
                    label.TextColor3 = Style.onAccent({ Accent = color, Text = colors.Text, Window = colors.Window })
                else
                    label.TextColor3 = colors[over and "Text" or "SubText"]
                end
            end)
            Style.hover(button, function(on)
                over = on
                Theme.restyle(label)
            end)
            button.MouseButton1Click:Connect(function()
                control:Set(name)
            end)
        end
        Theme.style(fill, function()
            local index = table.find(names, value)
            if index then
                fill.BackgroundColor3 = colorOf(value)
            end
        end)
        paint(false)
    end)
    section:_register(frame, options.Text, (options.Tooltip or "") .. " " .. table.concat(names, " "))

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, newValue)
    end

    function control:Get()
        return value
    end

    return control
end
