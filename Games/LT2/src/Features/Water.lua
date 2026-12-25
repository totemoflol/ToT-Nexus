--[[
    Features/Water.lua
    Walk On Water and Remove Water (Game tab), only for this player.

    Read live 2026-12-25: the water is some fifteen flat, anchored parts named "Water" at y -12.5 (workspace.Water, the bridge), nothing collides
    with them. The game's own CharacterFloat script on this client makes the character float in them and hurts it (15 every 1.5 s), and it
    passes over parts that are fully transparent. So:
      Remove Water     the parts are fully transparent: nothing to see, no floating, no drowning, one walks on the sea bed
      Walk On Water    an invisible floor of our own that goes along under the character, its top where the water's is. One as large as the sea did
                       not hold a character in the game (a part of 2048 studs), a small one did. It is there from the moment the character is above
                       water until it is well below. Somebody who floats in the water is lifted onto it
    Never change CanCollide of the game's water: its save script watches those parts.

        Water.setWalk(on)    Water.setRemoved(on)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LOOK_EVERY = 5 -- s between looks for water that came later
local WIDE = 80 -- studs: enough for a truck with a trailer
local GRID = 8 -- studs: the floor moves in steps of this
local DEEP = 12 -- studs from the top of our floor to its bottom
local UNDER = 8 -- studs under the top: below the floor for good, it lets the character through
local FLOATING = 3 -- studs under the top: where the game lets a character float
local STAND = 3.2 -- studs from the ground to the root part

local Water = {}
local walk, removed = false, false
local clear = {} -- water part -> the game's transparency
local waters = {}
local floor, connection, round = nil, nil, 0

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

local function look()
    waters = find()
    for _, water in ipairs(waters) do
        if removed and clear[water] == nil then
            clear[water] = water.Transparency
            water.Transparency = 1
        end
    end
end

-- The height of the water at that spot (they all lie flat), or nil.
local function surface(position)
    for _, water in ipairs(waters) do
        if water.Parent then
            local at = water.CFrame:PointToObjectSpace(position)
            if math.abs(at.X) < water.Size.X / 2 and math.abs(at.Z) < water.Size.Z / 2 then
                return water.Position.Y + water.Size.Y / 2
            end
        end
    end
    return nil
end

local function step()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local top = root and surface(root.Position)
    if not top then
        floor.CanCollide = false
        return
    end
    local height = root.Position.Y - top
    local solid = height > (floor.CanCollide and -UNDER or 0)
    if not solid and height > -FLOATING then
        local human = character:FindFirstChildOfClass("Humanoid")
        if human and human.Health > 0 and not human.SeatPart then
            root.CFrame += Vector3.new(0, STAND - height, 0)
            root.AssemblyLinearVelocity = Vector3.zero
            solid = true
        end
    end
    local at = Vector3.new(math.round(root.Position.X / GRID) * GRID, top - DEEP / 2, math.round(root.Position.Z / GRID) * GRID)
    if solid and floor.Position ~= at then
        floor.CFrame = CFrame.new(at)
    end
    if floor.CanCollide ~= solid then
        floor.CanCollide = solid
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
        floor = Instance.new("Part")
        floor.Name = "ToTWaterFloor"
        floor.Anchored = true
        floor.CanCollide = false
        floor.CanTouch = false
        floor.Transparency = 1
        floor.Size = Vector3.new(WIDE, DEEP, WIDE)
        floor.Parent = Workspace
        look()
        connection = RunService.Stepped:Connect(step)
    else
        connection:Disconnect()
        floor:Destroy()
        floor, connection = nil, nil
    end
    update()
end

return Water
