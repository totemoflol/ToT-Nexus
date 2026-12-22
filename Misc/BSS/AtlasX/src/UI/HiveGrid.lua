--[[
    UI/HiveGrid.lua
    The hive as a grid for the Hive tab, laid out like the real hive: row 1 at the BOTTOM, columns 2
    and 4 half a cell higher. One button per cell, showing the bee in it (or the bee planned for it).

        local grid = HiveGrid.new(section, { OnSelect = function(x, y) end })
        grid:Update(cells, status, planCells, edits)
        grid:Pick("Cell 3,4", choices, function(value) end)   -- choices: { { text, value }, ... }

    Colours (HivePlan.cellView):
        yellow   the player's change, not in the hive yet (the planned bee is named)
        red      missing: an empty cell, or a bee of the loaded plan that is not there yet
        green    as planned
        grey     the slot is not unlocked yet (a planned bee is named, dimmed)
        plain    a bee the plan does not mention
    Pressing a cell calls OnSelect(x, y). Pick lays a list of choices over the grid and calls back
    with the value of the one pressed; the X closes it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local HivePlan = require("Game/HivePlan")

local HiveGrid = {}

local CELL_HEIGHT = 22
local GAP = 2
local TEXT_SIZE = 11
local PICKER_COLUMNS = 3

local COLORS = {
    done = Color3.fromRGB(46, 125, 50),
    changed = Color3.fromRGB(235, 196, 46),
    missing = Color3.fromRGB(170, 45, 45),
    locked = Color3.fromRGB(54, 54, 58),
}
local CHANGED_TEXT = Color3.fromRGB(35, 28, 0) -- dark on yellow

function HiveGrid.new(section, options)
    options = options or {}
    local grid = { Buttons = {} }
    local rows, columns = HivePlan.ROWS, HivePlan.COLUMNS
    local step = CELL_HEIGHT + GAP
    local half = math.floor(step / 2)
    local maid = section.Window.Maid

    local frame = Create("Frame", {
        Name = "HiveGrid",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -Theme.Sizes.SliderInset, 0, rows * step + half),
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    grid.Frame = frame

    for y = 1, rows do
        for x = 1, columns do
            local key = HivePlan.key(x, y)
            local button = Create("TextButton", {
                Name = "Cell_" .. key,
                BackgroundColor3 = COLORS.locked,
                Position = UDim2.new((x - 1) / columns, 0, 0, (rows - y) * step + (x % 2 == 1 and half or 0)),
                Size = UDim2.new(1 / columns, -GAP, 0, CELL_HEIGHT),
                Font = Theme.Fonts.Bold,
                Text = "",
                TextColor3 = Theme.Colors.Text,
                TextSize = TEXT_SIZE,
                TextTruncate = Enum.TextTruncate.AtEnd,
                AutoButtonColor = false,
                Parent = frame,
            }, { Create.corner(Theme.Sizes.Corner) })
            maid:Give(button.MouseButton1Click:Connect(function()
                if options.OnSelect then
                    options.OnSelect(x, y)
                end
            end))
            grid.Buttons[key] = button
        end
    end

    -- cells: Game/Hive.cells(); status: HivePlan.evaluate(...).status; planCells and edits by "x,y"
    function grid:Update(cells, status, planCells, edits)
        local byKey = {}
        for _, cell in ipairs(cells) do
            if cell.x and cell.y then
                byKey[HivePlan.key(cell.x, cell.y)] = cell
            end
        end
        for key, button in pairs(grid.Buttons) do
            local cell = byKey[key]
            local state, beeType = HivePlan.cellView(cell, status[key], planCells[key], edits[key])
            local text
            if beeType then
                local gifted = cell and cell.gifted and cell.type == beeType
                text = HivePlan.shortName(beeType, 6) .. (gifted and "*" or "")
            else
                text = state == "locked" and "-" or "empty"
            end
            button.Text = text
            button.BackgroundColor3 = COLORS[state] or Theme.Colors.Control
            button.TextColor3 = state == "changed" and CHANGED_TEXT or Theme.Colors.Text
            button.TextTransparency = (state == "locked" and beeType) and 0.45 or 0
        end
    end

    -- the picker lies over the grid (built on first use)
    local picker, pickerTitle, pickerList, onPick
    local function buildPicker(choices)
        picker = Create("TextButton", { -- a button, so that presses do not reach the cells under it
            Name = "Picker",
            Text = "",
            AutoButtonColor = false,
            BackgroundColor3 = Theme.Colors.Section,
            Size = UDim2.fromScale(1, 1),
            ZIndex = 5,
            Visible = false,
            Parent = frame,
        }, { Create.corner(Theme.Sizes.Corner) })
        pickerTitle = Create.text({
            Name = "Title",
            Font = Theme.Fonts.Bold,
            TextSize = Theme.Sizes.TextSize,
            TextColor3 = Theme.Colors.SubText,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(6, 0),
            Size = UDim2.new(1, -30, 0, 22),
            ZIndex = 6,
            Parent = picker,
        })
        local close = Create("TextButton", {
            Name = "Close",
            Text = "X",
            Font = Theme.Fonts.Bold,
            TextSize = Theme.Sizes.TextSize,
            TextColor3 = Theme.Colors.SubText,
            BackgroundColor3 = Theme.Colors.Control,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -3, 0, 2),
            Size = UDim2.fromOffset(20, 18),
            ZIndex = 6,
            Parent = picker,
        }, { Create.corner(Theme.Sizes.Corner) })
        maid:Give(close.MouseButton1Click:Connect(function()
            picker.Visible = false
        end))
        pickerList = Create("ScrollingFrame", {
            Name = "List",
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(3, 24),
            Size = UDim2.new(1, -6, 1, -27),
            CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollBarThickness = 3,
            ZIndex = 6,
            Parent = picker,
        }, {
            Create("UIGridLayout", {
                CellSize = UDim2.new(1 / PICKER_COLUMNS, -3, 0, 20),
                CellPadding = UDim2.fromOffset(2, 2),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }),
        })
        for index, choice in ipairs(choices) do
            local button = Create("TextButton", {
                Name = "Choice",
                Text = choice.text,
                Font = Theme.Fonts.Bold,
                TextSize = TEXT_SIZE,
                TextColor3 = Theme.Colors.SubText,
                TextTruncate = Enum.TextTruncate.AtEnd,
                BackgroundColor3 = Theme.Colors.Control,
                LayoutOrder = index,
                ZIndex = 7,
                Parent = pickerList,
            }, { Create.corner(Theme.Sizes.Corner) })
            maid:Give(button.MouseButton1Click:Connect(function()
                picker.Visible = false
                if onPick then
                    onPick(choice.value)
                end
            end))
        end
    end

    -- choices are the same on every call: the list is made once
    function grid:Pick(title, choices, callback)
        if not picker then
            buildPicker(choices)
        end
        pickerTitle.Text = title
        onPick = callback
        picker.Visible = true
    end

    return grid
end

return HiveGrid
