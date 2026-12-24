--[[
    Game/HiveSpace.lua
    Where the player's hive stands in the world, as a flat wall seen from the front:

        local wall = HiveSpace.read()      -- nil without a hive
        wall.center                        -- its middle, just in front of the cells
        wall.normal, wall.right            -- towards whoever looks at it; to their right
        wall.width, wall.height            -- studs, the outer cells included
        wall.cells["3,4"]                  -- { x, y } 0-1 from the left and from the top (a cell's middle)
        wall.cellWidth, wall.cellHeight    -- studs

    From the BeeCFrame every cell has, locked ones too (seen in the game: columns 3.74 studs apart,
    rows 3.52, columns 2 and 4 half a cell higher; the front of the cells is 1.7 studs before it).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Hive = require("Game/Hive")
local HivePlan = require("Game/HivePlan")

local HiveSpace = {}

HiveSpace.FRONT = 1.75 -- studs from the bees' places to the front of the cells
local EDGE = 0.12 -- of a cell's size, left free between two cells

function HiveSpace.read()
    local hive = Hive.owned()
    local spawn = hive and hive:FindFirstChild("SpawnPos")
    local places, sum, count = {}, Vector3.zero, 0
    for _, cell in ipairs(hive and Hive.cells() or {}) do
        local place = cell.x and cell.y and cell.instance:FindFirstChild("BeeCFrame")
        if place then
            local position = place.Value.Position
            places[HivePlan.key(cell.x, cell.y)] = position
            sum += position
            count += 1
        end
    end
    local first, last, above = places["1,1"], places[HivePlan.key(HivePlan.COLUMNS, 1)], places["1,2"]
    if not (spawn and first and last and above) then
        return nil
    end
    local along = Vector3.new(last.X - first.X, 0, last.Z - first.Z)
    local cellWidth, cellHeight = along.Magnitude / (HivePlan.COLUMNS - 1), above.Y - first.Y
    if cellWidth < 0.5 or cellHeight < 0.5 then
        return nil
    end
    local middle = sum / count
    local normal = along.Unit:Cross(Vector3.yAxis)
    if normal:Dot(spawn.Value.Position - middle) < 0 then
        normal = -normal
    end
    local right = Vector3.yAxis:Cross(normal)

    local minX, maxX, minY, maxY = math.huge, -math.huge, math.huge, -math.huge
    local flat = {}
    for key, position in pairs(places) do
        local offset = position - middle
        local x, y = offset:Dot(right), offset.Y
        flat[key] = { x = x, y = y }
        minX, maxX = math.min(minX, x), math.max(maxX, x)
        minY, maxY = math.min(minY, y), math.max(maxY, y)
    end
    local width, height = maxX - minX + cellWidth, maxY - minY + cellHeight
    local wall = {
        normal = normal,
        right = right,
        width = width,
        height = height,
        cellWidth = cellWidth * (1 - EDGE),
        cellHeight = cellHeight * (1 - EDGE),
        center = middle + right * ((minX + maxX) / 2) + Vector3.yAxis * ((minY + maxY) / 2) + normal * HiveSpace.FRONT,
        cells = {},
    }
    for key, place in pairs(flat) do
        wall.cells[key] = {
            x = (place.x - minX + cellWidth / 2) / width,
            y = (maxY - place.y + cellHeight / 2) / height,
        }
    end
    return wall
end

return HiveSpace
