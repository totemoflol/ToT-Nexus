--[[
    Features/Farming/Sprinklers.lua
    Places sprinklers in the farmed field.

    The sprinkler is detected from the game, not chosen in a dropdown: the
    player's stats (ClientStatCache) hold EquippedSprinkler, the same value
    Atlas reads (its sprinkler handler, u1:Cache("EquippedSprinkler")).

    Layout [Atlas handler 291], offsets in studs from the field centre:
      Basic Sprinkler / The Supreme Saturator  one, in the centre; Sprinkler
                                               Position Top / Bottom moves it
                                               a quarter of the field along Z
      Silver Soakers     (-12, -12) and (12, 12)
      Golden Gushers     (12, -12), (-16, -12) and (0, 12)
      Diamond Drenchers  (-16, 0), (16, 0), (0, 16) and (0, -16)
    so every sprinkler of a multi-sprinkler set sits within 16 studs of the
    middle.

    Each sprinkler: stand on the spot, jump, use "Sprinkler Builder"
    (PlayerActivesCommand), then check workspace.Gadgets for a model named
    after the sprinkler with a "Base" part near the spot (Atlas checks the
    same Name + Base). The result is logged as [Sprinkler OK] / [Sprinkler
    FAIL].
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Pace = require("Core/Pace")
local Fields = require("Game/Fields")
local GameModules = require("Game/GameModules")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")
local Input = require("Game/Input")

local Sprinklers = {}

-- [Atlas handler 291] studs from the field centre (world X, Z).
local LAYOUTS = {
    ["Basic Sprinkler"] = { { 0, 0 } },
    ["The Supreme Saturator"] = { { 0, 0 } },
    ["Silver Soakers"] = { { -12, -12 }, { 12, 12 } },
    ["Golden Gushers"] = { { 12, -12 }, { -16, -12 }, { 0, 12 } },
    ["Diamond Drenchers"] = { { -16, 0 }, { 16, 0 }, { 0, 16 }, { 0, -16 } },
}

local REPLACE_AFTER = 20 * 60 -- re-place in the same field after 20 minutes
local RETRY_AFTER = 60 -- ... or after a minute when none was seen to appear
local PLACED_RADIUS = 8 -- studs: a gadget this close to the spot counts as placed
local CONFIRM_SECONDS = 2 -- how long to wait for the gadget to appear

local lastField = nil
local lastSprinkler = nil
local lastPlaced = 0
local warnedNone = false

-- The equipped sprinkler's name from the game, or nil when none is equipped
-- or the stats cannot be read.
function Sprinklers.equipped()
    local stats = GameModules.stats()
    local name = stats and stats.EquippedSprinkler
    if type(name) ~= "string" or name == "" or name == "None" then
        return nil
    end
    return name
end

-- World positions for `sprinkler` in `field`.
function Sprinklers.layout(field, sprinkler)
    local center = Fields.center(field)
    local size = Fields.size(field)
    if not center or not size then
        return {}
    end
    local offsets = LAYOUTS[sprinkler] or LAYOUTS["Basic Sprinkler"]
    local shiftZ = 0
    if #offsets == 1 then
        -- [Atlas] autofarm.sprinklerpos: Top = -Z/4, Bottom = +Z/4
        local position = Config.get("autofarm.sprinklerpos")
        if position == "Top" then
            shiftZ = -size.Z / 4
        elseif position == "Bottom" then
            shiftZ = size.Z / 4
        end
    end
    local points = {}
    for _, offset in ipairs(offsets) do
        table.insert(points, Vector3.new(center.X + offset[1], center.Y + 3, center.Z + offset[2] + shiftZ))
    end
    return points
end

local function gadgetNear(sprinkler, point)
    local gadgets = workspace:FindFirstChild("Gadgets")
    if not gadgets then
        return false
    end
    for _, gadget in ipairs(gadgets:GetChildren()) do
        if gadget.Name == sprinkler then
            local base = gadget:FindFirstChild("Base")
            if base and base:IsA("BasePart") then
                local offset = base.Position - point
                if Vector3.new(offset.X, 0, offset.Z).Magnitude <= PLACED_RADIUS then
                    return true
                end
            end
        end
    end
    return false
end

local function waitForGadget(sprinkler, point)
    local deadline = Pace.clock() + CONFIRM_SECONDS
    repeat
        if gadgetNear(sprinkler, point) then
            return true
        end
        task.wait(0.2)
    until Pace.clock() > deadline
    return false
end

function Sprinklers.needsPlacement(field)
    local sprinkler = Sprinklers.equipped()
    if not sprinkler then
        if not warnedNone then
            warnedNone = true
            Logger.warn("[Sprinkler FAIL] no sprinkler equipped (EquippedSprinkler is None); equip one in the game")
        end
        return false
    end
    warnedNone = false
    return field ~= lastField or sprinkler ~= lastSprinkler or os.clock() - lastPlaced > REPLACE_AFTER
end

function Sprinklers.reset()
    lastField = nil
end

function Sprinklers.place(field, shouldContinue)
    local sprinkler = Sprinklers.equipped()
    if not sprinkler then
        return false
    end

    local points = Sprinklers.layout(field, sprinkler)
    local placed = 0
    for index, point in ipairs(points) do
        if shouldContinue and not shouldContinue() then
            return false
        end
        Movement.to(point, { mode = "Walk", tolerance = 2, timeout = 5, fallbackTween = true, shouldContinue = shouldContinue })
        Input.jump()
        task.wait(0.35)
        local ok, err = Remotes.useItem("Sprinkler Builder")
        if not ok then
            Logger.warn(("[Sprinkler FAIL] %s %d/%d in %s: %s"):format(sprinkler, index, #points, field, tostring(err)))
            return false
        end
        if waitForGadget(sprinkler, point) then
            placed += 1
        end
        task.wait(0.4)
    end

    lastField = field
    lastSprinkler = sprinkler
    lastPlaced = os.clock() - (placed > 0 and 0 or REPLACE_AFTER - RETRY_AFTER)
    if placed == #points then
        Logger.success(("[Sprinkler OK] placed %d %s in %s"):format(placed, sprinkler, field))
    else
        Logger.warn(("[Sprinkler FAIL] %s: %d of %d seen in %s (cooldown, or not enough sprinklers)"):format(sprinkler, placed, #points, field))
    end
    return placed > 0
end

return Sprinklers
