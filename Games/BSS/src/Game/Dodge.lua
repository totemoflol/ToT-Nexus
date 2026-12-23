--[[
    Game/Dodge.lua
    Where and how a fight with field mobs is held: the character flies to the middle of the field,
    stands still there and jumps every JUMP_EVERY seconds while the bees fight (owner: no running
    about). It walks only when it has been pushed off its spot.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Fields = require("Game/Fields")
local Input = require("Game/Input")
local Player = require("Game/Player")

local Dodge = {}

Dodge.NEAR = 26 -- a mob closer than this (flat) has been met
Dodge.CLEAR = 8 -- a spot this far from every mob can be landed on without ending up inside one
Dodge.CENTRE_RADIUS = 22 -- a fight in a field belongs this close to its middle: a mob despawns once the player leaves the field
Dodge.JUMP_EVERY = 2 -- seconds: jumping on every landing kept the mobs from coming close and the bees from fighting (owner)
local DIRECTIONS = 16
local LANDED = 16 -- this close to the middle at the start of a fight is the spot to stand on
local PUSHED = 7 -- studs off the spot before the character walks back to it...
local HOME = 2 -- ...until it is this close

local function length(x, z)
    return math.sqrt(x * x + z * z)
end

-- Flat distance from (px, pz) to the segment (ax, az)-(bx, bz).
local function toSegment(px, pz, ax, az, bx, bz)
    local abx, abz = bx - ax, bz - az
    local squared = abx * abx + abz * abz
    local t = squared > 0 and math.clamp(((px - ax) * abx + (pz - az) * abz) / squared, 0, 1) or 0
    return length(px - (ax + abx * t), pz - (az + abz * t))
end

-- True when a straight line from `from` to `to` passes within `radius` of a mob (on the ground plane).
function Dodge.crosses(from, to, positions, radius)
    for _, position in ipairs(positions) do
        if toSegment(position.X, position.Z, from.X, from.Z, to.X, to.Z) < radius then
            return true
        end
    end
    return false
end

-- The spot nearest the middle of `area` with no mob within CLEAR of it (x, z); when there is
-- none, the spot inside the area farthest from them.
function Dodge.safeSpot(area, positions)
    local bestX, bestZ, bestRoom = area.x, area.z, -1
    for radius = 0, 60, 6 do
        local ringX, ringZ, ringRoom
        for index = 0, DIRECTIONS - 1 do
            local angle = index / DIRECTIONS * 2 * math.pi
            local x, z = area.x + math.cos(angle) * radius, area.z + math.sin(angle) * radius
            if area.outside(x, z) <= 0 then
                local room = math.huge
                for _, position in ipairs(positions) do
                    room = math.min(room, length(x - position.X, z - position.Z))
                end
                if room >= Dodge.CLEAR and (not ringRoom or room > ringRoom) then
                    ringX, ringZ, ringRoom = x, z, room
                end
                if room > bestRoom then
                    bestX, bestZ, bestRoom = x, z, room
                end
            end
        end
        if ringRoom then
            return ringX, ringZ
        end
    end
    return bestX, bestZ
end

-- A field, a little inside its edges.
function Dodge.fieldArea(field)
    local zone = Fields.zone(field)
    if not zone then
        return nil
    end
    local frame, size, middle = zone.CFrame, zone.Size, zone.Position
    local halfX, halfZ = size.X / 2 - 3, size.Z / 2 - 3
    return {
        x = middle.X,
        z = middle.Z,
        outside = function(x, z)
            local point = frame:PointToObjectSpace(Vector3.new(x, middle.Y, z))
            return length(math.max(0, math.abs(point.X) - halfX), math.max(0, math.abs(point.Z) - halfZ))
        end,
    }
end

-- Where a fight in `field` is held: round its middle, never outside it.
function Dodge.centreArea(field)
    local zone = Fields.zone(field)
    if not zone then
        return nil
    end
    local size = zone.Size
    return Dodge.circleArea(zone.Position, math.min(size.X / 2 - 3, size.Z / 2 - 3, Dodge.CENTRE_RADIUS))
end

-- The ground within `radius` of `position` (a spawner outside every field).
function Dodge.circleArea(position, radius)
    return {
        x = position.X,
        z = position.Z,
        outside = function(x, z)
            return math.max(0, length(x - position.X, z - position.Z) - radius)
        end,
    }
end

local lastJump = -math.huge

-- A jump, at most one every JUMP_EVERY seconds.
function Dodge.jump()
    if os.clock() - lastJump >= Dodge.JUMP_EVERY then
        lastJump = os.clock()
        Input.jump()
    end
end

--[[
    One tick of a fight in `area`: stands still and jumps every JUMP_EVERY. The spot is where the
    flight ended (the middle of the area, or right beside it when a mob stood there); only when the
    character is pushed off it does it walk back. `state` is a table kept between ticks.
]]
function Dodge.stand(state, area)
    local humanoid, root = Player.humanoid(), Player.root()
    if not (humanoid and root) then
        return
    end
    local here = root.Position
    if not state.x then
        local landed = length(area.x - here.X, area.z - here.Z) <= LANDED
        state.x, state.z = landed and here.X or area.x, landed and here.Z or area.z
    end
    local off = length(state.x - here.X, state.z - here.Z)
    if off > (state.moving and HOME or PUSHED) then
        state.moving = true
        humanoid:MoveTo(Vector3.new(state.x, here.Y, state.z))
    else
        Dodge.stop(state)
    end
    Dodge.jump()
end

-- Ends the walk order a dodge left behind.
function Dodge.stop(state)
    if state.moving then
        state.moving = false
        local humanoid, root = Player.humanoid(), Player.root()
        if humanoid and root then
            humanoid:MoveTo(root.Position)
        end
    end
end

return Dodge
