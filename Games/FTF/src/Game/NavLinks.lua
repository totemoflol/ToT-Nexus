--[[
    Game/NavLinks.lua
    The ways through walls a walk can use, for Game/NavGrid: the floor on either side of every

      Window   a frame on a wall, its opening 4 studs above the floor: a double jump through
      Vent     an opening about 3 studs high: crawled through (players pass VENT parts, the beast does not)
      Door     a doorway; closed, its DoorTrigger opens it with E (ActionSign 10 = closed, 11 = open)

    Read live 2026-12-24 on "Shopping Center", "Abandoned Facility Optimus" and "School". The way through is the
    horizontal axis (of the model, for a door of its DoorTrigger) with room for a standing body at both ends, the
    thinner one first. Plain data: nothing is put into the game.

        NavLinks.ensure(map)       once per map
        NavLinks.pairs()           { { kind, model, ends = { a, b } } }
        NavLinks.info(position)    the item with an end within 4 studs: { kind, model }
]]

local Players = game:GetService("Players")

local NavLinks = {}

local KINDS = {
    Window = "Window",
    BayWindow = "Window",
    InfirmaryWindow = "Window",
    Vent = "Vent",
    SingleDoor = "Door",
    DoubleDoor = "Door",
}
local SIDE = 2.5 -- studs beyond the model on each side
local MAX_RISE = 6 -- studs between the two sides at most

local builtFor = nil
local items = {}

local function rayParams()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    params.CollisionGroup = "PLAYERS_BODIES"
    local skip = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(skip, player.Character)
        end
    end
    params.FilterDescendantsInstances = skip
    return params
end

local function floorAt(position, params, top)
    local hit = workspace:Raycast(Vector3.new(position.X, top, position.Z), Vector3.new(0, -40, 0), params)
    return hit and hit.Position or nil
end

local function flatUnit(vector)
    local flat = Vector3.new(vector.X, 0, vector.Z)
    return flat.Magnitude > 0 and flat.Unit or nil
end

function NavLinks.clear()
    builtFor = nil
    table.clear(items)
end

-- A standing body fits on this floor point (collision group PLAYERS_BODIES).
local BODY = Vector3.new(1.6, 3.9, 1.6)
local function standable(point, overlap)
    return #workspace:GetPartBoundsInBox(CFrame.new(point + Vector3.new(0, 1 + BODY.Y / 2, 0)), BODY, overlap) == 0
end

function NavLinks.ensure(map)
    if not map or builtFor == map then
        return
    end
    NavLinks.clear()
    builtFor = map
    local params = rayParams()
    local overlap = OverlapParams.new()
    overlap.FilterType = Enum.RaycastFilterType.Exclude
    overlap.FilterDescendantsInstances = params.FilterDescendantsInstances
    overlap.RespectCanCollide = true
    overlap.CollisionGroup = "PLAYERS_BODIES"
    for _, child in ipairs(map:GetChildren()) do
        local kind = KINDS[child.Name]
        if kind and child:IsA("Model") then
            local ok, cf, size = pcall(child.GetBoundingBox, child)
            if ok then
                -- a door is measured by its DoorTrigger, which reaches out on both sides
                local trigger = kind == "Door" and child:FindFirstChild("DoorTrigger", true)
                local box, extent = cf, size
                if trigger and trigger:IsA("BasePart") then
                    box, extent = trigger.CFrame, trigger.Size
                end
                local top = cf.Position.Y + size.Y / 2
                -- the way through is the axis with room to stand at both ends (seen live: a double door's trigger is
                -- longest along the wall, so "the long side" put both ends of its link on the door's own line)
                local axes = {
                    { flatUnit(box.RightVector), extent.X / 2 },
                    { flatUnit(box.LookVector), extent.Z / 2 },
                }
                table.sort(axes, function(x, y)
                    return x[2] < y[2] -- the thin one first
                end)
                for _, axis in ipairs(axes) do
                    local across, half = axis[1], axis[2]
                    if kind == "Door" then
                        half = math.max(half - SIDE, 0.5) -- the trigger already reaches past the doorway
                    end
                    local a = across and floorAt(box.Position + across * (half + SIDE), params, top)
                    local b = across and floorAt(box.Position - across * (half + SIDE), params, top)
                    if a and b and math.abs(a.Y - b.Y) <= MAX_RISE and standable(a, overlap) and standable(b, overlap) then
                        table.insert(items, { kind = kind, model = child, ends = { a, b } })
                        break
                    end
                end
            end
        end
    end
end

function NavLinks.pairs()
    return items
end

function NavLinks.info(position)
    local best, bestDistance = nil, 4
    for _, item in ipairs(items) do
        for _, point in ipairs(item.ends) do
            local distance = Vector3.new(point.X - position.X, 0, point.Z - position.Z).Magnitude
            if distance < bestDistance and math.abs(point.Y - position.Y) < 6 then
                best, bestDistance = item, distance
            end
        end
    end
    return best
end

function NavLinks.count()
    return #items
end

return NavLinks
