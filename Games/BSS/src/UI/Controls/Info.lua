--[[
    UI/Controls/Info.lua
    The "?" of a control that has a description. It is the ONLY way a description is shown:
    hovering or tapping the control itself (turning a switch on, dragging a slider) shows
    nothing; pressing the "?" shows the description box (Window:ShowTooltip) and pressing it
    again hides it.

        Info.attach(section, frame, options, { Position = UDim2, Inside = true })

    In the Modern style every "?" of a card stands in one column at the card's right edge, beside
    the controls (Section:_infoColumn makes room for it), so it never covers a name. A button that
    shares its row with others has it inside (Inside = true). In the Classic style it goes to
    `Position` (its right edge, centred). The box also tells the setting's default value.

    Info.SIZE is the width and height of the Classic button, so controls can leave room for it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Theme = require("UI/Theme")
local Create = require("UI/Create")

local Info = {}

Info.SIZE = 18 -- px

function Info.has(options)
    return options ~= nil and options.Tooltip ~= nil and options.Tooltip ~= ""
end

-- "Default: 70%" for a control of a simple setting, else nil.
local function defaultNote(options)
    if not options.Flag or options.Member then
        return nil
    end
    local value = Config.default(options.Flag)
    if type(value) == "boolean" then
        return "Default: " .. (value and "on" or "off")
    elseif type(value) == "number" or type(value) == "string" and value ~= "" then
        return "Default: " .. tostring(value) .. (options.Suffix or "")
    end
    return nil
end

function Info.attach(section, frame, options, place)
    if not Info.has(options) then
        return nil
    end
    place = place or {}
    local sizes = Theme.Sizes
    local button
    if Theme.isModern() then
        -- a quiet round mark in a larger invisible button that is easy to press
        local inside = place.Inside == true
        button = Create("TextButton", {
            Name = "Info",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(inside and 1 or 0, 0),
            Position = UDim2.new(1, inside and 0 or 2, 0, 0),
            Size = UDim2.fromOffset(22, sizes.ControlHeight),
            Text = "",
            AutoButtonColor = false,
            ZIndex = 3,
            Parent = frame,
        })
        Create.text({
            Name = "Mark",
            BackgroundColor3 = "@Text",
            BackgroundTransparency = 0.9,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(14, 14),
            Font = Theme.Fonts.Bold,
            Text = "?",
            TextColor3 = "@Hint",
            TextSize = 10,
            TextXAlignment = Enum.TextXAlignment.Center,
            ZIndex = 3,
            Parent = button,
        }, { Create.corner(7) })
        if not inside then
            section:_infoColumn(button)
        end
    else
        button = Create("TextButton", {
            Name = "Info",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = place.Position or UDim2.new(1, -4, 0.5, 0),
            Size = UDim2.fromOffset(Info.SIZE, Info.SIZE),
            BackgroundTransparency = 1,
            Font = Theme.Fonts.Bold,
            Text = "?",
            TextColor3 = "@SubText",
            TextTransparency = 0.35,
            TextSize = 12,
            AutoButtonColor = false,
            ZIndex = 3,
            Parent = frame,
        }, {
            Create.corner(Info.SIZE / 2),
            Create("UIStroke", { Color = "@SubText", Transparency = 0.6, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }),
        })
    end
    local window = section.Window
    button.MouseButton1Click:Connect(function()
        if window.TooltipSource == button and window.Tooltip then
            window:HideTooltip()
        else
            window:ShowTooltip(tostring(options.Text or options.Placeholder or ""), options.Tooltip, button, defaultNote(options))
        end
    end)
    return button
end

return Info
