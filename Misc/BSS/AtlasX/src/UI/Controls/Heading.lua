--[[
    UI/Controls/Heading.lua
    A small title with a fine line after it, for the parts of a long card. Hidden while searching.

        section:AddHeading("Precise")
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")

return function(section, text)
    local frame = Create("Frame", {
        Name = "Heading",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    local length = Create.textWidth(text, 11, Theme.Fonts.Bold)
    Create.text({
        Name = "Label",
        Text = text,
        Font = Theme.Fonts.Bold,
        TextSize = 11,
        TextColor3 = "@Hint",
        Position = UDim2.fromOffset(0, 3),
        Size = UDim2.new(0, length, 1, -3),
        Parent = frame,
    })
    Create("Frame", {
        Name = "Line",
        BorderSizePixel = 0,
        BackgroundColor3 = "@SidebarDivider",
        Position = UDim2.new(0, length + 8, 0.5, 2),
        Size = UDim2.new(1, -length - 8, 0, 1),
        Parent = frame,
    })
    Theme.layout(frame, function(_, sizes)
        frame.Size = UDim2.new(1, -sizes.SliderInset, 0, 17)
    end)
    section:_register(frame, "")
    return { Frame = frame }
end
