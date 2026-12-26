--[[
    UI/Controls/Row.lua
    Buttons side by side (Atlas AddHorizontalAlignment). Classic: each as wide as its text, 5 px
    apart. Modern: they share the width of the card, evenly when every text fits.

        local row = section:AddRow()
        local save = row:AddButton({ Text = "Save", Callback = fn })
        row:AddButton({ Text = "Load", Callback = fn })
        row:SetShown(save, false)       -- the others share its room
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Beta = require("Configuration/Beta")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Button = require("UI/Controls/Button")

local CARD = 285 -- px a card has for a row at the default window size

return function(section)
    local frame = Create("Frame", {
        Name = "Row",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    local list = Create.list(0, Enum.FillDirection.Horizontal)
    list.Parent = frame

    local row = { Frame = frame, Section = section, Buttons = {} }

    local function arrange()
        local sizes, shown = Theme.Sizes, {}
        for _, control in ipairs(row.Buttons) do
            if control.Frame.Visible then
                table.insert(shown, control)
            end
        end
        local count = #shown
        frame.Size = UDim2.new(1, 0, 0, sizes.ControlHeight)
        list.Padding = UDim.new(0, sizes.ControlGap)
        if not Theme.isModern() then
            return
        end
        local gaps = sizes.ControlGap * (count - 1)
        local total, widest = 0, 0
        for _, control in ipairs(shown) do
            total += control.Needed
            widest = math.max(widest, control.Needed)
        end
        local even = widest * count + gaps <= CARD
        for _, control in ipairs(shown) do
            local share = even and 1 / count or control.Needed / total
            control.Frame.Size = UDim2.new(share, -gaps * share, 1, 0)
        end
    end
    -- after the buttons themselves were laid out for the new style
    Theme.layout(frame, function()
        task.defer(arrange)
    end)

    function row:AddButton(options)
        if type(options) == "table" and options.Experimental then -- as Section's controls: marked, or left out (Configuration/Beta)
            options = Beta.control(options)
            if not options then
                return Beta.Skipped
            end
        end
        local control = Button(section, options, row)
        table.insert(row.Buttons, control)
        arrange()
        return control
    end

    function row:SetShown(control, visible)
        if control.Frame.Visible ~= visible then
            control.Frame.Visible = visible
            arrange()
        end
    end

    return row
end
