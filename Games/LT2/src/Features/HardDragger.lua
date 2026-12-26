--[[
    Features/HardDragger.lua
    Hard Dragger (Player tab): what the player drags with the game's own dragger follows at once, however heavy it is.

    Read live 2026-12-25 (PlayerGui.ItemDraggingGUI.Dragger): while something is dragged the game puts its part "Dragger" into workspace, welded
    to the item (Weld.Part1), with a BodyPosition (maxForce 17000, D 800) and a BodyGyro (maxTorque 200, P 1200, D 140). Those are made stronger here, fitting
    the item's weight, and put back when it is let go. What may be dragged stays the game's decision (permissions, reach of 11 studs).

        HardDragger.setEnabled(on)
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local STIFF = 700 -- pull for each stud off, per unit of mass: gravity then sags it by 0.3 studs
local QUICK = 4 -- times the game's own pull for light things: at its own they lag about 0.4 s behind (live)
local DAMP = 0.8 -- 1 would be: no swinging at all
local TURN_MASS = 8 -- the mass the game's own turning force is about right for

local HardDragger = {}
local connection = nil
local current, before, weight = nil, nil, nil -- the dragger being used, its own values, the mass they were set for

local PROPERTIES = { BodyPosition = { "MaxForce", "P", "D" }, BodyGyro = { "MaxTorque", "P", "D" } }

local function putBack()
    for object, values in pairs(before or {}) do
        for name, value in pairs(values) do
            object[name] = value
        end
    end
    current, before, weight = nil, nil, nil
end

local function remember(object)
    local values = {}
    for _, name in ipairs(PROPERTIES[object.ClassName]) do
        values[name] = object[name]
    end
    before[object] = values
    return values
end

local function step()
    local dragger = Workspace:FindFirstChild("Dragger")
    local pull = dragger and dragger:FindFirstChildOfClass("BodyPosition")
    local weld = dragger and dragger:FindFirstChildOfClass("Weld")
    local part = weld and weld.Part1
    if not (pull and part) then
        if current then
            putBack()
        end
        return
    end
    local mass = part.AssemblyMass
    if current == dragger and weight == mass then
        return
    end
    putBack()
    current, before, weight = dragger, {}, mass
    local own = remember(pull)
    pull.MaxForce = Vector3.one * math.huge
    pull.P = math.max(own.P * QUICK, mass * STIFF)
    pull.D = math.max(own.D, 2 * DAMP * math.sqrt(pull.P * mass))
    local gyro = dragger:FindFirstChildOfClass("BodyGyro")
    if gyro then
        local turn = remember(gyro)
        local factor = math.max(1, mass / TURN_MASS)
        gyro.MaxTorque = turn.MaxTorque * factor * 10
        gyro.P = turn.P * factor
        gyro.D = turn.D * factor
    end
end

function HardDragger.setEnabled(on)
    if on and not connection then
        connection = RunService.Heartbeat:Connect(step)
    elseif not on and connection then
        connection:Disconnect()
        connection = nil
        putBack()
    end
end

return HardDragger
