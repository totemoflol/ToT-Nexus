--[[
    Game/Dodge.lua
    Keeping out of a mob's reach while the bees kill it. Standing still and
    jumping was still hit (seen on a Ladybug: about once a second), and walking
    to the middle of the field could walk into the mob. So, while a mob is near:
    step to the spot round the character that is farthest from every mob, stays
    in the area and does not pass close to one. Jump every JUMP_EVERY seconds meanwhile.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Fields = require("Game/Fields")
local Input = require("Game/Input")
local Player = require("Game/Player")

local Dodge = {}

Dodge.NEAR = 26 -- a mob closer than this (flat) is moved away from...
Dodge.CLEAR = 30 -- a spot this far from every mob is safe to fly to
Dodge.STOP = 34 -- ...until every mob is this far
Dodge.CENTRE_RADIUS = 22 -- (18 and less leave no room to dodge: hit every second in simulation) a fight in a field stays this close to its middle: a mob despawns once the player leaves the field
Dodge.JUMP_EVERY = 2 -- seconds: jumping on every landing kept the mobs from coming close and the bees from fighting (owner)
local STEP = 16 -- studs to the spot chosen each tick
local DIRECTIONS = 16
local OUTSIDE = 6 -- score lost per stud outside the area
local BACK_PASS = 14 -- studs from a mob the way back to the middle may pass
local HOME = 4 -- this close to the middle is in the middle
local PASS = 10 -- a way that comes this close to a mob is not taken
local FAR_ENOUGH = 40 -- farther than this from every mob is no better
local CENTRE_PULL = 0.05 -- per stud from the middle: a tie-break only (more pinned it near the mob in simulation)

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

--[[
    The spot to step to from (meX, meZ). `mobs` = { { x, z }, ... }; `area` =
    { x, z (its middle), outside(x, z) -> studs outside it }; lastX, lastZ =
    the direction taken before, or nil. Returns x, z, directionX, directionZ.
]]
function Dodge.pick(meX, meZ, mobs, area, lastX, lastZ)
    local nearest = math.huge
    for _, mob in ipairs(mobs) do
        nearest = math.min(nearest, length(meX - mob.x, meZ - mob.z))
    end
    local bestX, bestZ, bestDX, bestDZ, bestScore
    for index = 0, DIRECTIONS - 1 do
        local angle = index / DIRECTIONS * 2 * math.pi
        local dx, dz = math.cos(angle), math.sin(angle)
        local x, z = meX + dx * STEP, meZ + dz * STEP
        local closest, pass = math.huge, math.huge
        for _, mob in ipairs(mobs) do
            closest = math.min(closest, length(x - mob.x, z - mob.z))
            pass = math.min(pass, toSegment(mob.x, mob.z, meX, meZ, x, z))
        end
        local score = math.min(closest, FAR_ENOUGH)
        if pass < math.min(PASS, nearest - 0.5) then
            score -= 100 + (PASS - pass) -- the way runs into it
        end
        score -= OUTSIDE * area.outside(x, z) + CENTRE_PULL * length(x - area.x, z - area.z)
        if lastX then
            score += 3 * (dx * lastX + dz * lastZ) -- no dithering
        end
        if not bestScore or score > bestScore then
            bestX, bestZ, bestDX, bestDZ, bestScore = x, z, dx, dz, score
        end
    end
    return bestX, bestZ, bestDX, bestDZ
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
    One tick of a fight: steps away from the mobs at `positions` when one is
    near, else goes back to the middle of `area` and stands there; jumps every JUMP_EVERY. `state` is a table kept between ticks.
]]
function Dodge.step(state, positions, area)
    local humanoid, root = Player.humanoid(), Player.root()
    if not (humanoid and root) then
        return
    end
    local here = root.Position
    local mobs, nearest = {}, math.huge
    for _, position in ipairs(positions) do
        table.insert(mobs, { x = position.X, z = position.Z })
        nearest = math.min(nearest, length(position.X - here.X, position.Z - here.Z))
    end
    if nearest < Dodge.NEAR or (state.dx and nearest < Dodge.STOP) then
        local x, z, dx, dz = Dodge.pick(here.X, here.Z, mobs, area, state.dx, state.dz)
        state.moving, state.dx, state.dz = true, dx, dz
        humanoid:MoveTo(Vector3.new(x, here.Y, z))
    else
        state.dx, state.dz = nil, nil
        local middle = Vector3.new(area.x, here.Y, area.z)
        if length(area.x - here.X, area.z - here.Z) > HOME and not Dodge.crosses(here, middle, positions, BACK_PASS) then
            state.moving = true
            humanoid:MoveTo(middle) -- back to the middle
        elseif state.moving then
            state.moving = false
            humanoid:MoveTo(here) -- stop
        end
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
