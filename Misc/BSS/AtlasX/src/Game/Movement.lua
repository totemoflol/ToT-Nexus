--[[
    Game/Movement.lua
    Moves the character. Two modes, like Atlas's `vars.movement`:

      Tween  moves the character the way Atlas does (readable Atlas handlers
             17, 186 and 271): an AlignPosition + AlignOrientation on the
             HumanoidRootPart's RootAttachment (OneAttachment,
             Responsiveness 200, unlimited force, MaxVelocity =
             vars.tweenspeed * 10 studs/s, tweenspeed clamped to 1-12
             unless _G.unlocktween), the Humanoid in the Physics state and
             collisions off while moving (Atlas "tweennoclip"), Freefall
             once within 4 studs. It is physics-driven, so it speeds up and
             settles like Atlas's instead of sliding at a fixed rate.
             Route (handler 186): when the straight line to the target
             passes through workspace.Cave, Atlas first goes to Mountain
             Top Field (25+ bees; its FlowerZones part 148 studs lower) or
             above Spider Field (60 studs higher), then to the target. That
             is what stops the game sending you back on the way to fields
             such as Pineapple Patch.
      Walk   uses Humanoid:MoveTo, re-issued every 2 s (Roblox drops MoveTo
             after 8 s) and jumps when stuck.

    Only one movement runs at a time; starting a new one or calling
    Movement.stop() cancels the current one.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Config = require("Configuration/ConfigManager")
local Player = require("Game/Player")
local Hive = require("Game/Hive")

local Movement = {}

local generation = 0
local noclipConnection = nil
local savedCollisions = setmetatable({}, { __mode = "k" })

local ARRIVE_DISTANCE = 4 -- [Atlas] handler 17: Freefall within 4 studs

local function humanoidState(state)
    local humanoid = Player.humanoid()
    if humanoid then
        pcall(function()
            humanoid:ChangeState(state)
        end)
    end
end

local function clearMovers(root)
    if not root then
        return
    end
    for _, child in ipairs(root:GetChildren()) do
        if child:IsA("AlignPosition") or child:IsA("AlignOrientation") then
            child:Destroy()
        end
    end
end

local function setNoclip(enabled)
    if enabled then
        if noclipConnection then
            return
        end
        noclipConnection = Services.RunService.Stepped:Connect(function()
            local character = Player.character()
            if not character then
                return
            end
            for _, part in ipairs(character:GetDescendants()) do
                if part:IsA("BasePart") and part.CanCollide then
                    if savedCollisions[part] == nil then
                        savedCollisions[part] = true
                    end
                    part.CanCollide = false
                end
            end
        end)
    elseif noclipConnection then
        noclipConnection:Disconnect()
        noclipConnection = nil
        for part in pairs(savedCollisions) do
            if part.Parent then
                part.CanCollide = true
            end
        end
        table.clear(savedCollisions)
    end
end

-- [Atlas] handler 271 (stop): remove the movers, collisions back on, Freefall.
local function clearTween()
    local hadMovers = noclipConnection ~= nil
    clearMovers(Player.root())
    setNoclip(false)
    if hadMovers then
        humanoidState(Enum.HumanoidStateType.Freefall)
    end
end

function Movement.stop()
    generation += 1
    clearTween()
    local humanoid = Player.humanoid()
    local root = Player.root()
    if humanoid and root then
        pcall(function()
            humanoid:MoveTo(root.Position)
        end)
    end
end

function Movement.isCurrent(token)
    return token == generation
end

-- [Atlas] handler 186: vars.tweenspeed is clamped to 1-12 (unless
-- _G.unlocktween is true) and the speed is tweenspeed * 10 studs/s.
function Movement.tweenSpeed()
    local setting = tonumber(Config.get("vars.tweenspeed")) or 8
    local okGlobals, globals = pcall(function()
        return _G
    end)
    local unlocked = okGlobals and type(globals) == "table" and rawget(globals, "unlocktween") == true
    setting = unlocked and math.max(setting, 1) or math.clamp(setting, 1, 12)
    return setting * 10
end

local function distance(a, b)
    return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

-- [Atlas] handler 186: the waypoint to use first when the straight line
-- from `from` to `to` passes through workspace.Cave, else nil.
function Movement.caveWaypoint(from, to)
    local cave = workspace:FindFirstChild("Cave")
    local zones = workspace:FindFirstChild("FlowerZones")
    if not cave or not zones then
        return nil
    end
    local ok, hit = pcall(function()
        local params = RaycastParams.new()
        params.FilterDescendantsInstances = { cave }
        params.FilterType = Enum.RaycastFilterType.Include
        return workspace:Raycast(from, to - from, params)
    end)
    if not ok or not hit then
        return nil
    end
    local bees = Hive.beeCount()
    local zone = zones:FindFirstChild(bees >= 25 and "Mountain Top Field" or "Spider Field")
    if not zone then
        return nil
    end
    return zone.Position + Vector3.new(0, bees >= 25 and -148 or 60, 0)
end

-- One straight AlignPosition move (Atlas handler 17 / 186).
local function glide(token, target, options, speed)
    local root = Player.root()
    if not root then
        return false
    end
    clearMovers(root)
    local attachment = root:FindFirstChild("RootAttachment")
    if not attachment then
        attachment = Instance.new("Attachment")
        attachment.Name = "RootAttachment"
        attachment.Parent = root
    end
    humanoidState(Enum.HumanoidStateType.Freefall)
    local align = Instance.new("AlignPosition")
    align.Name = "AtlasXMove"
    align.Mode = Enum.PositionAlignmentMode.OneAttachment
    align.Attachment0 = attachment
    align.Responsiveness = 200
    align.MaxForce = math.huge
    align.MaxVelocity = speed
    align.Position = target
    align.Parent = root
    local orientation = Instance.new("AlignOrientation")
    orientation.Name = "AtlasXFacing"
    orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
    orientation.Attachment0 = attachment
    orientation.RigidityEnabled = true
    orientation.CFrame = root.CFrame - root.CFrame.Position -- keep facing
    orientation.Parent = root
    setNoclip(true)
    humanoidState(Enum.HumanoidStateType.Physics)

    local deadline = os.clock() + (root.Position - target).Magnitude / speed * 1.5 + 3
    local settled = false
    while os.clock() < deadline do
        if not Movement.isCurrent(token) or not Player.alive() then
            clearTween()
            return false
        end
        if options.shouldContinue and not options.shouldContinue() then
            clearTween()
            return false
        end
        root = Player.root()
        if not root or not align.Parent then
            clearTween()
            return false
        end
        local remaining = (root.Position - target).Magnitude
        if remaining <= ARRIVE_DISTANCE then
            if not settled then
                settled = true
                humanoidState(Enum.HumanoidStateType.Freefall) -- [Atlas] within 4 studs
            end
            if remaining <= 1 or options.keepMoving then
                break
            end
        end
        task.wait()
    end
    clearTween()
    root = Player.root()
    return root ~= nil and distance(root.Position, target) <= (options.tolerance or 6)
end

local function tweenTo(token, target, options)
    local root = Player.root()
    if not root then
        return false
    end
    local speed = tonumber(options.speed) or Movement.tweenSpeed() -- studs/s
    if not options.direct then
        local waypoint = Movement.caveWaypoint(root.Position, target)
        if waypoint then
            if not glide(token, waypoint, { shouldContinue = options.shouldContinue, tolerance = 12, keepMoving = true }, speed) then
                if not Movement.isCurrent(token) then
                    return false
                end
            end
        end
    end
    return glide(token, target, options, speed)
end

local function walkTo(token, target, options)
    local humanoid = Player.humanoid()
    local root = Player.root()
    if not humanoid or not root then
        return false
    end
    local tolerance = options.tolerance or 4
    local walkSpeed = math.max(humanoid.WalkSpeed, 8)
    local timeout = options.timeout or (distance(root.Position, target) / walkSpeed * 2 + 4)
    local deadline = os.clock() + timeout
    local lastIssue = 0
    local lastProgressCheck = os.clock()
    local lastDistance = distance(root.Position, target)

    while os.clock() < deadline do
        if not Movement.isCurrent(token) or not Player.alive() then
            return false
        end
        if options.shouldContinue and not options.shouldContinue() then
            return false
        end
        root = Player.root()
        local remaining = distance(root.Position, target)
        if remaining <= tolerance then
            return true
        end
        if os.clock() - lastIssue > 2 then
            humanoid:MoveTo(target)
            lastIssue = os.clock()
        end
        -- Stuck detection: less than 2 studs of progress in 1.5 s -> jump.
        if os.clock() - lastProgressCheck > 1.5 then
            if lastDistance - remaining < 2 then
                humanoid.Jump = true
                humanoid:MoveTo(target)
            end
            lastDistance = remaining
            lastProgressCheck = os.clock()
        end
        task.wait(0.05)
    end
    return false
end

--[[
    Moves to `target` (Vector3). Returns true on arrival.
    options:
        mode            "Tween" or "Walk" (default: vars.movement)
        tolerance       arrival distance in studs
        timeout         walk timeout in seconds
        speed           tween speed override (studs/s)
        direct          true: skip Atlas's cave waypoint
        shouldContinue  function; returning false aborts the move
]]
function Movement.to(target, options)
    options = options or {}
    if typeof(target) ~= "Vector3" then
        return false
    end
    generation += 1
    local token = generation
    local mode = options.mode or Config.get("vars.movement")
    if mode == "Walk" then
        local arrived = walkTo(token, target, options)
        if arrived or not options.fallbackTween then
            return arrived
        end
        if not Movement.isCurrent(token) then
            return false
        end
    end
    return tweenTo(token, target, options)
end

-- Instant teleport (used sparingly: short hops inside a field).
function Movement.teleport(target)
    local root = Player.root()
    if not root then
        return false
    end
    root.CFrame = CFrame.new(target) * (root.CFrame - root.CFrame.Position)
    return true
end

function Movement.distanceTo(target)
    local position = Player.position()
    if not position or not target then
        return math.huge
    end
    return distance(position, target)
end

return Movement
