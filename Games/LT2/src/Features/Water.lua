--[[
    Features/Water.lua
    Walk On Water and Remove Water (Game tab), only for this player.

    Read live 2026-12-25: the water is some fifteen flat, anchored parts named "Water" at y -12.5 (workspace.Water, the bridge), nothing collides
    with them. The game's own CharacterFloat script on this client makes the character float in them and hurts it (15 every 1.5 s), and it
    passes over parts that are fully transparent. So:
      Remove Water     the parts are fully transparent: nothing to see, no floating, no drowning, one walks on the sea bed
      Walk On Water    a floor of our own, invisible, with its top where the water's is. It becomes solid when the character is above
                       it and stays so until the character is well below. DEEP, because a falling character went through a floor of 1 stud (live).
                       Somebody who floats in the water is lifted onto it
    Never change CanCollide of the game's water: its save script watches those parts.

        Water.setWalk(on)    Water.setRemoved(on)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LOOK_EVERY = 5 -- s between looks for water that came later
local DEEP = 12 -- studs from the top of our floor to its bottom
local UNDER = 8 -- studs under the top: below the floor for good, it lets the character through
local FLOATING = 3 -- studs under the top: where the game lets a character float
local STAND = 3.2 -- studs from the ground to the root part

local Water = {}
local walk, removed = false, false
local clear = {} -- water part -> the game's transparency
local floors = {} -- water part -> our floor
local folder, connection, round = nil, nil, 0

local function find()
    local found = {}
    local function take(root)
        for _, part in ipairs(root and root:GetDescendants() or {}) do
            if part:IsA("BasePart") and part.Name == "Water" then
                table.insert(found, part)
            end
        end
    end
    take(Workspace:FindFirstChild("Water"))
    take(Workspace:FindFirstChild("Bridge"))
    return found
end

local function lay(water)
    local floor = Instance.new("Part")
    floor.Name = "Floor"
    floor.Anchored = true
    floor.CanCollide = false
    floor.CanTouch = false
    floor.Transparency = 1
    floor.Size = Vector3.new(water.Size.X, DEEP, water.Size.Z)
    floor.CFrame = water.CFrame * CFrame.new(0, (water.Size.Y - DEEP) / 2, 0)
    floor.Parent = folder
    return floor
end

local function look()
    for _, water in ipairs(find()) do
        if removed and clear[water] == nil then
            clear[water] = water.Transparency
            water.Transparency = 1
        end
        if walk and not floors[water] then
            floors[water] = lay(water)
        end
    end
end

local function over(floor, position)
    local at = floor.CFrame:PointToObjectSpace(position)
    return math.abs(at.X) < floor.Size.X / 2 and math.abs(at.Z) < floor.Size.Z / 2
end

local function step()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then
        return
    end
    for water, floor in pairs(floors) do
        if not water.Parent then
            floor:Destroy()
            floors[water] = nil
        else
            local top = floor.Position.Y + DEEP / 2
            if math.abs(water.Position.Y - floor.Position.Y + (water.Size.Y - DEEP) / 2) > 0.01 then -- the bridge's water may move
                floor.CFrame = water.CFrame * CFrame.new(0, (water.Size.Y - DEEP) / 2, 0)
            end
            local height = root.Position.Y - top
            local solid = height > (floor.CanCollide and -UNDER or 0)
            if not solid and height > -FLOATING and over(floor, root.Position) then
                local human = character:FindFirstChildOfClass("Humanoid")
                if human and human.Health > 0 and not human.SeatPart then
                    root.CFrame += Vector3.new(0, STAND - height, 0)
                    root.AssemblyLinearVelocity = Vector3.zero
                    solid = true
                end
            end
            if floor.CanCollide ~= solid then
                floor.CanCollide = solid
            end
        end
    end
end

local function update()
    round += 1
    if walk or removed then
        local mine = round
        look()
        task.spawn(function()
            while round == mine do
                task.wait(LOOK_EVERY)
                if round == mine then
                    look()
                end
            end
        end)
    end
end

function Water.setRemoved(on)
    if on == removed then
        return
    end
    removed = on
    if not on then
        for water, before in pairs(clear) do
            if water.Parent then
                water.Transparency = before
            end
        end
        table.clear(clear)
    end
    update()
end

function Water.setWalk(on)
    if on == walk then
        return
    end
    walk = on
    if on then
        folder = Instance.new("Folder")
        folder.Name = "ToTWaterFloor"
        folder.Parent = Workspace
        connection = RunService.Stepped:Connect(step)
    else
        connection:Disconnect()
        folder:Destroy()
        folder, connection = nil, nil
        table.clear(floors)
    end
    update()
end

return Water
