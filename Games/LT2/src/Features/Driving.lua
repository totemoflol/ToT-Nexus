--[[
    Features/Driving.lua
    The vehicle the player drives: Truck Speed, Tokyo Drift and Flip (Vehicle tab).

        Driving.start()                 follows the settings vehicle.fast, vehicle.speed, vehicle.drift, vehicle.driftangle
        Driving.flip() -> true, or false and why        the one that is driven, else the nearest of the player's own
        Driving.tipped() -> model or nil                one that lies on its side or roof, driven or close by
        Driving.now = { driving, speed, top, angle, sliding }    studs a second, degrees; for the tab
        Driving.stop()

    Speed: Configuration.MaxSpeed times a factor, on this client; the game's own script does the rest (Game/Vehicles.lua). Put back when the player gets out.
    Live 2026-12-26 (a Pickup1 on flat ground): 64, 128, 192 studs a second at 1, 2, 3 times, 225 and rising at 5; it stayed on its wheels in full curves.
    Drift: taking the grip off the rear wheels alone makes it spin round (6 rad/s, live). So while it slides all wheels lose their grip and the direction is given:
    the way it goes turns with the steering, and the truck is held at the drift angle to it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Items = require("Game/Items")
local Phantom = require("Features/Phantom")
local Vehicles = require("Game/Vehicles")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SPIN = 35 -- the game's own: rad/s for each unit of MaxSpeed
local FROM, UNTIL = 24, 12 -- studs a second: it begins to slide above, and stops below
local STEER, STRAIGHT = 0.35, 0.1 -- how far the wheel has to be turned; from where on it counts as let go
local ENDED = math.rad(7) -- close enough to straight again
local HANDS = 0.14 -- s that the steering takes
local PULL, TURN = 110, 1.35 -- studs/s^2 to the side at most, and rad/s
local HOLD, YAW = 4.5, 3.4 -- how hard the angle is held; rad/s at most
local KEEP, PUSH, ROLL, BRAKE = 0.94, 45, 14, 70 -- share of the top speed in a slide; studs/s^2 with throttle, without, and against it
local SLIPPERY = 0.02
local GROUND = 6 -- studs under it
local NEAR = 40 -- studs to one that is to be flipped
local TIPPED = 0.45 -- of being upright
local GRANT = 1.5 -- s to get hold of one that nobody drives
local LIFT = 2.5 -- studs over where it lay
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local Driving = { now = { driving = false, speed = 0, top = 0, angle = 0, sliding = false } }
local car, slide, links = nil, nil, {}

local function flat(vector)
    return Vector3.new(vector.X, 0, vector.Z)
end

local function bodies()
    local list = {}
    for _, part in ipairs(car.model:GetDescendants()) do
        if part:IsA("BasePart") and (part.AssemblyRootPart == part or part.AssemblyRootPart == nil) then
            table.insert(list, part)
        end
    end
    return list
end

-- Smoke and black marks at the rear wheels. Only on this client.
local function effects()
    local made, smoke, marks = {}, {}, {}
    for _, wheel in ipairs(car.rear) do
        local at = car.main.CFrame:PointToObjectSpace(wheel.Position)
        local low = at.Y - math.max(wheel.Size.Y, wheel.Size.Z) / 2 + 0.08
        local function point(x)
            local attachment = Instance.new("Attachment")
            attachment.Name = "ToTDrift"
            attachment.Position = Vector3.new(x, low, at.Z)
            attachment.Parent = car.main
            table.insert(made, attachment)
            return attachment
        end
        local middle, left, right = point(at.X), point(at.X - 0.7), point(at.X + 0.7)
        local puff = Instance.new("ParticleEmitter")
        puff.Texture = SMOKE
        puff.Color = ColorSequence.new(Color3.fromRGB(225, 225, 225))
        puff.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
        puff.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 8) })
        puff.Lifetime = NumberRange.new(0.8, 1.5)
        puff.Speed = NumberRange.new(2, 5)
        puff.SpreadAngle = Vector2.new(35, 35)
        puff.Rotation = NumberRange.new(0, 360)
        puff.LightInfluence = 1
        puff.Rate = 45
        puff.Enabled = false
        puff.Parent = middle
        local mark = Instance.new("Trail")
        mark.Attachment0, mark.Attachment1 = left, right
        mark.Color = ColorSequence.new(Color3.fromRGB(20, 20, 20))
        mark.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
        mark.Lifetime = 5
        mark.MinLength = 0.3
        mark.LightInfluence = 1
        mark.Enabled = false
        mark.Parent = car.main
        table.insert(made, mark)
        table.insert(smoke, puff)
        table.insert(marks, mark)
    end
    return {
        Set = function(on)
            for _, list in ipairs({ smoke, marks }) do
                for _, object in ipairs(list) do
                    object.Enabled = on
                end
            end
        end,
        Destroy = function()
            for _, object in ipairs(made) do
                object:Destroy()
            end
        end,
    }
end

local function endSlide()
    if not slide then
        return
    end
    for part, before in pairs(slide.grip) do
        if part.Parent then
            part.CustomPhysicalProperties = before or nil
        end
    end
    if car and car.effects then
        car.effects.Set(false)
    end
    slide = nil
end

local function leave()
    if not car then
        return
    end
    endSlide()
    if car.effects then
        car.effects.Destroy()
        car.effects = nil
    end
    if car.top.Parent and car.written and car.top.Value == car.written then
        car.top.Value = car.stock
    end
    car.written = nil
    car = nil
end

local function speedStep()
    local wanted = car.stock * (Config.get("vehicle.fast") and Config.get("vehicle.speed") or 1)
    if car.written and math.abs(car.top.Value - car.written) > 1e-4 then -- the game wrote a new one
        car.stock, car.written = car.top.Value, nil
        return
    end
    if math.abs(car.top.Value - wanted) > 1e-4 then
        car.top.Value = wanted
        car.written = car.top.Value
    end
end

local function hands()
    local throttle, steering = 0, 0
    local power, steer = car.power[1], car.steer[1]
    if power and power.hinge.Parent and car.top.Value > 0 then
        throttle = power.hinge.AngularVelocity / (car.top.Value * power.way * SPIN)
    end
    if steer and steer.motor.Parent then
        steering = steer.motor.DesiredAngle / (car.angle * steer.way)
    end
    return math.clamp(throttle, -1, 1), math.clamp(steering, -1, 1)
end

local function grounded()
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { car.model, Players.LocalPlayer.Character }
    params.RespectCanCollide = true
    return Workspace:Raycast(car.main.Position, -car.main.CFrame.UpVector * GROUND, params) ~= nil
end

local function turned(from, to) -- from one direction to another, as seen from above, against the clock
    return math.atan2(from.Z * to.X - from.X * to.Z, from:Dot(to))
end

local function driftStep(dt)
    local main = car.main
    local velocity = main.AssemblyLinearVelocity
    local across = flat(velocity)
    local speed = across.Magnitude
    local heading = flat(main.CFrame.LookVector)
    local now = Driving.now
    now.speed, now.angle, now.sliding = speed, 0, false
    now.top = car.top.Value * SPIN * (car.wheels[1] and math.max(car.wheels[1].Size.Y, car.wheels[1].Size.Z) / 2 or 1.6)
    local may = Config.get("vehicle.drift") and not Phantom.busy() and main.CFrame.UpVector.Y > 0.6 and heading.Magnitude > 0.1
        and (type(isnetworkowner) ~= "function" or isnetworkowner(main.AssemblyRootPart or main)) and grounded()
    if not may then
        endSlide()
        return
    end
    heading = heading.Unit
    local throttle, steering = hands()
    if not slide then
        if speed < FROM or math.abs(steering) < STEER or across.Unit:Dot(heading) < 0.7 or Vehicles.hitched(car.model) then
            return
        end
        slide = { grip = {}, hand = 0, speed = speed, way = across.Unit, bodies = bodies() }
        for _, wheel in ipairs(car.wheels) do
            slide.grip[wheel] = wheel.CustomPhysicalProperties or false
            wheel.CustomPhysicalProperties = PhysicalProperties.new(wheel.CurrentPhysicalProperties.Density, SLIPPERY, 0, 100, 1)
        end
        car.effects = car.effects or effects()
        car.effects.Set(true)
    end
    if speed < slide.speed * 0.6 then -- it hit something
        slide.speed = speed
        slide.way = speed > 1 and across.Unit or heading
    end
    slide.hand += (steering - slide.hand) * math.min(dt / HANDS, 1)
    local left = -slide.hand -- D (1) turns to the right
    local most = math.rad(Config.get("vehicle.driftangle"))
    if throttle < -0.1 then
        slide.speed -= BRAKE * dt
    elseif throttle > 0.1 then
        local goal = now.top * KEEP * throttle
        slide.speed += math.clamp(goal - slide.speed, -ROLL * dt, PUSH * dt)
    else
        slide.speed -= ROLL * dt
    end
    local path = left * math.min(TURN, PULL / math.max(slide.speed, 1))
    slide.way = (CFrame.Angles(0, path * dt, 0) * slide.way).Unit
    local angle = turned(heading, slide.way)
    if slide.speed < UNTIL or math.abs(steering) < STRAIGHT and math.abs(angle) < ENDED then
        endSlide()
        return
    end
    local yaw = math.clamp(path + HOLD * (angle + left * most), -YAW, YAW)
    now.angle, now.sliding = math.deg(math.abs(angle)), true
    local to = slide.way * slide.speed
    local centre = main.AssemblyCenterOfMass
    for _, part in ipairs(slide.bodies) do
        if part.Parent then
            local arm = flat(part.AssemblyCenterOfMass - centre)
            local own = to + Vector3.new(0, yaw, 0):Cross(arm)
            part.AssemblyLinearVelocity = Vector3.new(own.X, part.AssemblyLinearVelocity.Y, own.Z)
        end
    end
    local spin = main.AssemblyAngularVelocity
    main.AssemblyAngularVelocity = Vector3.new(spin.X, yaw, spin.Z)
end

local function step(dt)
    local driven = Vehicles.driven()
    Driving.now.driving = driven ~= nil
    if car and (not driven or driven ~= car) then
        leave()
    end
    if not driven then
        Driving.now.speed, Driving.now.sliding = 0, false
        return
    end
    car = driven
    speedStep()
    if car then
        driftStep(math.min(dt, 0.1))
    end
end

local function own()
    local driven = Vehicles.driven()
    return driven and driven.model
end

function Driving.tipped()
    local model = own()
    if model then
        return model:GetPivot().UpVector.Y < TIPPED and model or nil
    end
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local best, least = nil, NEAR
    for _, vehicle in ipairs(root and Vehicles.mine() or {}) do
        local pivot = vehicle:GetPivot()
        local away = (pivot.Position - root.Position).Magnitude
        if away < least and pivot.UpVector.Y < TIPPED then
            best, least = vehicle, away
        end
    end
    return best
end

function Driving.flip()
    local model, driving = own(), true
    if Phantom.busy() then
        return false, "Your character is busy with something else"
    elseif not model then
        model, driving = Driving.tipped(), false
        if not model then
            return false, "Sit in a vehicle, or stand near one of yours that has tipped over"
        end
    end
    local main = model.Main
    if not driving and type(isnetworkowner) == "function" then
        local over = os.clock() + GRANT
        while not isnetworkowner(main.AssemblyRootPart or main) do
            if os.clock() > over then
                return false, "The game does not hand it over. Go closer, or sit in it"
            end
            Items.ask(model)
            task.wait(0.1)
        end
    end
    endSlide()
    local pivot = model:GetPivot()
    local look = flat(pivot.LookVector)
    look = look.Magnitude > 0.05 and look.Unit or flat(pivot.UpVector).Magnitude > 0.05 and flat(pivot.UpVector).Unit or Vector3.new(0, 0, -1)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { model, Players.LocalPlayer.Character }
    params.RespectCanCollide = true
    local ground = Workspace:Raycast(pivot.Position + Vector3.new(0, 6, 0), Vector3.new(0, -30, 0), params)
    local at = Vector3.new(pivot.X, (ground and ground.Position.Y or pivot.Y) + LIFT, pivot.Z)
    model:PivotTo(CFrame.lookAt(at, at + look))
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.AssemblyLinearVelocity, part.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
        end
    end
    return true
end

function Driving.start()
    if #links == 0 then
        table.insert(links, RunService.Heartbeat:Connect(step))
    end
end

function Driving.stop()
    for _, link in ipairs(links) do
        link:Disconnect()
    end
    links = {}
    leave()
end

return Driving
