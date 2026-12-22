--[[
    Features/Farming/Stand.lua
    Farming > Stand and Face: instead of walking the pattern, Autofarm stands on one spot of the
    field and keeps facing one way, so a collector that hits in front of it (Tide Popper, Dark
    Scythe, Super-Scooper ...) keeps hitting the same flowers. Autofarm fetches tokens around the
    spot (Get Nearby / Get All / Ignore) and comes back to it.

    Where it stands, in this order:
      1. the spot saved for the field and the collector held ("Save Spot Here"),
      2. the spot last saved for the field with any collector,
      3. automatic: the field centre; a collector that hits in front stands a little behind the
         centre (as far as it reaches), facing along the field's long side.
    Facing: the dropdown's compass direction, else the saved one, else the automatic one. A Face
    Settings target (balloons, bubbles, blooms, fires) still comes first.

    The collector's name and shape are read by a loop of their own, never from a UI thread
    (requiring a game module can lower that thread's rights).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Fields = require("Game/Fields")
local Player = require("Game/Player")
local GameModules = require("Game/GameModules")
local Face = require("Features/Farming/Face")
local FarmState = require("Features/Farming/FarmState")

local Stand = {}

Stand.Facings = { "Auto", "North", "South", "East", "West" }
Stand.TokenModes = { "Get Nearby", "Get All", "Ignore" }

local EDGE = 4 -- studs the automatic spot keeps from the field's edge
local CAMERA_DOWN = 20 -- (shift lock) how far below its own height the camera looks, 30 studs out

local held = { name = nil, back = 0 } -- the collector held and how far in front it reaches

-- How far behind the field centre to stand so the hit lands around the centre: 0 for a
-- collector that hits all around. The game's stamp names give the shape: "Line5" is five
-- flowers (4 studs apart) from the one stood on forward, "Lance" (Tide Popper) sends waves
-- a long way, and LookDirProjection (Dark Scythe, Gummyballer) aims that many studs ahead.
local function reachBack(info)
    if type(info) ~= "table" then
        return 0
    end
    if tonumber(info.LookDirProjection) then
        return tonumber(info.LookDirProjection)
    end
    local stamp = tostring(info.Stamp or "")
    if stamp == "Lance" then
        return 24
    elseif stamp == "Bow Rake" then
        return 8
    elseif stamp == "PointOffset1" then
        return 2
    end
    local length = tonumber(string.match(stamp, "^Line(%d+)$"))
    if length then
        -- measured: a Line5 takes the flower stood on and the four in front (0-16 studs)
        return (length - 1) * 2 -- the middle of the line lands on the centre
    end
    return 0 -- Circle, Square, Ring, Petal, Point: around the character
end

-- Reads the collector held. Only from a loop of its own (see the header).
function Stand.refresh()
    local stats = GameModules.stats()
    local name = stats and stats.EquippedCollector
    if type(name) ~= "string" or name == held.name then
        return
    end
    local collectors = GameModules.get("Collectors")
    local get = collectors and collectors.Get
    local ok, info = false, nil
    if type(get) == "function" then
        ok, info = pcall(get, name)
    end
    held = { name = name, back = ok and reachBack(info) or 0 }
end

local function spotKey(field, collector)
    return field .. "|" .. (collector or "")
end

local function spots()
    local all = Config.get("autofarm.standspots")
    return type(all) == "table" and all or {}
end

local function savedSpot(field, collector)
    local all = spots()
    local spot = all[spotKey(field, collector)] or all[field]
    if type(spot) == "table" and tonumber(spot.x) and tonumber(spot.z) then
        return spot
    end
    return nil
end

local function round(value)
    return math.floor(value * 100 + 0.5) / 100
end

-- Remembers where the character stands and which way it faces, for the field it is in.
function Stand.save()
    local root = Player.root()
    if not root then
        return false, "No character"
    end
    local field = Fields.at(root.Position)
    if not field then
        return false, "Stand inside a field first"
    end
    local look = root.CFrame.LookVector
    local x, z = look.X, look.Z
    local length = math.sqrt(x * x + z * z)
    if length < 0.1 then
        x, z, length = 0, -1, 1
    end
    local spot = {
        x = round(root.Position.X), y = round(root.Position.Y), z = round(root.Position.Z),
        fx = round(x / length), fz = round(z / length),
    }
    local all = Util.deepCopy(spots())
    all[spotKey(field, held.name)] = spot
    all[field] = spot -- the fallback for other collectors
    Config.set("autofarm.standspots", all)
    return true, field .. (held.name and (", " .. held.name) or "")
end

-- Forgets the spot of the field the character is in, for the collector held.
function Stand.forget()
    local root = Player.root()
    local field = root and Fields.at(root.Position)
    if not field then
        return false, "Stand inside the field to forget its spot"
    end
    local all = Util.deepCopy(spots())
    all[spotKey(field, held.name)] = nil
    all[field] = nil
    for key, spot in pairs(all) do
        if string.sub(key, 1, #field + 1) == field .. "|" then
            all[field] = spot
            break
        end
    end
    Config.set("autofarm.standspots", all)
    return true, field
end

-- { position, facing (flat unit vector), source } for farming `field`, or nil.
function Stand.plan(field)
    local zone = Fields.zone(field)
    if not zone then
        return nil
    end
    local chosen = Face.directionVector(Config.get("autofarm.standfacing"))
    local saved = savedSpot(field, held.name)
    if saved then
        local facing = chosen
        if not facing then
            local flat = Vector3.new(tonumber(saved.fx) or 0, 0, tonumber(saved.fz) or -1)
            facing = flat.Magnitude > 0.1 and flat.Unit or Vector3.new(0, 0, -1)
        end
        return {
            position = Vector3.new(saved.x, tonumber(saved.y) or zone.Position.Y + 3, saved.z),
            facing = facing,
            source = "saved spot",
        }
    end

    local size = zone.Size
    local facing = chosen
    if not facing then
        local axis = size.X >= size.Z and zone.CFrame.RightVector or zone.CFrame.LookVector
        facing = Vector3.new(axis.X, 0, axis.Z).Unit
    end
    -- how far behind the centre the spot can be and stay inside the field
    local along = zone.CFrame:VectorToObjectSpace(facing)
    local room = math.huge
    if math.abs(along.X) > 0.01 then
        room = math.min(room, (size.X / 2) / math.abs(along.X))
    end
    if math.abs(along.Z) > 0.01 then
        room = math.min(room, (size.Z / 2) / math.abs(along.Z))
    end
    local back = math.clamp(held.back, 0, math.max(room - EDGE, 0))
    local position = zone.Position - facing * back
    return {
        position = Vector3.new(position.X, zone.Position.Y + 3, position.Z),
        facing = facing,
        source = "automatic spot",
    }
end

-- Turns the character (with shift lock on: the camera) to `facing`. A Face Settings target wins.
function Stand.face(facing)
    local root = Player.root()
    if not root or FarmState.faceTarget then
        return
    end
    if Face.shiftLocked() then
        local camera = workspace.CurrentCamera
        local from = camera.CFrame.Position
        camera.CFrame = CFrame.lookAt(from, from + facing * 30 - Vector3.new(0, CAMERA_DOWN, 0))
        return
    end
    local humanoid = Player.humanoid()
    if humanoid then
        humanoid.AutoRotate = false
    end
    local look = root.CFrame.LookVector
    local flat = math.sqrt(look.X * look.X + look.Z * look.Z)
    if flat < 0.1 or look.X * facing.X + look.Z * facing.Z < 0.999 * flat then
        root.CFrame = CFrame.lookAt(root.Position, root.Position + facing)
    end
end

-- Gives turning back to the game (walking, fighting).
function Stand.release()
    local humanoid = Player.humanoid()
    if humanoid then
        humanoid.AutoRotate = true
    end
end

-- One line for the tab: the collector, its shape, and the spot of the field stood in.
function Stand.describe()
    local name = held.name or "Collector not read yet"
    local shape = held.name and (held.back > 0 and " (hits in front)" or " (hits around)") or ""
    local root = Player.root()
    local field = root and Fields.at(root.Position)
    if not field then
        return name .. shape .. ". Stand in a field to save a spot"
    end
    local spot = savedSpot(field, held.name) and "your saved spot" or "automatic spot"
    return name .. shape .. ". " .. field .. ": " .. spot
end

function Stand.init()
    TaskManager:Loop("stand.collector", 2, function()
        Stand.refresh()
    end)
end

return Stand
