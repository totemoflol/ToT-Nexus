--[[
    UI/Controls/Row.lua
    Horizontal row of buttons sharing the width equally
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

    local function relayout()
        local count = #row.Buttons
        for _, control in ipairs(row.Buttons) do
            control.Frame.Size = UDim2.new(1 / count, -GAP * (count - 1) / count, 1, 0)
        end
    end

    function row:AddButton(options)
        local control = Button(section, options, frame)
        table.insert(row.Buttons, control)
        relayout()
        return control
    end

    return row
end
