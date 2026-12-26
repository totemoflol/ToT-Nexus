--[[
    Game/Ground.lua
    Free, level ground near the player.

        Ground.free(home, size, ignored, going) -> base, or nil      the nearest place for something of that size
            size: X its height, Y how far it reaches away from the player, Z its width       ignored: instances that do not count
            base: the middle of its box there; X points up, Y away from the player           going() -> false: give up
    Nothing loose of anybody's may be under or beside it: low things would count as ground.
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FIRST, STEP, LAST = 6, 7, 130 -- studs round the player that are looked at
local ANGLES = 16
local EYES, DEEP = 4, 14 -- studs over and under the player where ground is looked for: not on a roof
local PAD = 3 -- studs beside it
local UNDER = 0.5 -- studs over the ground that do not count: the ground itself
local LOOSE = 5 -- studs under the wood where nothing loose may lie
local INSET, EVEN = 0.5, 0.6 -- studs from its edge to where the corners are looked at; how much higher or lower they may be
local SLICE = 0.006 -- s of looking in one frame

local Ground = {}

function Ground.free(home, size, ignored, going)
    local cast = RaycastParams.new()
    cast.FilterType = Enum.RaycastFilterType.Exclude
    cast.FilterDescendantsInstances = ignored
    local look = OverlapParams.new()
    look.FilterDescendantsInstances = ignored
    -- low things would count as ground: whatever is loose may not be under it either
    local under = OverlapParams.new()
    under.FilterType = Enum.RaycastFilterType.Include
    under.FilterDescendantsInstances = { Workspace:FindFirstChild("PlayerModels"), Workspace:FindFirstChild("LogModels") }
    local function loose(base)
        for _, part in ipairs(Workspace:GetPartBoundsInBox(base * CFrame.new(-size.X / 2 - LOOSE / 2, 0, 0), Vector3.new(LOOSE, size.Y + PAD * 2, size.Z + PAD * 2), under)) do
            if not part.Anchored then
                return true
            end
        end
        return false
    end
    -- The corners as well: the middle alone took the roof of a sawmill for ground (live).
    local function level(base, height, eyes)
        for _, corner in ipairs({ { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }) do
            local at = (base * CFrame.new(0, corner[1] * (size.Y / 2 - INSET), corner[2] * (size.Z / 2 - INSET))).Position
            local hit = Workspace:Raycast(Vector3.new(at.X, eyes, at.Z), Vector3.new(0, -EYES - DEEP, 0), cast)
            if not hit or math.abs(hit.Position.Y - height) > EVEN then
                return false
            end
        end
        return true
    end
    local from, since = home.Position, os.clock()
    for ring = FIRST, LAST, STEP do
        for step = 0, ANGLES - 1 do
            local way = (home.Rotation * CFrame.Angles(0, step / ANGLES * math.pi * 2, 0)).LookVector * Vector3.new(1, 0, 1)
            way = way.Magnitude > 0.1 and way.Unit or Vector3.xAxis
            local ground = Workspace:Raycast(from + way * (ring + size.Y / 2) + Vector3.new(0, EYES, 0), Vector3.new(0, -EYES - DEEP, 0), cast)
            if ground and ground.Normal.Y > 0.9 then
                -- its X goes up, its Y (the trunk) points away from the player
                local base = CFrame.fromMatrix(ground.Position + Vector3.new(0, size.X / 2 + 0.2, 0), Vector3.yAxis, way)
                local box = Vector3.new(size.X - UNDER, size.Y + PAD * 2, size.Z + PAD * 2)
                if #Workspace:GetPartBoundsInBox(base * CFrame.new(UNDER / 2, 0, 0), box, look) == 0 and not loose(base) and level(base, ground.Position.Y, from.Y + EYES) then
                    return base
                end
            end
            if os.clock() - since > SLICE then
                RunService.Heartbeat:Wait()
                since = os.clock()
                if not going() then
                    return nil
                end
            end
        end
    end
    return nil
end

return Ground
