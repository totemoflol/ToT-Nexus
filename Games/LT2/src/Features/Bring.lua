--[[
    Features/Bring.lua
    Bring Gifts: keeps the game's own reach (Gifts.REACH round the head) stocked with openable gifts, so the Ball Opener never
    waits for the player to walk through the pile. Measured live on 2026-12-25 (BJDHC1, 10 teal gifts, see CLAUDE.md):

      Interaction.ClientIsDragging:FireServer(item)   the server hands the item's physics to the client in 30-65 ms, but only
                                                      while the item is near the character by the SERVER's positions (granted
                                                      at 9-17 studs, refused at 30.6); the client keeps it about 1.75 s
      item:PivotTo(anywhere) in that time             sticks on the server (checked: the server handed all 10 over again at the
                                                      new spot, a gift left behind was refused)
      asking for the next item at once                hands the last one back before its move reached the server: it jumps
                                                      back (8 of 10). SETTLE seconds of waiting after each move fixed it (10/10)
      an item welded to a truck                       is refused; a move on the client would drag the whole truck: never touched

    Only gifts that can be opened now (they have their button) are brought: the white gifts that cannot be opened yet stay where
    they are. Gifts farther than HAND_OVER are only fetched with "Fetch From Afar": the character is set (no tween: a tween can
    fling trucks) onto a clear spot beside the gift, never near a vehicle, and set back where it stood right after the move.

        Bring.setEnabled(on)
        Bring.stats   { brought, refused, status }
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Players = game:GetService("Players")

local Config = require("Configuration/ConfigManager")
local Gifts = require("Game/Gifts")
local Logger = require("Core/Logger")

local HAND_OVER = 14 -- studs from the root: the server hands the item over (9-17 granted, 30.6 refused)
local SETTLE = 0.12 -- s after a move before the next hand-over (none: the move was lost)
local GRANT_WAIT = 0.6 -- s to wait for the hand-over
local LOOK_EVERY = 0.25 -- s between looks while the reach is full
local REFUSED_FOR = 30 -- s a refused gift is left alone
local FAR_LIMIT = 200 -- studs: farther gifts are not fetched
local VEHICLE_MARGIN = 4 -- studs kept between a stand spot and a vehicle's box
local SLOT_RADII = { 3.5, 5.5 } -- studs round the character where brought gifts are put
local SLOT_ANGLES = 12

local Bring = {}
Bring.stats = { brought = 0, refused = 0, status = "" }

local runner = nil
local away = nil -- the root's CFrame to go back to while the character stands beside a far gift
local refused = {} -- model -> time it was refused
local vehicles, vehiclesAt = {}, -math.huge

local function rootPart()
    local character = Players.LocalPlayer.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function headPosition(root)
    local head = root.Parent:FindFirstChild("Head")
    return head and head.Position or root.Position + Vector3.new(0, 1.5, 0)
end

local function owns(part)
    local check = isnetworkowner -- executor function; missing on some executors
    if typeof(check) ~= "function" then
        return nil
    end
    local ok, result = pcall(check, part)
    return ok and result or false
end

local function welded(part)
    local ok, joints = pcall(function()
        return #part:GetJoints() > 0 or part.AssemblyRootPart ~= part
    end)
    return not ok or joints
end

local function excludeCharacter()
    local params = OverlapParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { Players.LocalPlayer.Character }
    return params
end

local function floorAt(position, ignore)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = ignore
    local hit = workspace:Raycast(position + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), params)
    return hit and hit.Position.Y or nil
end

-- Boxes of the vehicles on the map, read at most every 5 s.
local function vehicleBoxes()
    if os.clock() - vehiclesAt < 5 then
        return vehicles
    end
    vehicles, vehiclesAt = {}, os.clock()
    local folder = Gifts.models()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        local kind = model:FindFirstChild("Type")
        if model:IsA("Model") and kind and kind:IsA("StringValue") and kind.Value == "Vehicle" then
            local ok, frame, size = pcall(model.GetBoundingBox, model)
            if ok then
                table.insert(vehicles, { frame = frame, half = size / 2 + Vector3.new(VEHICLE_MARGIN, VEHICLE_MARGIN, VEHICLE_MARGIN) })
            end
        end
    end
    return vehicles
end

local function nearVehicle(position)
    for _, box in ipairs(vehicleBoxes()) do
        local inside = box.frame:PointToObjectSpace(position)
        if math.abs(inside.X) < box.half.X and math.abs(inside.Y) < box.half.Y and math.abs(inside.Z) < box.half.Z then
            return true
        end
    end
    return false
end

local function clear(centre, size)
    return #workspace:GetPartBoundsInBox(CFrame.new(centre), size, excludeCharacter()) == 0
end

-- A free spot on the floor within the game's reach of the head, for a part of this size.
local function freeSlot(root, part)
    local head = headPosition(root)
    local height = part.Size.Y
    for _, radius in ipairs(SLOT_RADII) do
        for step = 0, SLOT_ANGLES - 1 do
            local angle = step / SLOT_ANGLES * math.pi * 2
            local flat = root.Position + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
            local floor = floorAt(flat, { root.Parent })
            if floor then
                local spot = Vector3.new(flat.X, floor + height / 2 + 0.15, flat.Z)
                if (spot - head).Magnitude < Gifts.REACH - 1.5 and not nearVehicle(spot) and clear(spot, part.Size + Vector3.new(0.3, 0, 0.3)) then
                    return spot
                end
            end
        end
    end
    return nil
end

-- A clear place to stand beside the gift, away from vehicles; the root's CFrame there.
local function standBeside(part, rotation)
    for _, offset in ipairs({
        Vector3.new(4, 0, 0), Vector3.new(-4, 0, 0), Vector3.new(0, 0, 4), Vector3.new(0, 0, -4),
        Vector3.new(6, 0, 6), Vector3.new(-6, 0, 6), Vector3.new(6, 0, -6), Vector3.new(-6, 0, -6),
    }) do
        local flat = part.Position + offset
        local floor = floorAt(flat, { Players.LocalPlayer.Character, part.Parent })
        if floor then
            local spot = Vector3.new(flat.X, floor + 3, flat.Z)
            if not nearVehicle(spot) and clear(spot + Vector3.new(0, 0.5, 0), Vector3.new(4, 5, 4)) then
                return CFrame.new(spot) * rotation
            end
        end
    end
    return nil
end

local function place(root, frame)
    root.AssemblyLinearVelocity = Vector3.zero
    root.CFrame = frame
    root.AssemblyLinearVelocity = Vector3.zero
end

-- Asks for the item and moves it to the slot once it is ours. True when the move was made.
local function handOverAndMove(model, part, slot)
    local drag = Gifts.remote("ClientIsDragging")
    if not drag then
        return false, "no drag remote"
    end
    drag:FireServer(model)
    local started = os.clock()
    local mine = owns(part)
    while mine == false and os.clock() - started < GRANT_WAIT do
        task.wait()
        mine = owns(part)
    end
    if mine == nil then
        task.wait(0.1) -- the executor cannot tell: give the server the usual time
    elseif not mine then
        return false, "refused"
    end
    model:PivotTo(CFrame.new(slot))
    part.AssemblyLinearVelocity = Vector3.zero
    part.AssemblyAngularVelocity = Vector3.zero
    task.wait(SETTLE)
    return true
end

-- Openable gifts of the chosen kind: those within the game's reach, and the rest by distance from the root.
local function survey(root)
    local wanted = Gifts.CHOICES[Config.get("opener.gifts")] or nil
    local head = headPosition(root)
    local inside, outside = 0, {}
    local folder = Gifts.models()
    local now = os.clock()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        if model:IsA("Model") and Gifts.isGift(model) and Gifts.mine(model) and Gifts.button(model) then
            local item = model:FindFirstChild("ItemName")
            local part = Gifts.partOf(model)
            if part and (not wanted or (item and wanted[item.Value])) then
                if Gifts.inReach(head, model, part) then
                    inside += 1
                elseif not (refused[model] and now - refused[model] < REFUSED_FOR) then
                    local distance = (part.Position - root.Position).Magnitude
                    if distance <= FAR_LIMIT and not welded(part) then
                        table.insert(outside, { model = model, part = part, distance = distance })
                    end
                end
            end
        end
    end
    table.sort(outside, function(a, b)
        return a.distance < b.distance
    end)
    return inside, outside
end

local function fetchOne(root, entry)
    local slot = freeSlot(root, entry.part)
    if not slot then
        return false, "no free spot within reach"
    end
    if entry.distance <= HAND_OVER then
        return handOverAndMove(entry.model, entry.part, slot)
    end
    if not Config.get("bring.far") then
        return false, "far"
    end
    local home = root.CFrame
    local stand = standBeside(entry.part, home.Rotation)
    if not stand then
        return false, "no clear spot beside it"
    end
    away = home
    place(root, stand)
    task.wait(0.15) -- the server sees the character there before it is asked
    local done, ok, why = pcall(handOverAndMove, entry.model, entry.part, slot)
    place(root, home)
    away = nil
    if not done then
        return false, tostring(ok)
    end
    return ok, why
end

local function loop()
    while true do
        local root = rootPart()
        if not root or not Config.get("opener.enabled") then
            Bring.stats.status = root and "waits for the Ball Opener" or "no character"
            task.wait(0.5)
        else
            local inside, outside = survey(root)
            local keep = Config.get("bring.keep")
            if inside >= keep then
                Bring.stats.status = ("%d openable gifts within reach"):format(inside)
                task.wait(LOOK_EVERY)
            elseif #outside == 0 then
                Bring.stats.status = inside > 0 and ("%d within reach, none left to bring"):format(inside) or "no openable gift to bring"
                task.wait(1)
            else
                local entry = outside[1]
                if entry.distance > HAND_OVER and not Config.get("bring.far") then
                    Bring.stats.status = ("nearest openable gift is %d studs away: walk closer or switch on Fetch From Afar"):format(entry.distance)
                    task.wait(1)
                else
                    local ok, why = fetchOne(root, entry)
                    if ok then
                        Bring.stats.brought += 1
                        Bring.stats.status = ("brought %d"):format(Bring.stats.brought)
                    else
                        if why == "refused" then
                            Bring.stats.refused += 1
                        end
                        refused[entry.model] = os.clock()
                        Bring.stats.status = "could not bring one: " .. tostring(why)
                        task.wait(0.2)
                    end
                end
            end
        end
    end
end

function Bring.setEnabled(on)
    if runner then
        task.cancel(runner)
        runner = nil
    end
    local root = rootPart()
    if away and root then
        place(root, away) -- switched off while standing beside a far gift
    end
    away = nil
    table.clear(refused)
    if on then
        runner = task.spawn(function()
            local ok, wrong = xpcall(loop, debug.traceback)
            if not ok then
                Logger.error("Bring Gifts: " .. tostring(wrong))
            end
        end)
    else
        Bring.stats.status = ""
    end
end

return Bring
