--[[
    Features/Fly.lua
    Flies where the camera looks. The stick of a phone and W A S D both arrive as Humanoid.MoveDirection, so one way of steering does
    for both: forward along the camera's look (up or down with it), sideways along its right. Space or the jump button goes up,
    Left Ctrl down. fly.speed studs a second.

        Fly.setEnabled(on)

    A new character flies on. Not while sitting: the vehicle would come along.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local FORCE = Vector3.new(1, 1, 1) * 1e9
local UP = Vector3.new(0, 1, 0)

local Fly = {}
local connection = nil
local root, human, push, turn = nil, nil, nil, nil

local function land()
    for _, mover in ipairs({ push, turn }) do
        mover:Destroy()
    end
    if push and root and root.Parent then
        root.AssemblyLinearVelocity = Vector3.zero -- it drops from here, it is not thrown
    end
    if push and human and human.Parent then
        human.PlatformStand = false
        human:ChangeState(Enum.HumanoidStateType.Freefall)
    end
    root, human, push, turn = nil, nil, nil, nil
end

local function lift(newRoot, newHuman)
    root, human = newRoot, newHuman
    push = Instance.new("BodyVelocity")
    push.Name = "ToTFly"
    push.MaxForce = FORCE
    push.Velocity = Vector3.zero
    push.Parent = root
    turn = Instance.new("BodyGyro")
    turn.Name = "ToTFlyTurn"
    turn.MaxTorque = FORCE
    turn.P = 20000
    turn.D = 500
    turn.CFrame = root.CFrame
    turn.Parent = root
end

local function rise()
    local up = human.Jump and 1 or 0
    if not UserInputService:GetFocusedTextBox() then
        up = UserInputService:IsKeyDown(Enum.KeyCode.Space) and 1 or up
        up -= UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) and 1 or 0
    end
    return up
end

-- The direction to fly (at most 1 long) and the flat one to face. wish: Humanoid.MoveDirection; up: -1, 0 or 1.
function Fly.way(camera, wish, up)
    local look, right = camera.LookVector, camera.RightVector
    local flat = Vector3.new(look.X, 0, look.Z)
    if flat.Magnitude < 0.01 then -- looking straight up or down: ahead is where the top of the screen points
        flat = Vector3.new(camera.UpVector.X, 0, camera.UpVector.Z) * (look.Y > 0 and -1 or 1)
    end
    flat = flat.Unit
    local way = look * wish:Dot(flat) + right * wish:Dot(right) + UP * up
    return way.Magnitude > 1 and way.Unit or way, flat
end

local function step()
    local character = Players.LocalPlayer.Character
    local nowRoot = character and character:FindFirstChild("HumanoidRootPart")
    local nowHuman = character and character:FindFirstChildOfClass("Humanoid")
    if not (nowRoot and nowHuman) or nowHuman.Health <= 0 or nowHuman.SeatPart then
        if push then
            land()
        end
        return
    end
    if nowRoot ~= root or not push.Parent then
        if push then
            land()
        end
        lift(nowRoot, nowHuman)
    end
    human.PlatformStand = true

    local way, flat = Fly.way(Workspace.CurrentCamera.CFrame, human.MoveDirection, rise())
    push.Velocity = way * Config.get("fly.speed")
    turn.CFrame = CFrame.lookAt(Vector3.zero, flat)
end

function Fly.setEnabled(on)
    if on and not connection then
        connection = RunService.RenderStepped:Connect(step)
    elseif not on and connection then
        connection:Disconnect()
        connection = nil
        land()
    end
end

return Fly
