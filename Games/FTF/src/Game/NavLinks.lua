--[[
    Game/NavLinks.lua
    The ways through walls a walk can use, for Game/NavGrid: the floor on either side of every

      Window   a frame on a wall, its opening 4 studs above the floor: a double jump through
      Vent     an opening about 3 studs high: crawled through (players pass VENT parts, the beast does not)
      Door     a doorway; closed, its DoorTrigger opens it with E (ActionSign 10 = closed, 11 = open)

    Read live 2026-12-24 on "Shopping Center" and "Abandoned Facility Optimus". The way through is the model's thin
    side, for a door the long side of its DoorTrigger (the trigger reaches out on both sides). Plain data: nothing
    is put into the game.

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

function NavLinks.ensure(map)
    if not map or builtFor == map then
        return
    end
    NavLinks.clear()
    builtFor = map
    local params = rayParams()
    for _, child in ipairs(map:GetChildren()) do
        local kind = KINDS[child.Name]
        if kind and child:IsA("Model") then
            local ok, cf, size = pcall(child.GetBoundingBox, child)
            if ok then
                local across, half
                local trigger = kind == "Door" and child:FindFirstChild("DoorTrigger", true)
                if trigger and trigger:IsA("BasePart") then
                    local long = trigger.Size.X >= trigger.Size.Z
                    across = flatUnit(long and trigger.CFrame.RightVector or trigger.CFrame.LookVector)
                    half = math.max(trigger.Size.X, trigger.Size.Z) / 2 - SIDE
                    cf = trigger.CFrame
                else
                    across = flatUnit(size.X < size.Z and cf.RightVector or cf.LookVector)
                    half = math.min(size.X, size.Z) / 2
                end
                local top = cf.Position.Y + size.Y / 2
                local a = across and floorAt(cf.Position + across * (half + SIDE), params, top)
                local b = across and floorAt(cf.Position - across * (half + SIDE), params, top)
                if a and b and math.abs(a.Y - b.Y) <= MAX_RISE then
                    table.insert(items, { kind = kind, model = child, ends = { a, b } })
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
