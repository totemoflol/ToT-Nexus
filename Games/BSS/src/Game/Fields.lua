--[[
    Game/Fields.lua
    Flower field lookup. Fields are the parts in workspace.FlowerZones
    (Atlas "FlowerZones lookup"); each part's CFrame/Size is the field area.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")

local Fields = {}

-- Zones that exist in workspace.FlowerZones but cannot be farmed: the Ant Field
-- is only entered by playing the Ant Challenge (Toys["Ant Challenge"], an ant pass).
-- They are left out of every field list and never chosen for Autofarm.
Fields.NOT_FARMABLE = { ["Ant Field"] = true }

-- While the Ant Challenge is being played the character stands inside the Ant Field
-- and farming there is allowed (Features/Quests/AntChallenge.lua switches this).
local antPlayed = false

function Fields.allowAnt(on)
    antPlayed = on == true
end

function Fields.farmable(name)
    if type(name) ~= "string" then
        return false
    end
    if Fields.NOT_FARMABLE[name] and not (antPlayed and name == "Ant Field") then
        return false
    end
    return Fields.zone(name) ~= nil
end

function Fields.zone(name)
    local zones = workspace:FindFirstChild("FlowerZones")
    return zones and zones:FindFirstChild(name)
end

-- The farmable field names in the game, sorted; read again every NAMES_TTL seconds.
local NAMES_TTL = 5
local lastNames, namesAt = nil, -math.huge

local function present()
    if lastNames and os.clock() - namesAt < NAMES_TTL then
        return lastNames
    end
    local names = {}
    local zones = workspace:FindFirstChild("FlowerZones")
    for _, zone in ipairs(zones and zones:GetChildren() or {}) do
        if zone:IsA("BasePart") and not Fields.NOT_FARMABLE[zone.Name] then
            table.insert(names, zone.Name)
        end
    end
    table.sort(names)
    lastNames, namesAt = names, os.clock()
    return names
end

-- Field names present in the game (falls back to the static list).
function Fields.names()
    local names = present()
    return table.clone(#names > 0 and names or Data.Fields)
end

-- Same as names() with "None" first (optional field slots).
function Fields.namesWithNone()
    local names = Fields.names()
    table.insert(names, 1, "None")
    return names
end

function Fields.center(name)
    local zone = Fields.zone(name)
    return zone and zone.Position
end

function Fields.size(name)
    local zone = Fields.zone(name)
    return zone and zone.Size
end

-- Converts a field-relative offset (studs along the zone's X/Z axes) to a
-- world position on the field surface.
function Fields.toWorld(name, offsetX, offsetZ)
    local zone = Fields.zone(name)
    if not zone then
        return nil
    end
    local world = zone.CFrame * CFrame.new(offsetX, 0, offsetZ)
    return Vector3.new(world.Position.X, zone.Position.Y + 3, world.Position.Z)
end

-- True when `position` lies inside the field (X/Z only, with an optional margin).
function Fields.contains(name, position, margin)
    local zone = Fields.zone(name)
    if not zone or not position then
        return false
    end
    local localPoint = zone.CFrame:PointToObjectSpace(position)
    local halfX = zone.Size.X / 2 + (margin or 0)
    local halfZ = zone.Size.Z / 2 + (margin or 0)
    return math.abs(localPoint.X) <= halfX and math.abs(localPoint.Z) <= halfZ and math.abs(localPoint.Y) < 40
end

-- `position`, or the point nearest to it that is at most `margin` studs outside the field.
function Fields.clamp(name, position, margin)
    local zone = Fields.zone(name)
    if not zone then
        return position
    end
    local inside = zone.CFrame:PointToObjectSpace(position)
    local halfX, halfZ = zone.Size.X / 2 + margin, zone.Size.Z / 2 + margin
    if math.abs(inside.X) <= halfX and math.abs(inside.Z) <= halfZ then
        return position
    end
    return zone.CFrame * Vector3.new(math.clamp(inside.X, -halfX, halfX), inside.Y, math.clamp(inside.Z, -halfZ, halfZ))
end

-- Name of the field containing `position`, or nil.
function Fields.at(position)
    if not position then
        return nil
    end
    for _, name in ipairs(present()) do
        if Fields.contains(name, position) then
            return name
        end
    end
    return nil
end

-- Random point inside the field, `margin` studs from the edge.
function Fields.randomPoint(name, margin)
    local size = Fields.size(name)
    if not size then
        return nil
    end
    margin = margin or 4
    local halfX = math.max(size.X / 2 - margin, 1)
    local halfZ = math.max(size.Z / 2 - margin, 1)
    return Fields.toWorld(name, (math.random() * 2 - 1) * halfX, (math.random() * 2 - 1) * halfZ)
end

return Fields
