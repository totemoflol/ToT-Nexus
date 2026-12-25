--[[
    Game/Hive.lua
    The player's hive: ownership, cells and the hive balloon.

    * Owned hive: workspace.Honeycombs child whose Owner.Value is the local
      player (same lookup as the Atlas Hive Monitor in this repository).
    * Cells: hive.Cells children with CellX/CellY/CellType values and a
      CellLocked BoolValue (unlocked cells have CellLocked.Value == false).
    * Hive balloon: workspace.Balloons.HiveBalloons child whose BalloonRoot X
      matches SpawnPos (port of Atlas atlasReadHiveBalloonHoneyAmount).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local GameModules = require("Game/GameModules")
local Player = require("Game/Player")

local Hive = {}

-- Reading every cell costs about 300 lookups and many features ask, so an answer is
-- used again for this long (loops that wait for a hatched bee look every 0.2 s).
local CELLS_TTL = 0.25

local ownedHive = nil -- the last answer: looked at first

local function ownedBy(hive, player)
    local owner = hive:FindFirstChild("Owner")
    return owner ~= nil and owner.Value == player
end

function Hive.owned()
    local localPlayer = Player.get()
    if ownedHive and ownedHive.Parent and ownedBy(ownedHive, localPlayer) then
        return ownedHive
    end
    ownedHive = nil
    local honeycombs = workspace:FindFirstChild("Honeycombs")
    if not honeycombs then
        return nil
    end
    for _, hive in ipairs(honeycombs:GetChildren()) do
        if ownedBy(hive, localPlayer) then
            ownedHive = hive
            return hive
        end
    end
    return nil
end

-- First hive without an owner.
function Hive.firstFree()
    local honeycombs = workspace:FindFirstChild("Honeycombs")
    if not honeycombs then
        return nil
    end
    for _, hive in ipairs(honeycombs:GetChildren()) do
        local owner = hive:FindFirstChild("Owner")
        if owner and owner.Value == nil then
            return hive
        end
    end
    return nil
end

-- Position to stand on to interact with `hive`.
function Hive.platformPosition(hive)
    local platform = hive and hive:FindFirstChild("Platform")
    if platform and platform:IsA("ObjectValue") then
        platform = platform.Value
    end
    if platform and platform:IsA("BasePart") then
        return platform.Position + Vector3.new(0, 3, 0)
    end
    local spawnPos = hive and hive:FindFirstChild("SpawnPos")
    if spawnPos and typeof(spawnPos.Value) == "CFrame" then
        return spawnPos.Value.Position
    end
    return nil
end

local function readValue(cell, name)
    local value = cell:FindFirstChild(name)
    return value and value.Value
end

-- Returns { instance, x, y, type, locked, gifted } for a cell.
function Hive.describeCell(cell)
    local x = readValue(cell, "CellX")
    local y = readValue(cell, "CellY")
    if not (x and y) then
        -- Fallback: names like "C3,5".
        local nameX, nameY = string.match(cell.Name, "(%d+)%D+(%d+)")
        x, y = tonumber(nameX), tonumber(nameY)
    end
    local cellType = readValue(cell, "CellType")
    local locked = readValue(cell, "CellLocked")
    local gifted = cell:FindFirstChild("GiftedCell")
    local isGifted = false
    if gifted then
        isGifted = not gifted:IsA("BoolValue") or gifted.Value == true
    end
    return {
        instance = cell,
        x = x,
        y = y,
        type = cellType ~= nil and tostring(cellType) or "",
        locked = locked == true,
        gifted = isGifted,
    }
end

local lastCells, cellsAt = nil, -math.huge

-- Every cell of the own hive (describeCell). Shared by everyone who asks: read it, never change it.
function Hive.cells()
    if lastCells and os.clock() - cellsAt < CELLS_TTL then
        return lastCells
    end
    local cells = {}
    local hive = Hive.owned()
    local cellsFolder = hive and hive:FindFirstChild("Cells")
    for _, cell in ipairs(cellsFolder and cellsFolder:GetChildren() or {}) do
        table.insert(cells, Hive.describeCell(cell))
    end
    lastCells, cellsAt = cells, os.clock()
    return cells
end

function Hive.cellAt(x, y)
    for _, cell in ipairs(Hive.cells()) do
        if cell.x == x and cell.y == y then
            return cell
        end
    end
    return nil
end

-- Number of unlocked cells (Hive Monitor count()).
function Hive.unlockedCount()
    local count = 0
    for _, cell in ipairs(Hive.cells()) do
        if not cell.locked then
            count += 1
        end
    end
    return count
end

local function isEmptyType(cellType)
    return cellType == "" or cellType == "Empty" or cellType == "None"
end
Hive.isEmptyType = isEmptyType

function Hive.emptyCells()
    local empty = {}
    for _, cell in ipairs(Hive.cells()) do
        if not cell.locked and isEmptyType(cell.type) then
            table.insert(empty, cell)
        end
    end
    table.sort(empty, function(a, b)
        if a.y == b.y then
            return (a.x or 0) < (b.x or 0)
        end
        return (a.y or 0) < (b.y or 0)
    end)
    return empty
end

-- Number of bees in the hive (unlocked, non-empty cells). Fields and
-- gates in Bee Swarm unlock at 5/10/15/25/35 bees.
function Hive.beeCount()
    local count = 0
    for _, cell in ipairs(Hive.cells()) do
        if not cell.locked and not isEmptyType(cell.type) then
            count += 1
        end
    end
    return count
end

-- Bees by the player's stats, which are there before the hive is claimed; nil when they cannot be read.
function Hive.knownBees()
    local stats = GameModules.stats()
    if not stats then
        return nil
    end
    local count = 0
    for _, column in pairs(type(stats.Honeycomb) == "table" and stats.Honeycomb or {}) do
        for _, bee in pairs(type(column) == "table" and column or {}) do
            count += type(bee) == "table" and bee.Type ~= nil and 1 or 0
        end
    end
    return count
end

--[[
    True once the own hive shows all bees it holds. To be asked before anything is put into a cell: a hive
    nobody owns has 50 cells that are open and "Empty" (seen in the game), and the own one is such a hive until
    its bees arrive after it was claimed. An egg for an empty cell would go onto a bee.
]]
function Hive.ready()
    if not Hive.owned() then
        return false
    end
    local known = Hive.knownBees()
    return known ~= nil and Hive.beeCount() >= known
end

-- Pollen stored in the player's hive balloon (0 when there is none).
function Hive.balloonPollen()
    local balloons = workspace:FindFirstChild("Balloons")
    local hiveBalloons = balloons and balloons:FindFirstChild("HiveBalloons")
    local spawnPosition = Player.hivePosition()
    if not hiveBalloons or not spawnPosition then
        return 0
    end
    for _, balloon in ipairs(hiveBalloons:GetChildren()) do
        local root = balloon:FindFirstChild("BalloonRoot")
        if root and math.abs(root.Position.X - spawnPosition.X) < 0.5 then
            local ok, amount = pcall(function()
                local text = balloon.BalloonBody.GuiAttach.Gui.Bar.TextLabel.Text
                return tonumber((string.gsub(text, ",", ""))) or 0
            end)
            return ok and amount or 0
        end
    end
    return 0
end

-- The Bubble Bloat buff's tile in the buff bar (PlayerGui.ScreenGui.TileGrid, one IconTile per
-- buff; the picture of the buff is in Icon.Image and the Bar frame's height is the fill).
-- Returns the bar's fill 0..1, or 0 when the buff is not active. The buff is "x6" when the fill
-- is above 0.8 (Atlas handler 119 uses the same test). Icon: rbxassetid://5144723635.
local BUBBLE_BLOAT_ICON = "5144723635"

-- The buff tile whose picture has asset id `iconId`, or nil when no such buff is running.
function Hive.buffTile(iconId)
    local gui = Player.get():FindFirstChild("PlayerGui")
    local screen = gui and gui:FindFirstChild("ScreenGui")
    local grid = screen and screen:FindFirstChild("TileGrid")
    if not grid then
        return nil
    end
    for _, tile in ipairs(grid:GetChildren()) do
        local icon = tile:FindFirstChild("Icon", true)
        if icon and string.find(tostring(icon.Image), iconId, 1, true) then
            return tile
        end
    end
    return nil
end

-- The fill (0..1) of the buff tile whose picture has asset id `iconId`, or nil when no such buff is running.
function Hive.buffFill(iconId)
    local tile = Hive.buffTile(iconId)
    if not tile then
        return nil
    end
    local bar = tile:FindFirstChild("Bar", true)
    return bar and bar.Size.Y.Scale or 1
end

function Hive.bubbleBloatFill()
    return Hive.buffFill(BUBBLE_BLOAT_ICON) or 0
end

return Hive
