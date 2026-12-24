--[[
    Game/NavLinks.lua
    What PathfindingService does not see on its own, for the walk of Features/Travel.lua:

      Window   the opening sits on a wall: a player jumps through. A link across it, label "Window".
      Vent     players (collision group PLAYERS_BODIES) pass VENT parts, the beast does not; one crawls through
               (2.6 studs of room). A link across it, label "Vent".
      Door     a closed door is solid; E on its DoorTrigger opens it (ActionSign 10 = closed, 11 = open:
               LocalPlayerScript UpdateActionBox). A link across it, label "Door".
      Beast    a region around the beast with a PathfindingModifier, label "Beast": routes keep away from it.

    Read live 2026-12-24 on "Shopping Center": Window = two solid posts and a sill and top that do not collide;
    Vent = floor and ceiling plates 2.6 studs apart; collision groups PLAYERS_BODIES x VENT do not collide.
    Everything here is made on this client only (a folder in the workspace), rebuilt for every map, and removed
    on close.

        NavLinks.ensure(map)      links for this map (once per map)
        NavLinks.placeBeast()     the beast region where the beast is now (or away when there is none)
        NavLinks.info(position)   the window / vent / door whose link ends near the position: { kind, model }
        NavLinks.COSTS            for CreatePath
        NavLinks.clear()
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Facility = require("Game/Facility")

local Players = game:GetService("Players")

local NavLinks = {}

NavLinks.COSTS = { Window = 3, Vent = 8, Door = 2, Beast = 40 }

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
local BEAST_ZONE = Vector3.new(40, 14, 40)

local folder, builtFor = nil, nil
local ends = {} -- { position, kind, model }
local beastZone = nil

local function rayParams()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    local skip = { folder }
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

local function makeFolder()
    if not folder or not folder.Parent then
        folder = Instance.new("Folder")
        folder.Name = "ToTFleeNav"
        folder.Parent = workspace
    end
    return folder
end

local function link(kind, model, a, b)
    local holder = Instance.new("Part")
    holder.Name = kind
    holder.Anchored = true
    holder.CanCollide = false
    holder.CanQuery = false
    holder.CanTouch = false
    holder.Transparency = 1
    holder.Size = Vector3.new(0.2, 0.2, 0.2)
    holder.Position = (a + b) / 2
    local first = Instance.new("Attachment")
    first.Parent = holder
    first.WorldPosition = a + Vector3.new(0, 1, 0)
    local second = Instance.new("Attachment")
    second.Parent = holder
    second.WorldPosition = b + Vector3.new(0, 1, 0)
    local made = Instance.new("PathfindingLink")
    made.Attachment0 = first
    made.Attachment1 = second
    made.Label = kind
    made.IsBidirectional = true
    made.Parent = holder
    holder.Parent = folder
    table.insert(ends, { position = a, kind = kind, model = model })
    table.insert(ends, { position = b, kind = kind, model = model })
end

function NavLinks.clear()
    if folder then
        folder:Destroy()
    end
    folder, builtFor, beastZone = nil, nil, nil
    table.clear(ends)
end

function NavLinks.ensure(map)
    if not map or builtFor == map then
        return
    end
    NavLinks.clear()
    makeFolder()
    builtFor = map
    local params = rayParams()
    for _, child in ipairs(map:GetChildren()) do
        local kind = KINDS[child.Name]
        if kind and child:IsA("Model") then
            local ok, cf, size = pcall(child.GetBoundingBox, child)
            if ok then
                -- the thin side of the model is the way through
                local across = size.X < size.Z and cf.RightVector or cf.LookVector
                across = Vector3.new(across.X, 0, across.Z).Unit
                local half = math.min(size.X, size.Z) / 2
                local top = cf.Position.Y + size.Y / 2
                local a = floorAt(cf.Position + across * (half + SIDE), params, top)
                local b = floorAt(cf.Position - across * (half + SIDE), params, top)
                if a and b and math.abs(a.Y - b.Y) <= MAX_RISE then
                    link(kind, child, a, b)
                end
            end
        end
    end
end

function NavLinks.placeBeast()
    local beast = Facility.beast()
    local root = beast and beast ~= Players.LocalPlayer and Facility.root(beast)
    if not root then
        if beastZone then
            beastZone.Parent = nil
        end
        return
    end
    if not beastZone then
        beastZone = Instance.new("Part")
        beastZone.Name = "Beast"
        beastZone.Anchored = true
        beastZone.CanCollide = false
        beastZone.CanQuery = false
        beastZone.CanTouch = false
        beastZone.Transparency = 1
        beastZone.Size = BEAST_ZONE
        local modifier = Instance.new("PathfindingModifier")
        modifier.Label = "Beast"
        modifier.Parent = beastZone
    end
    beastZone.Position = root.Position
    beastZone.Parent = makeFolder()
end

-- The window, vent or door whose link ends within 4 studs of the position.
function NavLinks.info(position)
    local best, bestDistance = nil, 4
    for _, item in ipairs(ends) do
        local distance = Vector3.new(item.position.X - position.X, 0, item.position.Z - position.Z).Magnitude
        if distance < bestDistance and math.abs(item.position.Y - position.Y) < 6 then
            best, bestDistance = item, distance
        end
    end
    return best
end

function NavLinks.count()
    return #ends / 2
end

return NavLinks
