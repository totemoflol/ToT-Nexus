--[[
    Game/HiveCells.lua
    Real honeycomb cells in the player's hive for bees that are only planned. An empty slot holds nothing
    at all in the game, so a cell is copied from any hive on the server (rim, plate, sign), dressed for the
    bee (Game/BeeLook) and set into the slot, half a stud before a bee that is there already. Only this
    screen has them.

        local cells = HiveCells.new(wall)       -- wall: HiveSpace.read(); nil when no hive has a bee yet
        cells:Show("3,4", "PreciseBee", false)  -- true: it stands there; true as third: faint
        cells:Show("3,4", nil)                  -- away
        cells:Destroy()
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local BeeLook = require("Game/BeeLook")
local Hive = require("Game/Hive")
local HivePlan = require("Game/HivePlan")

local HiveCells = {}
HiveCells.__index = HiveCells

HiveCells.FRONT = 2.25 -- studs from a bee's place to just before such a cell

local FORWARD = 0.5 -- studs, to cover a bee's own cell and its gifted star
local FAINT = 0.5 -- transparency in a slot that is not unlocked
local PARTS = { "Cell", "Backplate", "Faceplate" }

local pattern = nil -- { { part, offset to the bee's place }, ... }
local covered = {} -- level sign of a bee's own cell -> how many cells stand before it

-- Finds a cell to copy and learns how the bees on this server look.
local function readPattern()
    local combs = workspace:FindFirstChild("Honeycombs")
    for _, hive in ipairs(combs and combs:GetChildren() or {}) do
        local folder = hive:FindFirstChild("Cells")
        for _, cell in ipairs(folder and folder:GetChildren() or {}) do
            local plate, face, place, kind = cell:FindFirstChild("Backplate"), cell:FindFirstChild("Faceplate"), cell:FindFirstChild("BeeCFrame"), cell:FindFirstChild("CellType")
            local sign = face and face:FindFirstChildOfClass("Decal")
            if plate and sign and place and kind and cell:FindFirstChild("Cell") then
                BeeLook.learn(kind.Value, { Plate = plate.Color, Symbol = sign.Texture, Tint = sign.Color3 })
                if not pattern then
                    pattern = {}
                    for _, name in ipairs(PARTS) do
                        local part = cell[name]:Clone()
                        for _, child in ipairs(part:GetChildren()) do
                            if not (name == "Faceplate" and child:IsA("Decal")) then
                                child:Destroy()
                            end
                        end
                        part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
                        table.insert(pattern, { part, place.Value:ToObjectSpace(part.CFrame) })
                    end
                end
            end
        end
    end
    return pattern
end

local function cover(sign, on)
    local count = (covered[sign] or 0) + (on and 1 or -1)
    covered[sign] = count > 0 and count or nil
    sign.Enabled = count <= 0
end

function HiveCells.new(wall)
    if not readPattern() then
        return nil
    end
    local self = setmetatable({ Normal = wall.normal, Shown = {}, Real = {} }, HiveCells)
    for _, cell in ipairs(Hive.cells()) do
        if cell.x and cell.y then
            self.Real[HivePlan.key(cell.x, cell.y)] = cell.instance
        end
    end
    self.Folder = Instance.new("Folder")
    self.Folder.Name = "HivePlanCells"
    self.Folder.Parent = workspace.CurrentCamera -- only on this screen, and no obstacle for the route planner
    return self
end

local function build(self, key, look)
    local real = self.Real[key]
    local place = real and real:FindFirstChild("BeeCFrame")
    if not place then
        return nil
    end
    local model = Instance.new("Model")
    model.Name = key
    local shown = { Model = model }
    for index, entry in ipairs(pattern) do
        local part = entry[1]:Clone()
        part.CFrame = place.Value * entry[2] + self.Normal * FORWARD
        part.Parent = model
        shown[PARTS[index]] = part
    end
    shown.Backplate.Color = look.Plate
    shown.Decal = shown.Faceplate:FindFirstChildOfClass("Decal")
    shown.Decal.Texture, shown.Decal.Color3 = look.Symbol, look.Tint
    local level = real:FindFirstChild("LevelPart")
    shown.Level = level and level:FindFirstChildOfClass("SurfaceGui") -- it lies before the plate: the old bee's
    if shown.Level then
        cover(shown.Level, true)
    end
    model.Parent = self.Folder
    return shown
end

function HiveCells:Show(key, beeType, faint)
    local shown = self.Shown[key]
    if shown and shown.Bee ~= beeType then
        shown.Model:Destroy()
        if shown.Level then
            cover(shown.Level, false)
        end
        shown, self.Shown[key] = nil, nil
    end
    if not beeType then
        return false
    end
    if not shown then
        local look = BeeLook.of(beeType)
        shown = look and build(self, key, look)
        if not shown then
            return false
        end
        shown.Bee = beeType
        self.Shown[key] = shown
    end
    if shown.Faint ~= faint then
        shown.Faint = faint
        local transparency = faint and FAINT or 0
        shown.Cell.Transparency, shown.Backplate.Transparency, shown.Decal.Transparency = transparency, transparency, transparency
    end
    return true
end

function HiveCells:Destroy()
    for key in pairs(self.Shown) do
        self:Show(key, nil)
    end
    self.Folder:Destroy()
end

return HiveCells
