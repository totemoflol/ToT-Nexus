--[[
    Game/Truck.lua
    The truck the player drives, for Auto Buy's Truck Buy and for teleporting things with it.

    Read and tried live 2026-12-25 (Pickup1_Vehicle): a truck is a model in PlayerModels (Owner, Main, DriveSeat). Its driver's client moves it: PivotTo
    stays, however far (the game's own teleport does the same, Util.PhysicsUtil). isnetworkowner tells it for the assembly's root part only.
    Whatever loose lies close to it is this client's as well after 0.25 to 0.35 s, everything at once, shop goods too, and stays so for 1.6 to 2.1 s
    when the truck is somewhere else (a character alone, without a truck, gets nothing). 7 studs above the goods it was all of them within its length, 14 above nothing.

        Truck.current(name) -> truck, or nil and why (naming that switch)      truck = { model, seat, top, middle, home }
        Truck.find(position, but) -> truck or nil      not `but`; one nobody sits in, for Phantom.Board
        Truck.pilot(body, truck, options)                                       flies it, see there
        Truck.settle(truck)     back exactly as it stood, at rest
        Truck.above(truck, position) -> the pivot that has it upside down right over that position, the bed downwards
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Things = require("Game/Things")

local HIGH = 90 -- studs over the ground on the way
local CORNER = 0.14 -- s at every corner: this client tells the server 15 times a second where things are, so it has been told twice by then
local LOW = 90 -- studs that it may go low
local SIDE = 3 -- studs free beside it where it comes down
local ALONE, BESIDE = 3, 0.05 -- studs beside a parked one with nothing in them: best; and round each of its parts at least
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

-- Everything loose that might lie in or against a truck: { item, part, position }.
local function things()
    local list = {}
    for _, name in ipairs({ "PlayerModels", "LogModels" }) do
        local folder = Workspace:FindFirstChild(name)
        for _, item in ipairs(folder and folder:GetChildren() or {}) do
            local part = item:FindFirstChild("Main") or item:FindFirstChild("WoodSection")
            if part and part:IsA("BasePart") and not part.Anchored then
                table.insert(list, { item = item, position = part.Position })
            end
        end
    end
    return list
end

-- The box round one part of a truck, measured along the truck itself: its middle there, and its size.
local function boxOf(pivot, part)
    local at, size = pivot:ToObjectSpace(part.CFrame), part.Size
    local x, y, z = at.XVector, at.YVector, at.ZVector
    return at.Position, Vector3.new(math.abs(x.X) * size.X + math.abs(y.X) * size.Y + math.abs(z.X) * size.Z, math.abs(x.Y) * size.X + math.abs(y.Y) * size.Y + math.abs(z.Y) * size.Z,
        math.abs(x.Z) * size.X + math.abs(y.Z) * size.Y + math.abs(z.Z) * size.Z)
end

-- Whether that thing lies against it: closer than TIGHT to one of its parts. The box round all of it is wider than the truck, its doors stand out.
local function against(model, pivot, item)
    local look = OverlapParams.new()
    look.FilterType = Enum.RaycastFilterType.Include
    look.FilterDescendantsInstances = { item }
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            local at, size = boxOf(pivot, part)
            if #Workspace:GetPartBoundsInBox(pivot * CFrame.new(at), size + Vector3.one * TIGHT * 2, look) > 0 then
                return true
            end
        end
    end
    return false
end

local function build(model, seat, all)
    if hitched(model) then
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
    local reach = (most - least).Magnitude
    for _, thing in ipairs(all or things()) do -- it is turned over: a load would be lost
        local item = thing.item
        if item ~= model and (thing.position - pivot.Position).Magnitude < reach then
            local at = pivot:PointToObjectSpace(thing.position)
            if at.X > least.X and at.X < most.X and at.Z > least.Z and at.Z < most.Z and at.Y > 0.5 and at.Y < most.Y + 6 then
                return nil, "Empty the truck first, it is turned over on the way"
            elseif at.X > least.X - TIGHT and at.X < most.X + TIGHT and at.Z > least.Z - TIGHT and at.Z < most.Z + TIGHT and at.Y < most.Y and not item:FindFirstChild("DriveSeat")
                and against(model, pivot, item) then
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
    end
    return build(model, seat)
end

-- Somebody's things, wood or a player in that space, but for `mine` (model -> true). Shop goods do not count.
local function clearIn(frame, size, ignore, mine)
    local look = OverlapParams.new()
    look.FilterDescendantsInstances = ignore
    local items, logs = Workspace:FindFirstChild("PlayerModels"), Workspace:FindFirstChild("LogModels")
    for _, part in ipairs(Workspace:GetPartBoundsInBox(frame, size, look)) do
        if not part.Anchored then
            if logs and part:IsDescendantOf(logs) then
                local log = part.Parent
                while log.Parent ~= logs do -- a spruce keeps some of its wood in models of their own
                    log = log.Parent
                end
                if not (mine and mine[log]) then
                    return false, part
                end
            elseif items and part:IsDescendantOf(items) then
                local model = Things.fromPart(part)
                if not (model and mine and mine[model]) then
                    return false, part
                end
            else
                local body = part:FindFirstAncestorOfClass("Model")
                if body and Players:GetPlayerFromCharacter(body) then
                    return false, part
                end
            end
        end
    end
    return true
end

local function clear(least, most, ignore, mine)
    return clearIn(CFrame.new((least + most) / 2), most - least, ignore, mine)
end

-- Whether it can go straight up from where it stands: nothing over any of its parts, each measured along the truck itself. In a row of parked ones less than a stud
-- is between them, and none stands quite straight: measured along the map's axes they all seemed to be in each other's way (live).
local function lifts(model, ignore)
    local pivot = model:GetPivot()
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            local at, whole = boxOf(pivot, part)
            whole += Vector3.one * BESIDE * 2
            if not clearIn(pivot * CFrame.new(at + Vector3.new(0, HIGH / 2, 0)), whole + Vector3.new(0, HIGH, 0), ignore) then
                return false
            end
        end
    end
    return true
end

-- One of the player's own, not `but`, that can be used without anybody sitting in it yet: empty, upright, at rest, nobody in it, and with nothing over or against it. Those that
-- stand alone come first.
local latest = nil -- the truck that was used last
function Truck.find(from, but)
    if type(isnetworkowner) ~= "function" then
        return nil
    end
    local items, found = Workspace:FindFirstChild("PlayerModels"), {}
    for _, model in ipairs(items and items:GetChildren() or {}) do
        local seat, owner, main = model:FindFirstChild("DriveSeat"), model:FindFirstChild("Owner"), model:FindFirstChild("Main")
        if model ~= but and seat and owner and owner.Value == Players.LocalPlayer and main and main:IsA("BasePart") and not main.Anchored and seat:IsA("VehicleSeat") and not seat.Occupant
            and model:GetPivot().UpVector.Y > 0.995 and main.AssemblyLinearVelocity.Magnitude < 0.5 then
            table.insert(found, { model = model, seat = seat, away = (main.Position - from).Magnitude })
        end
    end
    table.sort(found, function(a, b) -- the one of last time first
        local x, y = a.model == latest, b.model == latest
        return x and not y or x == y and a.away < b.away
    end)
    local all = things()
    local second = nil
    for index, one in ipairs(found) do
        local truck = build(one.model, one.seat, all)
        if truck then
            local half = (truck.most - truck.least) / 2
            local look = truck.home.LookVector * Vector3.new(1, 0, 1)
            local ignore = { one.model, Players.LocalPlayer.Character }
            local middle = truck.home * truck.middle + Vector3.new(0, HIGH / 2 + 1, 0)
            local alone = clearIn(CFrame.lookAt(middle, middle + look), Vector3.new((half.X + ALONE) * 2, HIGH + half.Y * 2, (half.Z + ALONE) * 2), ignore)
            if alone then
                latest = one.model
                return truck
            elseif not second and lifts(one.model, ignore) then
                second = truck
            end
        end
        if index % 8 == 0 then
            task.wait()
        end
    end
    return second
end

--[[
    Flying it. The server moves a truck along the straight line from one place that it is told of to the next, through whatever stands there: that pushed eight parked trucks
    (live). So: straight up, across high above everything, straight down; low only when nothing of anybody's is between. wait(seconds) is called at every corner.

        local pilot = Truck.pilot(body, truck, { Mine = { [model] = true }, Wait = fn })
        pilot.Over(position) -> true        upside down right over that position; false and the part: something of somebody's is in the way there, and it stays where it is
        pilot.To(pivot)                     to any pivot, high
        pilot.Home()
        pilot.Frame()                       the pivot it was put to last
    Truck.room(truck, pivot, mine)          nothing of anybody's (but `mine`) where it would stand there, nor over it
]]
function Truck.pilot(body, truck, options)
    options = options or {}
    local wait = options.Wait or task.wait
    local half = (truck.most - truck.least) / 2
    local room = Vector3.new(half.X + SIDE, 0, half.Z + SIDE)
    local ignore = { truck.model, Players.LocalPlayer.Character, body.Copy }
    local top = truck.home.Position.Y + HIGH
    local at, frame = nil, truck.home -- over which position; the pivot it was put to last
    local pilot = {}

    local function put(pivot)
        frame = pivot
        body.Put(pivot)
    end
    local function high(pivot)
        put(frame.Rotation + Vector3.new(frame.X, math.max(top, frame.Y), frame.Z))
        wait(CORNER)
        put(pivot.Rotation + Vector3.new(pivot.X, math.max(top, pivot.Y), pivot.Z))
        wait(CORNER)
        put(pivot)
    end
    function pilot.Over(position)
        local pivot = Truck.above(truck, position)
        if at and (at - position).Magnitude < 0.5 then
            return true
        elseif at and ((at - position) * Vector3.new(1, 0, 1)).Magnitude < 0.5 then
            put(pivot)
            at = position
            return true
        end
        local lift = Vector3.new(0, 0.3, 0)
        local free, what = clear(position - room + lift, position + room + Vector3.new(0, HIGH, 0), ignore, options.Mine)
        if not free then
            return false, what
        end
        if at and (at - position).Magnitude < LOW and clear(at:Min(position) - room + lift, at:Max(position) + room + Vector3.new(0, half.Y * 2 + 2, 0), ignore, options.Mine) then
            put(pivot)
        else
            high(pivot)
        end
        at = position
        return true
    end
    function pilot.To(pivot)
        high(pivot)
        at = nil
    end
    function pilot.Home()
        if frame ~= truck.home then
            high(truck.home)
            at = nil
        end
    end
    function pilot.At()
        return at
    end
    function pilot.Frame()
        return frame
    end
    return pilot
end

function Truck.room(truck, pivot, mine)
    local size = truck.most - truck.least
    local middle = pivot * truck.middle + Vector3.new(0, HIGH / 2, 0)
    return clearIn(pivot.Rotation + middle, Vector3.new(size.X + 1, size.Y + HIGH, size.Z + 1), { truck.model, Players.LocalPlayer.Character }, mine)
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
