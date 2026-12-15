--[[
    UI/Branch.lua
    A "tree branch" under a control: rows that belong to it are drawn indented
    with branch lines in front (|- and L), so a player sees they hang off the
    control above. Used for options that only matter for one choice (the
    Coconut Field's Kill Coconut Crab and Fallback Field).

        local group = Branch.group(section)          -- like a section for the rows inside
        local kill  = group:AddSwitch({ ... })
        local pick  = group:AddDropdown({ ... })     -- the last row may open its list
        group:Layout()                               -- draws the lines; call again after
                                                     -- showing / hiding a row
        group.Frame.Visible = false                  -- hides the whole branch

    The rows have their normal height (Theme.Sizes.ControlHeight) plus the list gap;
    the lines are drawn from those numbers, so a dropdown that opens does not
    move them (only the last row may grow).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")

local Branch = {}

local INDENT = 22 -- studs of shift for the rows
local LINE_X = 8 -- x of the vertical line (inside the holder)
local TICK_LENGTH = 10

function Branch.group(section)
    local holder = Create("Frame", {
        Name = "Branch",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    local inner = Create("Frame", {
        Name = "Rows",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(INDENT, 0),
        Size = UDim2.new(1, -INDENT, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = holder,
    }, { Create.list(Theme.Sizes.ControlGap) })

    -- The rows are added through a section-like table whose Box is the inner frame.
    local group = setmetatable({ Box = inner, Frame = holder, Rows = inner, _lines = {} }, { __index = section })

    local function line(name, position, size)
        return Create("Frame", {
            Name = name,
            BackgroundColor3 = Theme.Colors.Disabled,
            BackgroundTransparency = 0.25,
            BorderSizePixel = 0,
            Position = position,
            Size = size,
            Parent = holder,
        })
    end

    -- Draws the vertical line and one tick per visible row (the last one ends the line).
    function group:Layout()
        for _, instance in ipairs(self._lines) do
            instance:Destroy()
        end
        self._lines = {}
        local rowHeight = Theme.Sizes.ControlHeight
        local step = rowHeight + Theme.Sizes.ControlGap
        local visible = 0
        for _, child in ipairs(inner:GetChildren()) do
            if child:IsA("GuiObject") and child.Visible then
                visible += 1
                local middle = (visible - 1) * step + math.floor(rowHeight / 2)
                table.insert(self._lines, line("Tick", UDim2.fromOffset(LINE_X, middle), UDim2.fromOffset(TICK_LENGTH, 1)))
            end
        end
        if visible > 0 then
            local lastMiddle = (visible - 1) * step + math.floor(rowHeight / 2)
            table.insert(self._lines, line("Stem", UDim2.fromOffset(LINE_X, 0), UDim2.fromOffset(1, lastMiddle + 1)))
        end
    end

    return group
end

return Branch
