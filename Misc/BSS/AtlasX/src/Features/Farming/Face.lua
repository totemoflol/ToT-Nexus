--[[
    Features/Farming/Face.lua
    Farming > Face Settings: turns the character toward something while it
    farms, like Atlas's "face" loop (original.lua.txt, the handler that
    starts u1:Add("face", ...)) and its shift-lock handler (202).

    Every frame while Autofarm is on, not stopped, and the character is in a
    field, one target in that field is chosen:
      Face Bubbles / Gold Bubbles   farthest (gold = BrickColor Fire Yellow)
      Face Balloons / Gold Balloons farthest own field balloon (gold = Gold)
      Face Blooms                   farthest bloom stem
      Face Fires                    nearest bright flame (its "PF" emitter
                                    larger than 1.4 with green above 0.2) more
                                    than 4 studs away, if nearer than the above
      Face Refresh (with Fires)     prefer flames older than 3 s within 30
                                    studs; while it is not facing one and a
                                    fresh flame is within 30 studs, the
                                    collector stops swinging (Atlas stopdig)
      Face Center                   the field centre when nothing else is
                                    chosen and it is more than 6 studs away
    Targets nearer than 6 studs (4 for fires) are ignored, as in Atlas.

    Face Method:
      "Shift Lock"  turns shift lock on (LeftShift) and points the camera at
                    the target, so the character faces it (Atlas default)
      "BodyGyro"    a BodyGyro on the root part turns the character (yaw only,
                    P 5000, D 0), the camera stays free

    Shift Lock (switch) with Shift Lock Direction: when Autofarm reaches its
    field, shift lock is turned on and the camera turned to face North,
    South, East or West, 30 degrees down (Atlas handler 202).

    Atlas also checks a "Tidal Surge" value before facing balloons; what it
    reads is in its protected part, so Atlas X faces balloons whenever the
    switch is on.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local FarmState = require("Features/Farming/FarmState")
local Fields = require("Game/Fields")
local Player = require("Game/Player")
local Input = require("Game/Input")
local Tokens = require("Game/Tokens")

local Face = {}

local MIN_DISTANCE = 6 -- [Atlas] targets nearer than this are ignored
local MIN_FIRE_DISTANCE = 4 -- [Atlas] fires
local REFRESH_RANGE = 30 -- [Atlas] fires within this range count for Face Refresh
local REFRESH_AGE = 3 -- [Atlas] seconds before a flame wants refreshing
local CAMERA_DROP = 30 -- [Atlas] the camera looks 30 studs below its own height
local SHIFT_PRESS_COOLDOWN = 1 -- seconds between LeftShift presses
local LOCKED_ICON = "rbxasset://textures/MouseLockedCursor.png"

local FLAGS = {
    "face.bubbles",
    "face.gbubbles",
    "face.balloons",
    "face.gballoons",
    "face.blooms",
    "face.fires",
    "face.center",
}

-- [Atlas] face.sldirection -> Vector2 used as atan2(x, y) for the camera yaw
local DIRECTIONS = {
    North = Vector2.new(1, 0),
    South = Vector2.new(-1, 0),
    East = Vector2.new(0, 1),
    West = Vector2.new(0, -1),
}
Face.Directions = { "North", "South", "East", "West" }
Face.Methods = { "Shift Lock", "BodyGyro" }

local connection = nil
local gyro = nil
local lastShiftPress = 0
local flameSeen = Util.instanceMap() -- flame -> os.clock() first seen

local function flat(a, b)
    return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function anyEnabled()
    for _, flag in ipairs(FLAGS) do
        if Config.get(flag) then
            return true
        end
    end
    return false
end

local function shiftLocked()
    local UserInputService = Services.UserInputService
    if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
        return true
    end
    local ok, icon = pcall(function()
        return Player.get():GetMouse().Icon
    end)
    return ok and icon == LOCKED_ICON
end

Face.shiftLocked = shiftLocked

-- The world direction of a compass name (the same convention as Shift Lock Direction), or nil.
function Face.directionVector(name)
    local direction = DIRECTIONS[name]
    if not direction then
        return nil
    end
    return CFrame.Angles(0, math.atan2(direction.X, direction.Y), 0).LookVector
end

-- Presses LeftShift (the game's shift-lock key) at most once a second.
local function ensureShiftLock()
    if shiftLocked() or os.clock() - lastShiftPress < SHIFT_PRESS_COOLDOWN then
        return
    end
    lastShiftPress = os.clock()
    task.spawn(Input.pressKey, Enum.KeyCode.LeftShift)
end

local function releaseGyro()
    if gyro then
        gyro:Destroy()
        gyro = nil
    end
end

-- [Atlas] bright flames only: emitter "PF" bigger than 1.4 and green > 0.2.
local function brightFlame(flame)
    local emitter = flame:FindFirstChild("PF")
    if not emitter or not emitter:IsA("ParticleEmitter") then
        return true -- no emitter to judge by: count it
    end
    local ok, bright = pcall(function()
        return emitter.Size.Keypoints[1].Value > 1.4 and emitter.Color.Keypoints[1].Value.G > 0.2
    end)
    return not ok or bright
end

local function considerFarthest(best, part, origin, field)
    if not part or not part.Parent or not Fields.contains(field, part.Position) then
        return best
    end
    local distance = flat(part.Position, origin)
    if distance <= MIN_DISTANCE then
        return best
    end
    if not best or distance > best.d then
        return { d = distance, v = part }
    end
    return best
end

local function chooseTarget(field, origin)
    local best = nil
    if Config.get("face.bubbles") or Config.get("face.gbubbles") then
        for _, bubble in ipairs(Tokens.Providers.bubbles()) do
            local gold = bubble.BrickColor.Name == "Fire Yellow"
            if Config.get("face.bubbles") or gold then
                best = considerFarthest(best, bubble, origin, field)
            end
        end
    end
    if Config.get("face.balloons") or Config.get("face.gballoons") then
        for _, body in ipairs(Tokens.Providers.balloons()) do
            local gold = body.BrickColor.Name == "Gold"
            if Config.get("face.balloons") or gold then
                best = considerFarthest(best, body, origin, field)
            end
        end
    end
    if Config.get("face.blooms") then
        for _, stem in ipairs(Tokens.Providers.blooms()) do
            best = considerFarthest(best, stem, origin, field)
        end
    end

    local stopDig = false
    if Config.get("face.fires") then
        local refresh = Config.get("face.refresh") == true
        local freshNearby = false
        local flames = workspace:FindFirstChild("PlayerFlames")
        for _, flame in ipairs(flames and flames:GetChildren() or {}) do
            local part = flame:IsA("BasePart") and flame or flame:FindFirstChildWhichIsA("BasePart")
            if part and brightFlame(flame) and Fields.contains(field, part.Position) then
                flameSeen[flame] = flameSeen[flame] or os.clock()
                local age = os.clock() - flameSeen[flame]
                local distance = flat(part.Position, origin)
                if refresh and age < REFRESH_AGE and distance < REFRESH_RANGE then
                    freshNearby = true
                end
                local wantsRefresh = refresh and age > REFRESH_AGE and distance > MIN_FIRE_DISTANCE and distance < REFRESH_RANGE
                if wantsRefresh and (not best or not best.flame or distance < best.d) then
                    best = { d = distance, v = part, flame = true }
                elseif distance > MIN_FIRE_DISTANCE and (not best or (not best.flame and distance < best.d)) then
                    best = { d = distance, v = part }
                end
            end
        end
        if refresh then
            stopDig = freshNearby and not (best and best.flame)
        end
    end

    -- Stand and Face chooses its own facing: the centre is not a target then (not even on the way).
    if not best and Config.get("face.center") and not Config.get("autofarm.stand") then
        local center = Fields.center(field)
        if center and flat(center, origin) > MIN_DISTANCE then
            best = { d = flat(center, origin), position = center }
        end
    end
    return best, stopDig
end

local function step()
    local root = Player.root()
    local active = root ~= nil
        and Config.get("autofarm.enabled") == true
        and not Runner.isPaused()
        and FarmState.farming()
    local field = active and Fields.at(root.Position) or nil
    if not field then
        FarmState.stopDig = false
        FarmState.faceTarget = false
        releaseGyro()
        return
    end

    local target, stopDig = chooseTarget(field, root.Position)
    FarmState.stopDig = stopDig
    local position = target and (target.position or target.v.Position)
    FarmState.faceTarget = position ~= nil -- Stand and Face leaves the turning to this

    if Config.get("face.method") == "BodyGyro" then
        if not gyro or gyro.Parent ~= root then
            releaseGyro()
            gyro = Instance.new("BodyGyro")
            gyro.Name = "AtlasXFace"
            gyro.D = 0
            gyro.P = 5000
            gyro.MaxTorque = Vector3.new()
            gyro.Parent = root
        end
        if position then
            gyro.MaxTorque = Vector3.new(0, math.huge, 0)
            gyro.CFrame = CFrame.lookAt(root.Position, Vector3.new(position.X, root.Position.Y, position.Z))
        else
            gyro.MaxTorque = Vector3.new()
        end
    else
        releaseGyro()
        if position then
            ensureShiftLock()
            local camera = workspace.CurrentCamera
            local from = camera.CFrame.Position
            camera.CFrame = CFrame.lookAt(from, Vector3.new(position.X, from.Y - CAMERA_DROP, position.Z))
        end
    end
end

local function stop()
    if connection then
        connection:Disconnect()
        connection = nil
    end
    FarmState.stopDig = false
    FarmState.faceTarget = false
    releaseGyro()
end

local function start()
    if connection then
        return
    end
    connection = Services.RunService.Heartbeat:Connect(function()
        local ok, err = pcall(step)
        if not ok then
            Logger.debug("Face: " .. tostring(err))
        end
    end)
    -- Unload cancels every task, which runs stop().
    TaskManager:Add("face", stop)
end

-- [Atlas handler 202] Shift lock on, camera turned to face.sldirection.
function Face.applyShiftLock()
    if not Config.get("face.shiftlock") or Config.get("autofarm.stand") then
        return -- Stand and Face turns the character itself
    end
    ensureShiftLock()
    local direction = DIRECTIONS[Config.get("face.sldirection")] or DIRECTIONS.North
    local camera = workspace.CurrentCamera
    camera.CFrame = CFrame.new(camera.CFrame.Position)
        * CFrame.Angles(0, math.atan2(direction.X, direction.Y), 0)
        * CFrame.Angles(math.rad(-CAMERA_DROP), 0, 0)
end

function Face.init()
    local function refresh()
        if anyEnabled() and not Runner.isPaused() then
            start()
        elseif connection then
            TaskManager:Cancel("face") -- runs stop()
        end
    end
    for _, flag in ipairs(FLAGS) do
        Config.onChanged(flag, refresh)
    end
    Runner.onPause(refresh)
    refresh()
end

return Face
