--[[
    UI/Controls/Label.lua
    Wrapped text line, 17 px high per line like Atlas's AddLabel
    (UDim2.new(1, 0, 0, 17)). Returns { Set(text), SetColor(color3), Frame }.

        section:AddLabel("Plain text")
        section:AddLabel({ Text = "Grey note", Sub = true })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")

return function(section, options)
    local label = Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        Font = Theme.Fonts.Regular, -- [Atlas shot] GothamMedium 14, white
        TextColor3 = options.Sub and Theme.Colors.SubText or Theme.Colors.Text,
        TextSize = Theme.Sizes.LabelTextSize,
        TextWrapped = true,
        RichText = options.RichText == true,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.LabelHeight),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    section:_register(label, options.Text, options.Tooltip)

    local control = { Frame = label, Section = section }

    function control:Set(text)
        label.Text = tostring(text)
    end

    function control:SetColor(color)
        label.TextColor3 = color
    end

    return control
end
