--[[
    UI/Style.lua
    How the parts of the window are dressed in the two styles (Theme.Style): "Classic" is Atlas's
    flat look, "Modern" has quiet fills with fine edges and one accent gradient for what is on or
    important. Everything here follows theme changes by itself (Theme.style / Theme.bind).

        Style.surface(box, "Control", 0.93)   a filled box with a fine edge (Modern)
        Style.accent(frame, "Accent")         the accent gradient (Modern) or a flat colour (Classic)
        Style.button(button, getKind)         "primary", "danger" or plain, with hover
        Style.hover(button, fn)               fn(true / false); a finger does not hover
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Services = require("Core/Services")
local Theme = require("UI/Theme")

local Style = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function child(instance, className, name)
    local found = instance:FindFirstChild(name)
    if not found then
        found = Instance.new(className)
        found.Name = name
        found.Parent = instance
    end
    return found
end

-- The element's own UIGradient / UIStroke (made on first use).
function Style.gradient(instance)
    return child(instance, "UIGradient", "ThemeGradient")
end

function Style.stroke(instance)
    local stroke = instance:FindFirstChild("ThemeStroke")
    if not stroke then
        stroke = child(instance, "UIStroke", "ThemeStroke")
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    end
    return stroke
end

local function luminance(color)
    return 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
end

-- Text colour that stays readable on the accent gradient: the theme's text
-- on dark accents, a near-black on bright ones (Honey, Mint, Sakura...).
function Style.onAccent(colors)
    local bright = math.max(luminance(colors.Accent), luminance(colors.Accent2 or colors.Accent))
    if bright > 0.55 then
        return Theme.mix(colors.Window, BLACK, 0.4)
    end
    return colors.Text
end

-- Paints `instance` with the accent gradient (Modern; `transparency` 0-1) or the flat colour
-- `classicKey` (Classic). A gradient also tints the text of the object it sits on, so text
-- belongs on a child label.
function Style.paintAccent(instance, style, colors, classicKey, transparency, rotation)
    if style == "Modern" then
        local gradient = Style.gradient(instance)
        gradient.Color = ColorSequence.new(colors.Accent, colors.Accent2)
        gradient.Rotation = rotation or 0
        gradient.Enabled = true
        instance.BackgroundColor3 = WHITE
    else
        Style.plain(instance)
        instance.BackgroundColor3 = colors[classicKey or "Accent"]
    end
    if transparency then
        instance.BackgroundTransparency = style == "Modern" and transparency or 0
    end
end

function Style.plain(instance)
    local gradient = instance:FindFirstChild("ThemeGradient")
    if gradient then
        gradient.Enabled = false
    end
end

function Style.accent(instance, classicKey, transparency, rotation)
    return Theme.style(instance, function(target, style, colors)
        Style.paintAccent(target, style, colors, classicKey, transparency, rotation)
    end)
end

-- A fine light edge in the Modern style (transparency 1 = none).
function Style.paintEdge(instance, style, color, transparency)
    if style == "Modern" and transparency < 1 then
        local stroke = Style.stroke(instance)
        stroke.Color = color
        stroke.Transparency = transparency
        stroke.Enabled = true
    else
        local stroke = instance:FindFirstChild("ThemeStroke")
        if stroke then
            stroke.Enabled = false
        end
    end
end

function Style.edge(instance, transparency)
    return Theme.style(instance, function(target, style, colors)
        Style.paintEdge(target, style, colors.Text, transparency or 0.92)
    end)
end

-- A box that holds something: filled with palette colour `key`, a fine edge in Modern.
function Style.surface(instance, key, edge)
    Theme.bind(instance, "BackgroundColor3", key or "Control")
    return Style.edge(instance, edge or 0.93)
end

-- fn(true) when the mouse comes over `button`, fn(false) when it leaves. A finger does not
-- hover: it would leave the button lit after a tap.
function Style.hover(button, fn)
    button.MouseEnter:Connect(function()
        if Services.UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then
            fn(true)
        end
    end)
    button.MouseLeave:Connect(function()
        fn(false)
    end)
end

-- Fades a surface between its resting and its hover colour.
function Style.hoverFill(button, key, hoverKey)
    Style.hover(button, function(over)
        Animate.tween(button, { BackgroundColor3 = Theme.Colors[over and hoverKey or key] }, 0.12)
    end)
end

--[[
    A button. Modern: "primary" is the accent gradient, "danger" a red tint, anything else a quiet
    fill. Classic: every button is Atlas's blue one. `label` is the TextLabel (or the button
    itself) that shows the text; give primary buttons their own label (see paintAccent). `mark` is
    a "?" on the button, if any. `kind` may be a function: Theme.restyle(button) asks it again.
]]
function Style.button(button, label, kindOrAsk, mark)
    local over = false
    Theme.style(button, function(_, style, colors)
        local kind = kindOrAsk
        if type(kind) == "function" then
            kind = kind()
        end
        local text = colors.Text
        if style ~= "Modern" then
            Style.plain(button)
            Style.paintEdge(button, style, WHITE, 1)
            button.BackgroundColor3 = colors.Accent
            button.BackgroundTransparency = over and 0.15 or 0
        elseif kind == "primary" then
            Style.paintAccent(button, style, colors)
            Style.paintEdge(button, style, WHITE, over and 0.55 or 0.8)
            button.BackgroundTransparency = 0
            text = Style.onAccent(colors)
        else
            Style.plain(button)
            local fill = kind == "danger" and Theme.mix(colors.Control, colors.Bad, 0.22) or colors.Control
            button.BackgroundColor3 = over and Theme.mix(fill, colors.Text, 0.1) or fill
            button.BackgroundTransparency = 0
            Style.paintEdge(button, style, kind == "danger" and colors.Bad or colors.Text, kind == "danger" and 0.7 or 0.9)
            text = kind == "danger" and Theme.mix(colors.Text, colors.Bad, 0.35) or colors.Text
        end
        label.TextColor3 = text
        if mark then
            mark.TextColor3 = text
            mark.BackgroundColor3 = text
        end
    end)
    Style.hover(button, function(value)
        over = value
        Theme.restyle(button)
    end)
end

return Style
