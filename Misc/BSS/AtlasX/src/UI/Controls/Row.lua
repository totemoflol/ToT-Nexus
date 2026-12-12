--[[
    UI/Controls/Row.lua
    Horizontal row of buttons, each as wide as its text, 5 px apart
    (Atlas AddHorizontalAlignment).

        local row = section:AddRow()
        row:AddButton({ Text = "Save", Callback = save })
        row:AddButton({ Text = "Load", Callback = load })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Button = require("UI/Controls/Button")

local GAP = Theme.Sizes.ControlGap

return function(section)
    local frame = Create("Frame", {
        Name = "Row",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, {
        Create.list(GAP, Enum.FillDirection.Horizontal),
    })

    local row = { Frame = frame, Section = section, Buttons = {} }

    function row:AddButton(options)
        local control = Button(section, options, frame)
        table.insert(row.Buttons, control)
        return control
    end

    return row
end
