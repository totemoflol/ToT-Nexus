--[[
    UI/Controls/Missing.lua
    Stand-in for an Atlas control that Atlas X does not have yet. It is drawn
    like the Atlas control it replaces (toggle, dropdown, slider, textbox,
    button or label), dimmed, with " !" after the name, so every Atlas
    feature sits where Atlas puts it and the missing ones are easy to spot.
    Clicking it says the feature is not in Atlas X yet; it changes no
    setting. Debug > "Show Missing Features" hides them all.

        section:AddMissing("Switch", "Auto Star Saw")
        section:AddMissing("Dropdown", "Star Saw Whitelist")
        section:AddMissing("Label", "Amount Left: ?")
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")

local DIM = 0.45 -- text transparency of a missing control

local Missing = {}

Missing.MARK = " !"

local function chevron(parent)
    local arrow = Create("Frame", {
        Name = "Arrow",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -6, 0.5, 0),
        Size = UDim2.fromOffset(14, 8),
        Parent = parent,
    })
    for _, bar in ipairs({ { 4, 45 }, { 10, -45 } }) do
        Create("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            BackgroundColor3 = Theme.Colors.Text,
            BackgroundTransparency = DIM,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(bar[1], 4),
            Size = UDim2.fromOffset(9, 2),
            Rotation = bar[2],
            Parent = arrow,
        }, { Create.corner(1) })
    end
end

local function barText(parent, text, xOffset)
    return Create.text({
        Name = "Label",
        Text = text,
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        TextTransparency = DIM,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(xOffset or 9, 0),
        Size = UDim2.new(1, -(xOffset or 9) - 26, 1, 0),
        Parent = parent,
    })
end

function Missing.build(section, kind, name, options)
    options = options or {}
    local text = tostring(name) .. Missing.MARK
    local sizes = Theme.Sizes
    local frame

    if kind == "Switch" then
        frame = Create("TextButton", {
            Name = "Missing",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, sizes.ControlHeight),
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = Create.nextOrder(),
            Parent = section.Box,
        })
        local box = Create("Frame", {
            Name = "Box",
            BackgroundTransparency = 0.5,
            Size = UDim2.fromOffset(sizes.ControlHeight, sizes.ControlHeight),
            Parent = frame,
        }, { Create.corner(sizes.Corner) })
        Theme.bind(box, "BackgroundColor3", "ToggleBox")
        Create.text({
            Name = "Label",
            Text = text,
            Font = Theme.Fonts.Regular,
            TextSize = sizes.TextSize,
            TextColor3 = Theme.Colors.SubText,
            TextTransparency = DIM,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(sizes.ControlHeight + 5, 0),
            Size = UDim2.new(1, -(sizes.ControlHeight + 5), 1, 0),
            Parent = frame,
        })
    elseif kind == "Dropdown" or kind == "Textbox" then
        local width = options.Wide and UDim.new(1, -sizes.SliderInset) or UDim.new(0, options.Width or sizes.ControlWidth)
        frame = Create("TextButton", {
            Name = "Missing",
            BackgroundColor3 = Theme.Colors.Control,
            BackgroundTransparency = 0.35,
            Size = UDim2.new(width.Scale, width.Offset, 0, sizes.ControlHeight),
            Text = "",
            AutoButtonColor = false,
            ClipsDescendants = true,
            LayoutOrder = Create.nextOrder(),
            Parent = section.Box,
        }, { Create.corner(sizes.Corner) })
        barText(frame, text)
        if kind == "Dropdown" then
            chevron(frame)
        end
    elseif kind == "Slider" then
        frame = Create("TextButton", {
            Name = "Missing",
            BackgroundColor3 = Theme.Colors.Control,
            BackgroundTransparency = 0.35,
            Size = UDim2.new(1, -sizes.SliderInset, 0, sizes.ControlHeight),
            Text = "",
            AutoButtonColor = false,
            LayoutOrder = Create.nextOrder(),
            Parent = section.Box,
        }, { Create.corner(sizes.Corner) })
        barText(frame, sizes.TextIndent .. text, 0)
    elseif kind == "Button" then
        frame = Create("TextButton", {
            Name = "Missing",
            BackgroundTransparency = 0.55,
            Size = UDim2.new(0, 0, 0, sizes.ControlHeight),
            AutomaticSize = Enum.AutomaticSize.X,
            Font = Theme.Fonts.Bold,
            Text = text,
            TextColor3 = Theme.Colors.Text,
            TextTransparency = DIM,
            TextSize = sizes.TextSize,
            AutoButtonColor = false,
            LayoutOrder = Create.nextOrder(),
            Parent = section.Box,
        }, {
            Create.corner(sizes.Corner),
            Create.padding(0, sizes.ButtonPadding, 0, sizes.ButtonPadding),
        })
        Theme.bind(frame, "BackgroundColor3", "Accent")
    else -- Label
        frame = Create("TextButton", {
            Name = "Missing",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, sizes.LabelHeight),
            Font = Theme.Fonts.Regular,
            Text = text,
            TextColor3 = Theme.Colors.Text,
            TextTransparency = DIM,
            TextSize = sizes.LabelTextSize,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextWrapped = true,
            AutomaticSize = Enum.AutomaticSize.Y,
            AutoButtonColor = false,
            LayoutOrder = Create.nextOrder(),
            Parent = section.Box,
        })
    end

    frame:SetAttribute("Missing", tostring(name))
    local window = section.Window
    window.Maid:Give(frame.MouseButton1Click:Connect(function()
        window:Notify(tostring(name), options.Note or "This Atlas feature is not in Atlas X yet.", 3)
    end))
    section:_register(frame, text, options.Tooltip)
    window:_trackMissing(frame)
    return { Frame = frame, Section = section, Missing = true }
end

return Missing
