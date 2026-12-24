--[[
    Game/HiveCells.lua
    Real honeycomb cells in the player's hive for bees that are only planned. An empty slot has no such cell
    in the game, so one is copied from any hive on the server (rim, plate, sign), dressed for the bee
    (Game/BeeLook) and set into the slot. A bee that is there already is not drawn meanwhile: its sign, its
    level and a gifted star stick out before the planned plate. Only this screen has it that way.

        local cells = HiveCells.new(wall)               -- wall: HiveSpace.read(); nil when no hive has a bee yet
        cells:Show("3,4", "PreciseBee", cell, false)    -- cell: the slot's own (Hive.cells().instance);
                                                        -- true as fourth: faint. Returns true: it stands there
        cells:Show("3,4", nil)                          -- away, the slot's own cell is back
        cells:Destroy()
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local BeeLook = require("Game/BeeLook")

local HiveCells = {}
HiveCells.__index = HiveCells

HiveCells.FRONT = 2.25 -- studs from a bee's place to just before such a cell

local FORWARD = 0.5 -- studs before the hive's own cells: a planned one stands out a little
local FAINT = 0.5 -- transparency in a slot that is not unlocked
local PARTS = { "Cell", "Backplate", "Faceplate" }

local pattern = nil -- { { part, offset to the bee's place }, ... }
local covered = {} -- a hive's own cell -> { Count = planned cells before it, Before = { [object] = value } }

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

-- Takes everything in the slot's own cell off this screen. Asked again and again: the game dresses a cell anew
-- when its bee changes.
local function hide(cell)
    local before = covered[cell].Before
    for _, object in ipairs(cell:GetDescendants()) do
        if before[object] == nil then
            if object:IsA("BasePart") or object:IsA("Decal") then
                before[object] = object.LocalTransparencyModifier
                object.LocalTransparencyModifier = 1
            elseif object:IsA("LayerCollector") then -- the level
                before[object] = object.Enabled
                object.Enabled = false
            end
        end
    end
end

local function cover(cell)
    local entry = covered[cell] or { Count = 0, Before = {} }
    covered[cell] = entry
    entry.Count += 1 -- the editor and the preview may both stand there for a moment
    hide(cell)
end

local function uncover(cell)
    local entry = covered[cell]
    entry.Count -= 1
    if entry.Count > 0 then
        return
    end
    covered[cell] = nil
    for object, value in pairs(entry.Before) do
        if object:IsA("LayerCollector") then
            object.Enabled = value
        else
            object.LocalTransparencyModifier = value
        end
    end
end

function HiveCells.new(wall)
    if not readPattern() then
        return nil
    end
    local self = setmetatable({ Normal = wall.normal, Shown = {} }, HiveCells)
    self.Folder = Instance.new("Folder")
    self.Folder.Name = "HivePlanCells"
    self.Folder.Parent = workspace.CurrentCamera -- only on this screen, and no obstacle for the route planner
    return self
end

local function build(self, key, cell, look)
    local place = cell:FindFirstChild("BeeCFrame")
    if not place then
        return nil
    end
    local model = Instance.new("Model")
    model.Name = key
    local shown = { Model = model, Real = cell }
    for index, entry in ipairs(pattern) do
        local part = entry[1]:Clone()
        part.CFrame = place.Value * entry[2] + self.Normal * FORWARD
        part.Parent = model
        shown[PARTS[index]] = part
    end
    shown.Backplate.Color = look.Plate
    shown.Decal = shown.Faceplate:FindFirstChildOfClass("Decal")
    shown.Decal.Texture, shown.Decal.Color3 = look.Symbol, look.Tint
    model.Parent = self.Folder
    return shown
end

function HiveCells:Show(key, beeType, cell, faint)
    local shown = self.Shown[key]
    if shown and (shown.Bee ~= beeType or shown.Real ~= cell) then
        shown.Model:Destroy()
        uncover(shown.Real)
        shown, self.Shown[key] = nil, nil
    end
    if not (beeType and cell) then
        return false
    end
    if shown then
        hide(cell)
    else
        local look = BeeLook.of(beeType)
        shown = look and build(self, key, cell, look)
        if not shown then
            return false
        end
        shown.Bee = beeType
        self.Shown[key] = shown
        cover(cell)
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
