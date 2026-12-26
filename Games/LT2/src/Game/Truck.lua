--[[
    Game/Truck.lua
    The truck the player drives, for Auto Buy's Truck Buy and for teleporting things with it.

    Read and tried live 2026-12-25 (Pickup1_Vehicle): a truck is a model in PlayerModels (Owner, Main, DriveSeat). Its driver's client moves it: PivotTo
    stays, however far (the game's own teleport does the same, Util.PhysicsUtil). isnetworkowner tells it for the assembly's root part only.
    Whatever loose lies close to it is this client's as well after 0.25 to 0.35 s, everything at once, shop goods too, and stays so for 1.6 to 2.1 s
    when the truck is somewhere else (a character alone, without a truck, gets nothing). 7 studs above the goods it was all of them within its length, 14 above nothing.

        Truck.current(name) -> truck, or nil and why (naming that switch)      truck = { model, seat, top, middle, home }
        Truck.settle(truck)     back exactly as it stood, at rest
        Truck.above(truck, position) -> the pivot that has it upside down right over that position, the bed downwards
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CLEAR = 0.6 -- studs between the truck and what is under it
local TIGHT = 1 -- studs round the truck with nothing loose

local Truck = {}

local function hitched(model)
    for _, object in ipairs(model:GetDescendants()) do
        if object.Name == "HitchedTrailer" and object:IsA("ObjectValue") and object.Value then
            return true
        end
    end
    return false
end

function Truck.current(name)
    local player = Players.LocalPlayer
    local human = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
    local seat = human and human.Health > 0 and human.SeatPart
    local model = seat and seat.Parent
    local owner = model and model:FindFirstChild("Owner")
    if type(isnetworkowner) ~= "function" then
        return nil, "Your executor cannot do that, switch " .. name .. " off"
    elseif not seat or seat.Name ~= "DriveSeat" or not model:IsA("Model") then
        return nil, "Sit in the driver's seat of your truck first, or switch " .. name .. " off"
    elseif not owner or owner.Value ~= player then
        return nil, "This is not your truck"
    elseif hitched(model) then
        return nil, "Unhitch the trailer first"
    end
    local pivot = model:GetPivot()
    local least, most = Vector3.one * math.huge, Vector3.one * -math.huge
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            local at = pivot:ToObjectSpace(part.CFrame)
            local x, y, z = at.XVector, at.YVector, at.ZVector
            local half = Vector3.new(math.abs(x.X) * part.Size.X + math.abs(y.X) * part.Size.Y + math.abs(z.X) * part.Size.Z,
                math.abs(x.Y) * part.Size.X + math.abs(y.Y) * part.Size.Y + math.abs(z.Y) * part.Size.Z,
                math.abs(x.Z) * part.Size.X + math.abs(y.Z) * part.Size.Y + math.abs(z.Z) * part.Size.Z) / 2
            least, most = least:Min(at.Position - half), most:Max(at.Position + half)
        end
    end
    local items = Workspace:FindFirstChild("PlayerModels")
    for _, item in ipairs(items and items:GetChildren() or {}) do -- it is turned over: a load would be lost
        local part = item ~= model and (item:FindFirstChild("Main") or item:FindFirstChild("WoodSection"))
        if part and part:IsA("BasePart") and not part.Anchored then
            local at = pivot:PointToObjectSpace(part.Position)
            if at.X > least.X and at.X < most.X and at.Z > least.Z and at.Z < most.Z and at.Y > 0.5 and at.Y < most.Y + 6 then
                return nil, "Empty the truck first, it is turned over on the way"
            elseif at.X > least.X - TIGHT and at.X < most.X + TIGHT and at.Z > least.Z - TIGHT and at.Z < most.Z + TIGHT and at.Y < most.Y and not item:FindFirstChild("DriveSeat") then
                return nil, "Something lies against the truck, it could get thrown around. Move it away first"
            end
        end
    end
    local parts = {} -- every body of it (the wheels are their own) where it stands now
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") and (part.AssemblyRootPart == nil or part.AssemblyRootPart == part) then
            parts[part] = part.CFrame
        end
    end
    return { model = model, parts = parts, seat = seat, least = least, most = most, top = most.Y, middle = (least + most) / 2, home = pivot }
end

-- Exactly as it stood, every wheel too, and at rest: between other trucks a jolt would throw their loads about (owner).
function Truck.settle(truck)
    truck.model:PivotTo(truck.home)
    for part, frame in pairs(truck.parts) do
        if part.Parent then
            part.CFrame = frame
            part.AssemblyLinearVelocity = Vector3.zero
            part.AssemblyAngularVelocity = Vector3.zero
        end
    end
end

function Truck.above(truck, position)
    return CFrame.new(position + Vector3.new(0, truck.top + CLEAR, 0)) * CFrame.Angles(0, 0, math.pi) * CFrame.new(-truck.middle.X, 0, -truck.middle.Z)
end

return Truck
