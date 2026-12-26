--[[
    Game/Vehicles.lua
    The game's vehicles and their spawn pads.

        Vehicles.driven() -> car, or nil        car = { model, seat, main, stock, wheels = { part ... }, rear = { part ... }, power = { { hinge, way } ... }, steer = { { motor, way } ... }, angle }
        Vehicles.loaded(model) -> how many things lie in or on it        Vehicles.occupied(model)      Vehicles.hitched(model)
        Vehicles.pads() -> models      Vehicles.isPad(model)      Vehicles.ofPad(pad) -> vehicle or nil      Vehicles.padOf(vehicle)
        Vehicles.title(pad)  Vehicles.cost(pad)  Vehicles.colour(vehicle) -> name of its paint
        Vehicles.COLOURS

    Read live 2026-12-26 (PlayerGui.VehicleControl, a Pickup1): the driver's client drives it. Throttle: PowerWheels.*.Wheel names a HingeConstraint, its
    AngularVelocity is Configuration.MaxSpeed x DirectionFactor x throttle x 35 and its torque MaxSpeed x throttle x 600,000, set again whenever MaxSpeed changes: 1.15
    on wheels of 3.2 studs is 64 studs a second. Steering: SteerMotors.*.Motor names a Motor, DesiredAngle = SteerAngle x DirectionFactor x steering. The wheels are
    bodies of their own with friction 2. What the driver's client writes into MaxSpeed stays there; the one script that looks at it does nothing with it.
    A pad ("Vehicle Spot") has SpawnButton, ButtonRemote_SpawnButton (its ButtonPrompt says the price, $380 for a Pickup1) and Settings.CurrentlySpawnedID, the
    vehicle Settings.SpawnId (the same number) and Settings.Color (a BrickColor number).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Items = require("Game/Items")

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local OVER = 10 -- studs over a vehicle's middle that still count as its load

local Vehicles = {}

-- The rare one first. Earth yellow, Brick yellow and Hot pink are from memory, the others were seen in the game.
Vehicles.COLOURS = {
    "Hot pink", "Really black", "Dark red", "Sand red", "Sand green", "Faded green", "Earth orange", "Earth yellow", "Brick yellow",
    "Silver", "Medium stone grey", "Dark grey", "Dark grey metallic",
}

local function valueOf(model, name)
    local found = model and model:FindFirstChild(name)
    return found and found:IsA("ValueBase") and found.Value or nil
end

local function entries(model, folder, name)
    local list = {}
    local holder = model:FindFirstChild(folder)
    for _, entry in ipairs(holder and holder:GetChildren() or {}) do
        local target, way = valueOf(entry, name), valueOf(entry, "DirectionFactor")
        if target then
            table.insert(list, { target = target, way = way or 1 })
        end
    end
    return list
end

local known = nil
function Vehicles.driven()
    local character = Players.LocalPlayer.Character
    local human = character and character:FindFirstChildOfClass("Humanoid")
    local seat = human and human.Health > 0 and human.SeatPart
    local model = seat and seat.Name == "DriveSeat" and seat.Parent
    if not model or not model:IsA("Model") or not model.Parent then
        known = nil
        return nil
    elseif known and known.model == model then
        return known
    end
    local main, settings = model:FindFirstChild("Main"), model:FindFirstChild("Configuration")
    local top = settings and settings:FindFirstChild("MaxSpeed")
    if not main or not main:IsA("BasePart") or not top then
        return nil
    end
    local car = { model = model, seat = seat, main = main, top = top, stock = top.Value, angle = valueOf(settings, "SteerAngle") or 0.65, wheels = {}, rear = {}, power = {}, steer = {} }
    for _, entry in ipairs(entries(model, "PowerWheels", "Wheel")) do
        table.insert(car.power, { hinge = entry.target, way = entry.way })
    end
    for _, entry in ipairs(entries(model, "SteerMotors", "Motor")) do
        table.insert(car.steer, { motor = entry.target, way = entry.way })
    end
    local front, back = math.huge, -math.huge
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") and part.Name == "Wheel" then
            table.insert(car.wheels, part)
            local z = main.CFrame:PointToObjectSpace(part.Position).Z
            front, back = math.min(front, z), math.max(back, z)
        end
    end
    for _, part in ipairs(car.wheels) do
        if main.CFrame:PointToObjectSpace(part.Position).Z > (front + back) / 2 then
            table.insert(car.rear, part)
        end
    end
    known = car
    return car
end

function Vehicles.isVehicle(model)
    return model:IsA("Model") and model:FindFirstChild("DriveSeat") ~= nil and model:FindFirstChild("Main") ~= nil
end

function Vehicles.mine()
    local list, folder = {}, Items.folder()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        if Vehicles.isVehicle(model) and Items.mine(model) then
            table.insert(list, model)
        end
    end
    return list
end

function Vehicles.occupied(model)
    for _, object in ipairs(model:GetDescendants()) do
        if (object:IsA("VehicleSeat") or object:IsA("Seat")) and object.Occupant then
            return true
        end
    end
    return false
end

function Vehicles.hitched(model)
    for _, object in ipairs(model:GetDescendants()) do
        if object.Name == "HitchedTrailer" and object:IsA("ObjectValue") and object.Value then
            return true
        end
    end
    return false
end

-- Everybody's things and wood over it. The vehicle's own box, whichever way it stands.
function Vehicles.loaded(model)
    local pivot = model:GetPivot()
    local least, most = Vector3.one * math.huge, Vector3.one * -math.huge
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            local at, half = pivot:PointToObjectSpace(part.Position), part.Size.Magnitude / 4
            least, most = least:Min(at - Vector3.one * half), most:Max(at + Vector3.one * half)
        end
    end
    local count = 0
    for _, folder in ipairs({ Items.folder() or false, Workspace:FindFirstChild("LogModels") or false }) do
        for _, other in ipairs(folder and folder:GetChildren() or {}) do
            if other ~= model and other:IsA("Model") and not Vehicles.isPad(other) then
                for _, part in ipairs(other:FindFirstChild("WoodSection") and other:GetChildren() or { Items.part(other) }) do
                    local at = part:IsA("BasePart") and not part.Anchored and pivot:PointToObjectSpace(part.Position)
                    if at and at.X > least.X and at.X < most.X and at.Z > least.Z and at.Z < most.Z and at.Y > 0 and at.Y < OVER then
                        count += 1
                        break
                    end
                end
            end
        end
    end
    return count
end

function Vehicles.isPad(model)
    return valueOf(model, "Type") == "Vehicle Spot" and model:FindFirstChild("ButtonRemote_SpawnButton") ~= nil
end

function Vehicles.pads()
    local list, folder = {}, Items.folder()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        if model:IsA("Model") and Vehicles.isPad(model) and Items.mine(model) then
            table.insert(list, model)
        end
    end
    return list
end

function Vehicles.idOf(model)
    local settings = model:FindFirstChild("Settings")
    return valueOf(settings, Vehicles.isPad(model) and "CurrentlySpawnedID" or "SpawnId")
end

function Vehicles.ofPad(pad)
    local id = Vehicles.idOf(pad)
    for _, vehicle in ipairs(id and id ~= 0 and Vehicles.mine() or {}) do
        if Vehicles.idOf(vehicle) == id then
            return vehicle
        end
    end
    return nil
end

function Vehicles.padOf(vehicle)
    local id = Vehicles.idOf(vehicle)
    for _, pad in ipairs(id and Vehicles.pads() or {}) do
        if Vehicles.idOf(pad) == id then
            return pad
        end
    end
    return nil
end

function Vehicles.title(pad)
    return valueOf(pad, "VehicleName") or valueOf(pad, "ItemName") or pad.Name
end

function Vehicles.cost(pad)
    local prompt = pad.ButtonRemote_SpawnButton:FindFirstChild("ButtonPrompt")
    local digits = prompt and tostring(prompt.Value):match("%$([%d,]+)")
    return digits and tonumber((digits:gsub(",", ""))) or nil
end

function Vehicles.colour(vehicle)
    local number = valueOf(vehicle:FindFirstChild("Settings"), "Color")
    return type(number) == "number" and number > 0 and BrickColor.new(number).Name or nil
end

return Vehicles
