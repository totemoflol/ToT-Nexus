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
        section:SetShown(group.Frame, false)         -- hides the whole branch

    The rows have their normal height (Theme.Sizes.ControlHeight) plus the list gap;
    the lines are drawn from those numbers, so a dropdown that opens does not
    move them (only the last row may grow).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Theme = require("UI/Theme")

local Branch = {}

local INDENT = 20 -- px the rows are moved in
local LINE_X = 6 -- x of the vertical line (inside the holder)
local TICK_LENGTH = 9

function Branch.group(section)
    local rows = Create("Frame", {
        Name = "Rows",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(INDENT, 0),
        Size = UDim2.new(1, -INDENT, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    }, { Create.controlList() })
    local holder = Create("Frame", {
        Name = "Branch",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { rows })

    -- The rows are added through a section-like table whose Box is the inner frame; Root is the
    -- folder it is in (search, "?" column, count of switches that are on).
    local group = setmetatable({ Box = rows, Frame = holder, Rows = rows, Root = section }, { __index = section })
    local lines = {}

    local function line(name, x, y, width, height)
        table.insert(lines, Create("Frame", {
            Name = name,
            BackgroundColor3 = "@Disabled",
            BackgroundTransparency = 0.25,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(x, y),
            Size = UDim2.fromOffset(width, height),
            Parent = holder,
        }))
    end

    -- Draws the vertical line and one tick per visible row (the last one ends the line).
    function group:Layout()
        for _, instance in ipairs(lines) do
            instance:Destroy()
        end
        table.clear(lines)
        local height = Theme.Sizes.ControlHeight
        local middle = math.floor(height / 2)
        local last
        for _, child in ipairs(rows:GetChildren()) do
            if child:IsA("GuiObject") and child.Visible then
                last = last and last + height + Theme.Sizes.ControlGap or middle
                line("Tick", LINE_X, last, TICK_LENGTH, 1)
            end
        end
        if last then
            line("Stem", LINE_X, 0, 1, last + 1)
        end
    end
    Theme.layout(holder, function()
        group:Layout()
    end)

    return group
end

return Branch
