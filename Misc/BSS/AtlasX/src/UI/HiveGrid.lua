--[[
    UI/HiveGrid.lua
    The hive as a grid for the Hive tab: 5 columns by 10 rows of cells (x 1-5, y 1-10), one button
    each, showing the bee in it.

        local grid = HiveGrid.new(section, { OnSelect = function(x, y) end })
        grid:Update(cells, status, selectedKey)

    Colours (status from HivePlan.evaluate):
        green    the cell is as planned
        red      missing: no bee, or (Exact Positions) not the planned bee
        grey     the slot is not unlocked yet
        plain    a bee that the plan does not mention
    The selected cell has a white edge. Pressing a cell calls OnSelect(x, y).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local HivePlan = require("Game/HivePlan")

local HiveGrid = {}

local CELL_HEIGHT = 26
local GAP = 3
local TEXT_SIZE = 11

local COLORS = {
    match = Color3.fromRGB(46, 125, 50),
    missing = Color3.fromRGB(170, 45, 45),
    locked = Color3.fromRGB(54, 54, 58),
    surplus = Color3.fromRGB(150, 110, 40),
}
local SELECT_COLOR = Color3.fromRGB(255, 255, 255)

function HiveGrid.new(section, options)
    options = options or {}
    local grid = { Buttons = {}, Selected = nil }
    local rows, columns = HivePlan.ROWS, HivePlan.COLUMNS

    local frame = Create("Frame", {
        Name = "HiveGrid",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -Theme.Sizes.SliderInset, 0, rows * (CELL_HEIGHT + GAP)),
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, {
        Create("UIGridLayout", {
            CellSize = UDim2.new(1 / columns, -GAP, 0, CELL_HEIGHT),
            CellPadding = UDim2.fromOffset(GAP, GAP),
            SortOrder = Enum.SortOrder.LayoutOrder,
            FillDirection = Enum.FillDirection.Horizontal,
        }),
    })
    grid.Frame = frame

    local maid = section.Window.Maid
    for y = 1, rows do
        for x = 1, columns do
            local key = HivePlan.key(x, y)
            local button = Create("TextButton", {
                Name = "Cell_" .. key,
                BackgroundColor3 = COLORS.locked,
                Font = Theme.Fonts.Bold,
                Text = "",
                TextColor3 = Theme.Colors.Text,
                TextSize = TEXT_SIZE,
                TextTruncate = Enum.TextTruncate.AtEnd,
                AutoButtonColor = false,
                LayoutOrder = (y - 1) * columns + x,
                Parent = frame,
            }, { Create.corner(Theme.Sizes.Corner) })
            local stroke = Create.stroke(SELECT_COLOR, 2)
            stroke.Enabled = false
            stroke.Parent = button
            maid:Give(button.MouseButton1Click:Connect(function()
                if options.OnSelect then
                    options.OnSelect(x, y)
                end
            end))
            grid.Buttons[key] = { Button = button, Stroke = stroke }
        end
    end

    -- cells: Game/Hive.cells(); status: HivePlan.evaluate(...).status; selectedKey: "x,y" or nil
    function grid:Update(cells, status, selectedKey)
        local byKey = {}
        for _, cell in ipairs(cells) do
            if cell.x and cell.y then
                byKey[HivePlan.key(cell.x, cell.y)] = cell
            end
        end
        for key, entry in pairs(grid.Buttons) do
            local cell = byKey[key]
            local state = status[key] or "locked"
            local text
            if not cell or cell.locked then
                text = "-"
            elseif HivePlan.isEmptyType(cell.type) then
                text = "empty"
            else
                text = HivePlan.shortName(cell.type, 6) .. (cell.gifted and "*" or "")
            end
            entry.Button.Text = text
            entry.Button.BackgroundColor3 = COLORS[state] or Theme.Colors.Control
            entry.Stroke.Enabled = key == selectedKey
        end
    end

    return grid
end

return HiveGrid
