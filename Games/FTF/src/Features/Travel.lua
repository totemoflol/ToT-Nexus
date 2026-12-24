--[[
    Features/Travel.lua
    Gets the character to a spot, by `farm.mode`:
      Blatant  sets the character there at once (a teleport)
      Normal   walks there along a PathfindingService path, jumping where the path says; a new path when it gets
               stuck, a straight walk when no path is found

        Travel.to(position, stop) -> true when the character stands within REACH studs of it
        stop: optional function, true = give up now
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")

local REACH = 3.5 -- studs
local STEP_LIMIT = 3 -- s to reach one waypoint
local REPATHS = 3
local AROUND = { Vector3.zero, Vector3.new(3, 0, 0), Vector3.new(-3, 0, 0), Vector3.new(0, 0, 3), Vector3.new(0, 0, -3) }

local Travel = {}

local function body()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local human = character and character:FindFirstChildOfClass("Humanoid")
    if root and human and human.Health > 0 then
        return root, human
    end
    return nil
end

local function flat(a, b)
    return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

function Travel.near(position, reach)
    local root = body()
    return root ~= nil and flat(root.Position, position) <= (reach or REACH) and math.abs(root.Position.Y - position.Y) < 8
end

-- The floor under a spot (solid parts only, no characters), or nil. Measured: a trigger's centre is 3.2 studs above
-- the floor and a standing character's root 3.0, so standing on the floor under one puts the torso in it.
function Travel.floor(position)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    local characters = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(characters, player.Character)
        end
    end
    params.FilterDescendantsInstances = characters
    local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -16, 0), params)
    return hit and hit.Position or nil
end

-- Stands the character on the floor under the spot, facing the way it faced.
function Travel.teleport(position)
    local root = body()
    if not root then
        return false
    end
    local floor = Travel.floor(position)
    local at = floor and floor + Vector3.new(0, 3, 0) or position
    local look = root.CFrame.LookVector
    root.AssemblyLinearVelocity = Vector3.zero
    root.CFrame = CFrame.lookAt(at, at + Vector3.new(look.X, 0, look.Z))
    return true
end

local function walkTo(human, root, target, stop)
    human:MoveTo(target)
    local started, last, lastAt = os.clock(), root.Position, os.clock()
    while flat(root.Position, target) > 2 do
        if stop and stop() or human.Health <= 0 then
            return false
        end
        if os.clock() - started > STEP_LIMIT then
            return false
        end
        if (root.Position - last).Magnitude > 1 then
            last, lastAt = root.Position, os.clock()
        elseif os.clock() - lastAt > 0.6 then
            human.Jump = true -- a ledge or a door frame
            lastAt = os.clock()
        end
        human:MoveTo(target) -- MoveTo stops by itself after 8 s
        task.wait(0.1)
    end
    return true
end

local function pathTo(position, stop)
    for _ = 1, REPATHS do
        local root, human = body()
        if not root then
            return false
        end
        -- to the floor under the spot; with no path there, to a point 3 studs beside it (a trigger sits by a desk)
        local floor = Travel.floor(position) or position
        local points
        for _, offset in ipairs(AROUND) do
            local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
            local ok = pcall(function()
                path:ComputeAsync(root.Position, floor + offset)
            end)
            if ok and path.Status == Enum.PathStatus.Success then
                points = path:GetWaypoints()
                table.insert(points, { Position = floor, Action = Enum.PathWaypointAction.Walk })
                break
            end
        end
        if not points then
            points = { { Position = floor, Action = Enum.PathWaypointAction.Walk } } -- straight on
        end
        local stuck = false
        for index, point in ipairs(points) do
            if index > 1 or #points == 1 then
                if point.Action == Enum.PathWaypointAction.Jump then
                    human.Jump = true
                end
                if not walkTo(human, root, point.Position, stop) then
                    if stop and stop() or human.Health <= 0 then
                        return false
                    end
                    stuck = true
                    break
                end
            end
        end
        if not stuck and Travel.near(position) then
            return true
        end
    end
    return Travel.near(position)
end

function Travel.to(position, stop)
    if Travel.near(position) then
        return true
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.teleport(position)
        task.wait(0.15)
        return Travel.near(position, REACH + 1)
    end
    return pathTo(position, stop)
end

-- A short move: a teleport in Blatant, a walk of at most 2 s in Normal.
function Travel.step(position)
    local root, human = body()
    if not root then
        return
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.teleport(position)
        task.wait(0.1)
    else
        walkTo(human, root, position, nil)
    end
end

-- Keeps the character on the spot (Blatant puts it back, Normal walks back).
function Travel.hold(position)
    if Travel.near(position, 2.5) then
        return
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.teleport(position)
    else
        local root, human = body()
        if root then
            human:MoveTo(position)
        end
    end
end

return Travel
