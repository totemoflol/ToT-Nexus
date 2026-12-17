--[[
    UI/Controls/Info.lua
    The round "?" button on a control that has a description. It is the ONLY way a description
    is shown: hovering or tapping the control itself (turning a switch on, dragging a slider)
    shows nothing; pressing the "?" shows the description box (Window:ShowTooltip) and pressing
    it again hides it.

        Info.attach(section, parent, options, place)
            parent   the control's frame; the button is a child of it
            options  the control's options (Text, Tooltip)
            place    { Position = UDim2, AnchorPoint = Vector2, ZIndex = number } (optional;
                     default: right edge, centred, 12 px in)

    Returns the button, or nil when the control has no description. `Info.SIZE` is the button's
    width and height, so controls can leave room for it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")

local Info = {}

Info.SIZE = 18 -- px; large enough to press on a touch screen

function Info.has(options)
    return options ~= nil and options.Tooltip ~= nil and options.Tooltip ~= ""
end

function Info.attach(section, parent, options, place)
    if not Info.has(options) then
        return nil
    end
    place = place or {}
    local button = Create("TextButton", {
        Name = "Info",
        AnchorPoint = place.AnchorPoint or Vector2.new(1, 0.5),
        Position = place.Position or UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(Info.SIZE, Info.SIZE),
        BackgroundTransparency = 1,
        Font = Theme.Fonts.Bold,
        Text = "?",
        TextColor3 = Theme.Colors.SubText,
        TextSize = 12,
        AutoButtonColor = false,
        ZIndex = place.ZIndex or 3,
        Parent = parent,
    }, { Create.corner(Info.SIZE / 2), Create.stroke(Theme.Colors.SubText, 1) })
    local window = section.Window
    window.Maid:Give(button.MouseButton1Click:Connect(function()
        if window.TooltipSource == button and window.Tooltip then
            window:HideTooltip()
        else
            window:ShowTooltip(tostring(options.Text or ""), options.Tooltip, button)
        end
    end))
    return button
end

return Info
