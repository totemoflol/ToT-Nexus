--[[
    UI/Controls/Label.lua
    Wrapped text line, 17 px high per line like Atlas's AddLabel (UDim2.new(1, 0, 0, 17)). In the
    Modern style "Name: value" lines show the name dimmer, so the value stands out.
    Returns { Set(text), SetColor(color3), Frame }.

        section:AddLabel("Plain text")
        section:AddLabel({ Text = "Grey note", Sub = true })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")

local MAX_NAME = 26 -- letters before the ":" of a "Name: value" line

local ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;", ['"'] = "&quot;", ["'"] = "&apos;" }

local function escape(text)
    return (string.gsub(text, "[&<>\"']", ESCAPES))
end

return function(section, options)
    local text = tostring(options.Text or "")
    local label = Create.text({
        Name = "Label",
        Text = "",
        TextColor3 = options.Sub and "@Hint" or "@Text",
        TextWrapped = true,
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    local control = { Frame = label, Section = section }

    local function render()
        local name, value
        if Theme.isModern() and not options.RichText and not options.Sub then
            name, value = string.match(text, "^([^:\n]+): (.+)$")
        end
        if name and #name <= MAX_NAME then
            local color = Theme.Colors.Hint
            label.RichText = true
            label.Text = ('<font color="rgb(%d,%d,%d)">%s:</font> %s'):format(
                color.R * 255,
                color.G * 255,
                color.B * 255,
                escape(name),
                escape(value)
            )
        else
            label.RichText = options.RichText == true
            label.Text = text
        end
    end

    Theme.layout(label, function(_, sizes, modern)
        label.Size = UDim2.new(1, 0, 0, sizes.LabelHeight)
        label.TextSize = options.Sub and modern and sizes.SmallTextSize or sizes.LabelTextSize
    end)
    Theme.style(label, render)
    section:_register(label, text)

    function control:Set(newText)
        newText = tostring(newText)
        if newText ~= text then
            text = newText
            render()
        end
    end

    -- A fixed colour, or a palette key such as "Good".
    function control:SetColor(color)
        if type(color) == "string" then
            Theme.bind(label, "TextColor3", color)
        else
            label.TextColor3 = color
        end
    end

    return control
end
