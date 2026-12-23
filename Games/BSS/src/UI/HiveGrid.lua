--[[
    UI/HiveGrid.lua
    The hive as a grid for the Hive tab, laid out like the real hive: row 1 at the BOTTOM, columns 2
    and 4 half a cell higher. One button per cell, showing the bee in it (or the bee planned for it).

        local grid = HiveGrid.new(section, { OnSelect = function(x, y) end })
        grid:Update(cells, status, planCells, edits)

    Colours (HivePlan.cellView):
        yellow   the player's change, not in the hive yet (the planned bee is named)
        red      missing: an empty cell, or a bee of the loaded plan that is not there yet
        green    as planned
        grey     the slot is not unlocked yet (a planned bee is named, dimmed)
        plain    a bee the plan does not mention
    Pressing a cell calls OnSelect(x, y).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local HivePlan = require("Game/HivePlan")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local HiveGrid = {}

local GAP = 3
local TEXT_SIZE = 11

-- Classic: solid colours. Modern: a tint of the same colour with a bright edge.
local COLORS = {
    done = Color3.fromRGB(46, 125, 50),
    changed = Color3.fromRGB(235, 196, 46),
    missing = Color3.fromRGB(170, 45, 45),
    locked = Color3.fromRGB(54, 54, 58),
}
local TINTS = { done = "Good", changed = "Caution", missing = "Bad" }
local CHANGED_TEXT = Color3.fromRGB(35, 28, 0) -- dark on yellow

-- Dresses a cell for its State ("done", "changed" ...; Theme.restyle after changing it).
local function dress(entry)
    local button, label = entry.Button, entry.Label
    Theme.style(button, function(_, style, colors)
        local state = entry.State
        local key = TINTS[state]
        if style == "Modern" then
            button.BackgroundColor3 = key and Theme.mix(colors.Section, colors[key], 0.3) or colors.Control
            button.BackgroundTransparency = state == "locked" and 0.75 or 0
            Style.paintEdge(button, style, key and colors[key] or colors.Text, key and 0.45 or 0.9)
            label.TextColor3 = colors.Text
        else
            button.BackgroundColor3 = COLORS[state] or colors.Control
            button.BackgroundTransparency = 0
            Style.paintEdge(button, style, colors.Text, 1)
            label.TextColor3 = state == "changed" and CHANGED_TEXT or colors.Text
        end
        label.TextTransparency = (state == "locked" or not entry.Bee) and 0.45 or 0
    end)
end

function HiveGrid.new(section, options)
    local grid = { Buttons = {} }
    local rows, columns = HivePlan.ROWS, HivePlan.COLUMNS

    local frame = Create("Frame", {
        Name = "HiveGrid",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    grid.Frame = frame

    for y = 1, rows do
        for x = 1, columns do
            local key = HivePlan.key(x, y)
            local button = Create("TextButton", {
                Name = "Cell_" .. key,
                BorderSizePixel = 0,
                Text = "",
                AutoButtonColor = false,
                Parent = frame,
            }, { Create.corner("Corner") })
            local label = Create.text({
                Name = "Bee",
                Font = Theme.Fonts.Bold,
                TextSize = TEXT_SIZE,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Position = UDim2.fromOffset(2, 0),
                Size = UDim2.new(1, -4, 1, 0),
                Parent = button,
            })
            button.MouseButton1Click:Connect(function()
                options.OnSelect(x, y)
            end)
            local entry = { Button = button, Label = label, X = x, Y = y, State = "locked" }
            dress(entry)
            grid.Buttons[key] = entry
        end
    end
    Theme.layout(frame, function(_, sizes, modern)
        local height = modern and 23 or 22
        local step = height + GAP
        local half = math.floor(step / 2)
        frame.Size = UDim2.new(1, -sizes.SliderInset, 0, rows * step + half - GAP)
        for _, cell in pairs(grid.Buttons) do
            cell.Button.Position = UDim2.new((cell.X - 1) / columns, (cell.X - 1) * GAP / columns, 0, (rows - cell.Y) * step + (cell.X % 2 == 1 and half or 0))
            cell.Button.Size = UDim2.new(1 / columns, -GAP * (columns - 1) / columns, 0, height)
        end
    end)

    -- cells: Game/Hive.cells(); status: HivePlan.evaluate(...).status; planCells and edits by "x,y"
    function grid:Update(cells, status, planCells, edits)
        local byKey = {}
        for _, cell in ipairs(cells) do
            if cell.x and cell.y then
                byKey[HivePlan.key(cell.x, cell.y)] = cell
            end
        end
        for key, entry in pairs(grid.Buttons) do
            local cell = byKey[key]
            local state, beeType = HivePlan.cellView(cell, status[key], planCells[key], edits[key])
            local text
            if beeType then
                local gifted = cell and cell.gifted and cell.type == beeType
                text = HivePlan.shortName(beeType, 7) .. (gifted and "*" or "")
            else
                text = state == "locked" and "-" or "empty"
            end
            if entry.State ~= state or entry.Label.Text ~= text then -- only what changed is drawn
                entry.State, entry.Bee = state, beeType
                entry.Label.Text = text
                Theme.restyle(entry.Button)
            end
        end
    end

    return grid
end

return HiveGrid
