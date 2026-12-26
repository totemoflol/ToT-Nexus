--[[
    Game/Things.lua
    The player's loose things and vehicles, for selecting and organising them (Items tab).

        Things.usable(model)     its own, loose, no vehicle: may be selected and moved
        Things.all()             every one of them
        Things.kind(model)       what it is: things of one kind are interchangeable ("2026CGift_White", "box:Bed1", "wood:Oak")
        Things.box(model)        -> size, offset      how much room it takes, in the frame of its main part (offset: from the part to the middle)
        Things.vehicles()        own trucks and trailers
        Things.vehicleOf(model, vehicles)   the one it lies in, or nil
        Things.fromPart(part)    the model in PlayerModels that part belongs to
        Things.vehicle(model)    whether it is one of the player's vehicles
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bed = require("Game/Bed")
local Items = require("Game/Items")

local OVER = 14 -- studs above the bed that still count as its load

local Things = {}

local function value(model, name)
    local found = model:FindFirstChild(name)
    return found and found:IsA("ValueBase") and tostring(found.Value) or nil
end

local function isVehicle(model)
    return model:FindFirstChild("DriveSeat") ~= nil or value(model, "Type") == "Vehicle" and model:FindFirstChild("PurchasedBoxItemName") == nil
end

function Things.vehicle(model)
    local part = model:IsA("Model") and isVehicle(model) and Items.mine(model) and Items.part(model)
    return part and not part.Anchored or false
end

function Things.usable(model)
    return model.Parent ~= nil and model:IsA("Model") and Items.mine(model) and not isVehicle(model) and Items.loose(model)
end

function Things.all()
    local list = {}
    local folder = Items.folder()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        if Things.usable(model) then
            table.insert(list, model)
        end
    end
    return list
end

function Things.kind(model)
    local box = value(model, "PurchasedBoxItemName")
    if box then
        return "box:" .. box
    elseif model:FindFirstChild("WoodSection") then
        return "wood:" .. (value(model, "TreeClass") or "")
    end
    return value(model, "ItemName") or model.Name
end

function Things.box(model)
    local main = Items.part(model)
    local least, most = main.Size / -2, main.Size / 2
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") and part ~= main and part.CanCollide then
            local low, high = Bed.bounds(main.CFrame:ToObjectSpace(part.CFrame), part.Size)
            least, most = least:Min(low), most:Max(high)
        end
    end
    return most - least, (least + most) / 2
end

function Things.vehicles()
    local list = {}
    local folder = Items.folder()
    for _, model in ipairs(folder and folder:GetChildren() or {}) do
        if Things.vehicle(model) then
            table.insert(list, model)
        end
    end
    return list
end

function Things.vehicleOf(model, vehicles)
    local part = Items.part(model)
    if not part then
        return nil
    end
    for _, vehicle in ipairs(vehicles) do
        local bed = Bed.like(vehicle)
        local at = bed and Bed.frame(vehicle):PointToObjectSpace(part.Position)
        if at and at.X > bed.least.X and at.X < bed.most.X and at.Z > bed.least.Y and at.Z < bed.most.Y and at.Y > bed.floor - 0.3 and at.Y < bed.floor + OVER then
            return vehicle
        end
    end
    return nil
end

function Things.fromPart(part)
    local folder = Items.folder()
    local model = part
    while model and model.Parent ~= folder do
        model = model.Parent
    end
    return folder and model and model:IsA("Model") and model or nil
end

return Things
