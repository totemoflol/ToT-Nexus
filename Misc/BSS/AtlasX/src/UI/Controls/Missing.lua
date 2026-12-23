--[[
    UI/Controls/Missing.lua
    Stand-in for an Atlas control that ToT Hub does not have yet. It is drawn
    like the control it replaces (toggle, dropdown, slider, textbox, button or
    label), dimmed, with " !" after the name, so every feature sits where
    Atlas puts it and the missing ones are easy to spot.
    Clicking it says the feature is not available yet; it changes no
    setting. Crossed = true: the name struck through instead, for a feature that is switched
    off for now (Configuration/Paused.lua). Debug > "Show Missing Features" hides them all.

        section:AddMissing("Switch", "Auto Star Saw")
        section:AddMissing("Dropdown", "Star Saw Whitelist")
        section:AddMissing("Label", "Amount Left: ?")
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Field = require("UI/Controls/Field")

local DIM = 0.5 -- transparency of a missing control's text

local Missing = {}

Missing.MARK = " !"

function Missing.build(section, kind, name, options)
    options = options or {}
    local text = tostring(name) .. (options.Crossed and "" or Missing.MARK)
    local boxed = kind == "Dropdown" or kind == "Textbox" or kind == "Slider" or kind == "Button"
    local frame = Create("TextButton", {
        Name = "Missing",
        BackgroundColor3 = "@Control",
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })

    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        frame.AutomaticSize = Enum.AutomaticSize.None
        frame.BackgroundTransparency = boxed and 0.6 or 1
        frame.Size = UDim2.new(1, boxed and -sizes.SliderInset or 0, 0, kind == "Label" and sizes.LabelHeight or sizes.ControlHeight)
        Create.corner(sizes.Corner).Parent = frame
        local bold = boxed and not modern
        local left = boxed and 9 or 0
        if kind == "Dropdown" or kind == "Textbox" then
            local width = Field.width(options, modern)
            frame.Size = UDim2.new(width.Scale, width.Offset, 0, sizes.ControlHeight)
        elseif kind == "Button" and not modern then
            frame.Size = UDim2.fromOffset(Create.textWidth(text, sizes.TextSize, Theme.Fonts.Bold) + 2 * sizes.ButtonPadding, sizes.ControlHeight)
        elseif kind == "Switch" and not modern then
            left = sizes.ControlHeight + 5
            Create("Frame", {
                Name = "Box",
                BorderSizePixel = 0,
                BackgroundColor3 = "@ToggleBox",
                BackgroundTransparency = 0.5,
                Size = UDim2.fromOffset(sizes.ControlHeight, sizes.ControlHeight),
                Parent = frame,
            }, { Create.corner(sizes.Corner) })
        elseif kind == "Switch" then
            Create("Frame", {
                Name = "Box",
                BorderSizePixel = 0,
                BackgroundColor3 = "@Control",
                BackgroundTransparency = 0.4,
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.fromScale(1, 0.5),
                Size = UDim2.fromOffset(30, 16),
                Parent = frame,
            }, { Create.corner(8) })
        end
        Create.text({
            Name = "Label",
            Text = text,
            Font = bold and Theme.Fonts.Bold or Theme.Fonts.Regular,
            TextSize = sizes.TextSize,
            TextColor3 = "@SubText",
            TextTransparency = DIM,
            TextXAlignment = (kind == "Button" and modern) and Enum.TextXAlignment.Center or Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(left, 0),
            Size = UDim2.new(1, -left - (kind == "Dropdown" and 26 or (kind == "Switch" and modern) and 38 or boxed and 9 or 0), 1, 0),
            Parent = frame,
        })
        if options.Crossed then
            Create("Frame", {
                Name = "Line",
                BorderSizePixel = 0,
                BackgroundColor3 = "@SubText",
                BackgroundTransparency = 0.25,
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, left - 2, 0.5, 0),
                Size = UDim2.fromOffset(Create.textWidth(text, sizes.TextSize, Theme.Fonts.Regular) + 4, 1),
                Parent = frame,
            })
        end
        if kind == "Dropdown" then
            Create.arrow({
                Name = "Arrow",
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, modern and -9 or -6, 0.5, 0),
                Parent = frame,
            }, { Kind = "chevron", Transparency = DIM })
        end
    end)

    frame:SetAttribute("Missing", tostring(name))
    local window = section.Window
    frame.MouseButton1Click:Connect(function()
        window:Notify(tostring(name), options.Note or "This feature is not available yet.", 3)
    end)
    section:_register(frame, text)
    if not options.Crossed then
        window:_trackMissing(frame)
    end
    return { Frame = frame, Section = section, Missing = true }
end

return Missing
