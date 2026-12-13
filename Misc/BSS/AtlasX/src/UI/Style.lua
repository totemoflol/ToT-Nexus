--[[
    UI/Style.lua
    How each kind of element is dressed for the current theme style
    (Theme.Style): "Classic" is Atlas's flat look and leaves elements exactly
    as Atlas draws them; "Modern" adds gradients, fine edges and accents.

    Every helper registers with Theme.style(), so the dressing follows theme
    changes. Gradients and strokes it adds are named "ThemeGradient" and
    "ThemeStroke" and are only enabled in the Modern style.

        Style.button(button)          accent gradient fill
        Style.edge(frame)             a faint light edge (inputs, cards)
        Style.check(box, getValue)    check box: accent gradient when on
        Style.fill(indicator)         slider fill gradient
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")

local Style = {}

local WHITE = Color3.new(1, 1, 1)

function Style.sequence(a, b)
    return ColorSequence.new(a, b)
end

-- The element's own UIGradient (made on first use).
function Style.gradient(instance)
    local gradient = instance:FindFirstChild("ThemeGradient")
    if not gradient then
        gradient = Instance.new("UIGradient")
        gradient.Name = "ThemeGradient"
        gradient.Parent = instance
    end
    return gradient
end

--[[
    A UIGradient also colours the text of the TextButton it sits on (accent
    purple/pink on tab names, and the see-through end of the header wash
    fading the folder titles). Style.shieldText draws the text in a child
    label instead, which the gradient does not touch: the button keeps its
    real Text (sizing, search, code reading it) but its own text is made
    invisible, and a child label above it follows Text, TextColor3, Font,
    TextSize, alignment, RichText and wrapping.
]]
local MIRRORED = {
    "Text", "TextColor3", "Font", "FontFace", "TextSize", "TextXAlignment", "TextYAlignment",
    "RichText", "TextWrapped", "TextTruncate", "LineHeight",
}

function Style.shieldText(instance)
    if instance:FindFirstChild("TextMirror") then
        return
    end
    local mirror = Instance.new("TextLabel")
    mirror.Name = "TextMirror"
    mirror.BackgroundTransparency = 1
    mirror.BorderSizePixel = 0
    mirror.Size = UDim2.fromScale(1, 1)
    mirror.Active = false
    mirror.ZIndex = instance.ZIndex + 1
    local function sync(property)
        local ok, value = pcall(function()
            return instance[property]
        end)
        if ok then
            pcall(function()
                mirror[property] = value
            end)
        end
    end
    for _, property in ipairs(MIRRORED) do
        sync(property)
        instance:GetPropertyChangedSignal(property):Connect(function()
            sync(property)
        end)
    end
    instance:GetPropertyChangedSignal("ZIndex"):Connect(function()
        mirror.ZIndex = instance.ZIndex + 1
    end)
    instance.TextTransparency = 1
    mirror.Parent = instance
end

-- The element's own UIStroke (made on first use).
function Style.stroke(instance)
    local stroke = instance:FindFirstChild("ThemeStroke")
    if not stroke then
        stroke = Instance.new("UIStroke")
        stroke.Name = "ThemeStroke"
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Parent = instance
    end
    return stroke
end

local function disable(instance)
    local gradient = instance:FindFirstChild("ThemeGradient")
    if gradient then
        gradient.Enabled = false
    end
    local stroke = instance:FindFirstChild("ThemeStroke")
    if stroke then
        stroke.Enabled = false
    end
end
Style.disable = disable

local function luminance(color)
    return 0.2126 * color.R + 0.7152 * color.G + 0.0722 * color.B
end

-- Text colour that stays readable on the accent gradient: the theme's text
-- on dark accents, a near-black on bright ones (Honey, Mint, Sakura...).
function Style.onAccent(colors)
    local bright = math.max(luminance(colors.Accent), luminance(colors.Accent2 or colors.Accent))
    if bright > 0.55 then
        return Theme.mix(colors.Window, Color3.new(0, 0, 0), 0.4)
    end
    return colors.Text
end

-- Fills `instance` with the accent gradient (Modern) or `classicKey`
-- (Classic).
local function accentFill(instance, style, colors, classicKey, rotation)
    if style == "Modern" then
        instance.BackgroundColor3 = WHITE
        local gradient = Style.gradient(instance)
        gradient.Color = Style.sequence(colors.Accent, colors.Accent2)
        gradient.Transparency = NumberSequence.new(0)
        gradient.Rotation = rotation or 0
        gradient.Enabled = true
    else
        disable(instance)
        instance.BackgroundColor3 = colors[classicKey]
    end
end
Style.accentFill = accentFill

-- A faint light edge.
local function edge(instance, style, colors, transparency)
    if style == "Modern" then
        local stroke = Style.stroke(instance)
        stroke.Color = colors.Text
        stroke.Thickness = 1
        stroke.Transparency = transparency or 0.9
        stroke.Enabled = true
    else
        local stroke = instance:FindFirstChild("ThemeStroke")
        if stroke then
            stroke.Enabled = false
        end
    end
end
Style.edgeOf = edge

function Style.button(button)
    return Theme.style(button, function(instance, style, colors)
        accentFill(instance, style, colors, "Accent", 0)
        edge(instance, style, colors, 0.82)
        instance.TextColor3 = style == "Modern" and Style.onAccent(colors) or colors.Text
    end)
end

-- Inputs (dropdowns, textboxes, slider bars): a fine edge in Modern.
function Style.edge(instance, transparency)
    return Theme.style(instance, function(target, style, colors)
        edge(target, style, colors, transparency)
    end)
end

-- Check box: Classic keeps Atlas's dark-accent box; Modern shows a plain
-- box with an edge while off and an accent gradient while on.
function Style.check(box, getValue)
    return Theme.style(box, function(instance, style, colors)
        local mark = instance:FindFirstChild("Checkmark")
        if mark then
            mark.TextColor3 = (style == "Modern" and getValue()) and Style.onAccent(colors) or colors.Text
        end
        if style == "Modern" then
            if getValue() then
                accentFill(instance, style, colors, "ToggleBox", 45)
                edge(instance, style, colors, 1)
            else
                local gradient = instance:FindFirstChild("ThemeGradient")
                if gradient then
                    gradient.Enabled = false
                end
                instance.BackgroundColor3 = colors.Control
                edge(instance, style, colors, 0.82)
            end
        else
            disable(instance)
            instance.BackgroundColor3 = colors.ToggleBox
        end
    end)
end

-- Slider fill: Atlas's grey bar (Classic) or a soft accent gradient.
function Style.fill(indicator)
    return Theme.style(indicator, function(instance, style, colors)
        if style == "Modern" then
            instance.BackgroundColor3 = WHITE
            local gradient = Style.gradient(instance)
            gradient.Color = Style.sequence(colors.Accent, colors.Accent2)
            gradient.Transparency = NumberSequence.new(0.35)
            gradient.Rotation = 0
            gradient.Enabled = true
        else
            disable(instance)
            instance.BackgroundColor3 = colors.SliderFill
        end
    end)
end

return Style
