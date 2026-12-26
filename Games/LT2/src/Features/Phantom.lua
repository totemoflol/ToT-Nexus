--[[
    Features/Phantom.lua
    While the real character is needed somewhere else, the player goes on with a phantom: a see-through double on this client only, with the camera
    on it. It walks and jumps with the usual controls. Others see the real character.

        local phantom = Phantom.start()      nil when there is no character, or it sits in a vehicle (and why)
        Phantom.busy()                       whether one is out: there is only one character
        phantom.Put(cframe)                  where the real character is held from now on
        Phantom.start(truck, beside)         the character stays in that truck (Game/Truck.lua) and Put moves the truck; the phantom starts at `beside`
        phantom.PutBody(cframe)              so that the character is there, also in the truck
        phantom.ForBody(cframe)              what Put needs for that
        phantom.Board(truck) -> true         started on foot: the real character gets into that truck (Truck.find) in about 0.2 s, Put moves the truck from then on
        phantom.Leave(anyway) -> true        (anyway: also out of one that the player sat in) puts it back exactly where it stood and gets out; Put moves the character again
        phantom.Alive() -> the real character is there and healthy
        phantom.Stop()                       the real character comes to where the phantom is; a truck goes back to where it stood

    LocalPlayer.Character stays the real one: the game's scripts hang on it. The controls move the real humanoid as always; what it is told
    (MoveDirection, Jump) is handed on to the phantom, and the real body is held where it was put.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Truck = require("Game/Truck")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local SEE_THROUGH = 0.45
local SEATED, UP = 2, 2 -- s to get into a truck and out of it
local SIT_AGAIN = 0.25 -- s
local PARKED = 0.2 -- s that a truck is held at its place before it is left: what the server knows last counts
local LEAP = 25 -- studs in one frame that nobody walks
local ANIMATIONS = { idle = "idle", walk = "walk", fall = "fall" } -- the values in the character's Animate script

local Phantom = {}
local active = false

local function double(character)
    local before = character.Archivable
    character.Archivable = true
    local copy = character:Clone()
    character.Archivable = before
    if not copy then
        return nil
    end
    copy.Name = "ToTPhantom"
    for _, object in ipairs(copy:GetDescendants()) do
        if object:IsA("LuaSourceContainer") or object:IsA("Tool") or object:IsA("BodyMover") or object:IsA("Sound") or object:IsA("ForceField") then
            object:Destroy()
        elseif object:IsA("BasePart") then
            object.Anchored = false
            if object.Transparency < 1 then
                object.Transparency = math.max(object.Transparency, SEE_THROUGH)
            end
            object.CanTouch = false -- nothing in the game may take it for a player
        elseif object:IsA("JointInstance") then
            -- the grip of a tool that was put away a moment ago still names that tool's handle: with it the phantom hung on the real one's hand (live)
            local one, other = object.Part0, object.Part1
            if object.Name == "RightGrip" or one and not one:IsDescendantOf(copy) or other and not other:IsDescendantOf(copy) then
                object:Destroy()
            end
        end
    end
    local human = copy:FindFirstChildOfClass("Humanoid")
    if human then
        human.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
        human.BreakJointsOnDeath = false
    end
    return copy
end

local function animations(character, human)
    local script = character:FindFirstChild("Animate")
    local animator = human:FindFirstChildOfClass("Animator")
    if not animator then
        animator = Instance.new("Animator")
        animator.Parent = human
    end
    local tracks = {}
    for name, value in pairs(ANIMATIONS) do
        local folder = script and script:FindFirstChild(value)
        local animation = folder and folder:FindFirstChildOfClass("Animation")
        local ok, track = pcall(function()
            return animation and animator:LoadAnimation(animation)
        end)
        tracks[name] = ok and track or nil
    end
    return tracks
end

function Phantom.busy()
    return active
end

function Phantom.start(truck, beside)
    local player = Players.LocalPlayer
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local human = character and character:FindFirstChildOfClass("Humanoid")
    if not (root and human) or human.Health <= 0 then
        return nil, "You have no character right now"
    elseif human.SeatPart and not truck then
        return nil, "Get out of the vehicle first, or switch Truck Buy on"
    elseif active then
        return nil, "Your character is busy with something else"
    end
    active = true
    local self = {}
    local held = truck and truck.home or root.CFrame
    local seated = truck and truck.home:ToObjectSpace(root.CFrame) -- the character in the truck
    local changing, boarded = false, false -- getting in or out; in a truck that it got into by itself
    local jumping = human:GetStateEnabled(Enum.HumanoidStateType.Jumping)
    local solid = {} -- part of the real character -> it was solid
    local touching = {} -- ... -> it could touch
    local camera = Workspace.CurrentCamera
    local copy = double(character)
    local body = copy and copy:FindFirstChildOfClass("Humanoid")
    local copyRoot = copy and copy:FindFirstChild("HumanoidRootPart")
    if copy and not (body and copyRoot) then
        copy:Destroy()
        copy = nil
    end
    local tracks, playing = {}, nil
    if copy then
        copy.Parent = Workspace
        body.Sit = false
        copyRoot.CFrame = truck and beside or root.CFrame
        tracks = animations(character, body)
        camera.CameraSubject = body
    end

    local function play(name)
        if playing ~= name then
            if playing and tracks[playing] then
                tracks[playing]:Stop(0.15)
            end
            playing = name
            if tracks[name] then
                tracks[name]:Play(0.15)
            end
        end
    end
    -- Never where the real one is: a joint to something outside would drag it along, whoever makes it.
    local last = copyRoot and copyRoot.CFrame
    local function free()
        if (copyRoot.Position - last.Position).Magnitude > LEAP then
            local tied = false
            for _, part in ipairs(copy:GetDescendants()) do
                if part:IsA("BasePart") then
                    for _, joint in ipairs(part:GetJoints()) do
                        if not joint:IsDescendantOf(copy) or joint.Name == "RightGrip" then
                            joint:Destroy()
                            tied = true
                        end
                    end
                end
            end
            if tied then
                copyRoot.CFrame = last
                copyRoot.AssemblyLinearVelocity = Vector3.zero
            end
        end
        last = copyRoot.CFrame
    end
    local mover = truck and truck.model.Main.AssemblyRootPart
    if not truck then -- over a truck's load it brushed a seat, sat down, and its weight rolled the truck half a stud (live)
        human:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
    end
    if truck then
        human:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
        human:SetStateEnabled(Enum.HumanoidStateType.Jumping, false) -- a jump of the phantom would throw the real one out of its seat
    end
    local function hold()
        if changing then
            return
        elseif truck then
            if human.SeatPart == truck.seat then
                if held == truck.home then
                    Truck.settle(truck)
                    return
                end
                truck.model:PivotTo(held)
                mover.AssemblyLinearVelocity = Vector3.zero
                mover.AssemblyAngularVelocity = Vector3.zero
            end
            return
        end
        if human.SeatPart then -- the server sat it down somewhere: moved now it would take that truck along
            human:ChangeState(Enum.HumanoidStateType.Jumping)
            return
        end
        root.CFrame = held
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
    local links = {
        RunService.Stepped:Connect(function()
            for _, part in ipairs(character:GetChildren()) do -- it must not push the goods off the shelves
                if part:IsA("BasePart") and part.CanCollide then
                    solid[part] = true
                    part.CanCollide = false
                end
                if part:IsA("BasePart") and part.CanTouch and not truck and not changing then
                    touching[part] = true
                    part.CanTouch = false
                end
            end
            hold()
        end),
        RunService.Heartbeat:Connect(hold),
        RunService.RenderStepped:Connect(function()
            if not copy or not copy.Parent then
                return
            end
            free()
            body.WalkSpeed, body.JumpPower = human.WalkSpeed, human.JumpPower
            body:Move(human.MoveDirection, false)
            if human.Jump then
                body.Jump = true
            end
            if camera.CameraSubject ~= body and camera.CameraType == Enum.CameraType.Custom then
                camera.CameraSubject = body
            end
            local moving = human.MoveDirection.Magnitude > 0.1
            play(body.FloorMaterial == Enum.Material.Air and "fall" or moving and "walk" or "idle")
        end),
        UserInputService.JumpRequest:Connect(function()
            if copy then
                body.Jump = true
            end
        end),
    }

    local function there()
        return (not truck or human.SeatPart == truck.seat) and root.Parent ~= nil and human.Health > 0 and player.Character == character
    end
    function self.Put(cframe)
        if not links then
            return -- over: whoever still carries something does not move the player any more
        end
        held = cframe
        hold()
    end
    function self.ForBody(cframe)
        return truck and cframe * seated:Inverse() or cframe
    end
    function self.PutBody(cframe)
        self.Put(self.ForBody(cframe))
    end
    local function stand()
        human:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
        human.Sit = false
        human:ChangeState(Enum.HumanoidStateType.Jumping)
    end
    function self.Board(other)
        if truck or not links or not there() then
            return false
        end
        changing = true
        human:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
        root.CFrame = other.seat.CFrame * CFrame.new(0, 2.5, 0)
        root.AssemblyLinearVelocity = Vector3.zero
        other.seat:Sit(human)
        local began, asked = os.clock(), os.clock()
        local wheel = other.model.Main.AssemblyRootPart or other.model.Main
        while links and there() and (human.SeatPart ~= other.seat or not isnetworkowner(wheel)) and os.clock() - began < SEATED do
            if human.SeatPart == nil and os.clock() - asked > SIT_AGAIN then
                asked = os.clock()
                root.CFrame = other.seat.CFrame * CFrame.new(0, 2.5, 0)
                other.seat:Sit(human)
            end
            task.wait()
        end
        if not links then
            return false
        elseif human.SeatPart ~= other.seat or not isnetworkowner(wheel) then
            if human.SeatPart then
                stand()
                task.wait(SIT_AGAIN)
            end
            human:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
            changing = false
            return false
        end
        human:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
        truck, boarded, mover = other, true, wheel
        seated = other.model:GetPivot():ToObjectSpace(root.CFrame)
        held, changing = other.home, false
        return true
    end
    function self.Leave(anyway)
        if not (truck and (boarded or anyway) and links) then
            return false
        end
        held = truck.home
        task.wait(PARKED)
        if not links then
            return false
        end
        local was, began = truck, os.clock()
        Truck.settle(was)
        changing = true
        repeat
            stand()
            task.wait()
        until not human.SeatPart or os.clock() - began > UP or not links
        if not links or human.SeatPart then
            changing = false
            return false
        end
        truck, boarded = nil, false
        held = CFrame.new(was.home.Position + Vector3.new(0, 16, 0))
        human:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
        changing = false
        hold()
        return true
    end
    function self.Alive()
        return links ~= nil and there()
    end
    function self.Stop()
        if not links then
            return
        end
        for _, link in ipairs(links) do
            link:Disconnect()
        end
        links, active = nil, false
        local place = copy and copyRoot.Parent and copyRoot.Position.Y > Workspace.FallenPartsDestroyHeight + 50 and copyRoot.CFrame or self.Home
        if there() and not truck and not human.SeatPart then
            root.CFrame = place -- away from any seat before it can touch again
        end
        for part in pairs(solid) do
            if part.Parent then
                part.CanCollide = true
            end
        end
        for part in pairs(touching) do
            if part.Parent then
                part.CanTouch = true
            end
        end
        -- Always, whatever it was before: with it off a player gets into a truck but not properly out again, SeatPart stays set (live). The game never switches it off.
        human:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
        if truck then
            human:SetStateEnabled(Enum.HumanoidStateType.Jumping, jumping or boarded)
            if there() then
                Truck.settle(truck)
                if boarded then -- it was not the player who sat down there
                    stand()
                    task.spawn(function()
                        local over = os.clock() + UP
                        repeat
                            task.wait()
                        until not human.SeatPart or os.clock() > over
                        if not human.SeatPart and root.Parent then -- earlier it would drag the truck along (live)
                            root.CFrame = place
                            root.AssemblyLinearVelocity = Vector3.zero
                        end
                    end)
                end
            end
            camera.CameraSubject = human
        elseif there() then
            if not human.SeatPart then
                root.CFrame = place
                root.AssemblyLinearVelocity = Vector3.zero
            end
            camera.CameraSubject = human
        end
        if copy then
            copy:Destroy()
        end
        -- every tool drawn meanwhile left its grip on the arm
        local arm = character:FindFirstChild("Right Arm") or character:FindFirstChild("RightHand")
        if arm and not character:FindFirstChildOfClass("Tool") then
            for _, joint in ipairs(arm:GetChildren()) do
                if joint:IsA("JointInstance") and joint.Name == "RightGrip" then
                    joint:Destroy()
                end
            end
        end
    end
    self.Home, self.Copy = root.CFrame, copy
    return self
end

return Phantom
