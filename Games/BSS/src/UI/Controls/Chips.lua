--[[
    UI/Controls/Chips.lua
    Many on / off settings in little room: a small button for each, lit while it is on. The "?" beside the
    title describes all that need it.

        page:AddChips({
            Text = "In The Field",
            Columns = 3,
            Items = {
                { Text = "Bubbles", Flag = "autofarm.farmbubbles" },
                { Text = "Leaves", Flag = "autofarm.farmleaves", Tooltip = "Walks to flowers with a leaf on them" },
                { Text = "Black Bear", Flag = "autoquest.npcs", Member = "Black Bear" },
                { Text = "Precise", Crossed = "why it is off for now" },
            },
        })

    An item takes Flag / Member / Compute / Callback like a Switch.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binding = require("UI/Binding")
local Create = require("UI/Create")
local Info = require("UI/Controls/Info")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local CAPTION, HEIGHT, GAP = 19, 25, 5
local ON = 0.7 -- transparency of the accent on one that is on

return function(section, options)
    local items = options.Items
    local columns = options.Columns or 3
    local control = { Section = section, Chips = {} }
    local top = options.Text and CAPTION or 0

    local frame = Create("Frame", {
        Name = "Chips",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, top + math.ceil(#items / columns) * (HEIGHT + GAP) - GAP),
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame
    if options.Text then
        Create.text({
            Name = "Label",
            Text = options.Text,
            Font = Theme.Fonts.Bold,
            TextSize = 11,
            TextColor3 = "@Hint",
            Size = UDim2.new(1, 0, 0, CAPTION - 4),
            Parent = frame,
        })
    end

    local notes = {}
    for _, item in ipairs(items) do
        if item.Tooltip then
            table.insert(notes, item.Text .. ": " .. item.Tooltip)
        end
    end
    if options.Tooltip then
        table.insert(notes, 1, options.Tooltip)
    end
    Info.attach(section, frame, { Text = options.Text or "", Tooltip = table.concat(notes, "\n") })

    for index, item in ipairs(items) do
        local chip = { Section = section }
        local value, over = false, false
        local column, line = (index - 1) % columns, (index - 1) // columns
        local button = Create("TextButton", {
            Name = "Chip",
            BorderSizePixel = 0,
            Position = UDim2.new(column / columns, column * GAP / columns, 0, top + line * (HEIGHT + GAP)),
            Size = UDim2.new(1 / columns, -GAP * (columns - 1) / columns, 0, HEIGHT),
            Text = "",
            AutoButtonColor = false,
            Parent = frame,
        }, { Create.corner("Corner") })
        local label = Create.text({
            Name = "Label",
            Text = item.Crossed and "<s>" .. item.Text .. "</s>" or item.Text,
            RichText = item.Crossed ~= nil,
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(3, 0),
            Size = UDim2.new(1, -6, 1, 0),
            ZIndex = 2,
            Parent = button,
        })
        Theme.style(button, function(_, style, colors)
            button.BackgroundColor3 = value and colors.Accent or colors.Control
            button.BackgroundTransparency = value and (over and ON - 0.12 or ON) or (over and 0.25 or 0.5)
            Style.paintEdge(button, style, value and colors.Accent or colors.Text, value and 0.45 or 0.93)
            label.TextColor3 = item.Crossed and colors.Disabled or (value or over) and colors.Text or colors.Hint
        end)
        Style.hover(button, function(on)
            over = on
            Theme.restyle(button)
        end)

        local function apply(newValue)
            newValue = newValue == true
            if newValue ~= value then
                value = newValue
                section:_switched(value and 1 or -1)
                Theme.restyle(button)
            end
        end
        if not item.Crossed then
            apply(Binding.attach(chip, item, apply))
        end
        function chip:Set(newValue)
            apply(newValue)
            Binding.write(chip, item, value)
        end
        function chip:Get()
            return value
        end
        button.MouseButton1Click:Connect(function()
            if item.Crossed then
                section.Window:Notify(item.Text, item.Crossed, 5)
            else
                chip:Set(not value)
            end
        end)
        chip.Frame = button
        control.Chips[item.Text] = chip
        section:_register(button, item.Text, item.Tooltip)
    end

    return control
end
