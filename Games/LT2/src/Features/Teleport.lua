--[[
    Features/Teleport.lua
    Takes the character to another player or to that player's base (workspace.Properties.<plot>, its Owner is the player).

        Teleport.names() -> the other players' names, sorted
        Teleport.toPlayer(name), Teleport.toBase(name) -> true, or false and why

    Not from a seat: the vehicle would be taken along.
    From memory, not read in the game yet: the folder Properties, and OriginSquare as the first square of a plot. Without
    that part the biggest one of the plot is taken.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local BESIDE = CFrame.new(0, 1, 4) -- behind the other player
local ABOVE = 5 -- studs over the ground of a base

local Teleport = {}

function Teleport.names()
    local names = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= Players.LocalPlayer then
            table.insert(names, player.Name)
        end
    end
    table.sort(names, function(a, b)
        return a:lower() < b:lower()
    end)
    return names
end

local function go(target)
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local human = character and character:FindFirstChildOfClass("Humanoid")
    if not (root and human) or human.Health <= 0 then
        return false, "You have no character right now"
    elseif human.SeatPart then
        return false, "Get out of the vehicle first"
    end
    root.CFrame = target
    root.AssemblyLinearVelocity = Vector3.zero
    return true
end

local function find(name)
    local player = name and Players:FindFirstChild(name)
    if player then
        return player
    end
    return nil, name and name .. " has left" or "Choose a player first"
end

function Teleport.toPlayer(name)
    local player, why = find(name)
    if not player then
        return false, why
    end
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then
        return false, name .. " has no character right now"
    end
    return go(root.CFrame * BESIDE)
end

local function groundOf(plot)
    local origin = plot:FindFirstChild("OriginSquare")
    if origin and origin:IsA("BasePart") then
        return origin
    end
    local best, size = nil, 0
    for _, part in ipairs(plot:GetDescendants()) do
        if part:IsA("BasePart") and part.Size.X * part.Size.Z > size then
            best, size = part, part.Size.X * part.Size.Z
        end
    end
    return best
end

function Teleport.toBase(name)
    local player, why = find(name)
    if not player then
        return false, why
    end
    local folder = Workspace:FindFirstChild("Properties")
    for _, plot in ipairs(folder and folder:GetChildren() or {}) do
        local owner = plot:FindFirstChild("Owner")
        if owner and owner:IsA("ObjectValue") and owner.Value == player then
            local ground = groundOf(plot)
            if ground then
                return go(CFrame.new(ground.Position + Vector3.new(0, ground.Size.Y / 2 + ABOVE, 0)))
            end
        end
    end
    return false, name .. " has no base"
end

return Teleport
