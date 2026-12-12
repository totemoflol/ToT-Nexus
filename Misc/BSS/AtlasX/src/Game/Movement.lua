--[[
    Game/Movement.lua
    Moves the character. Two modes, like Atlas's `vars.movement`:

      Tween  glides the HumanoidRootPart to the target (fast travel between
             fields, hive and toys). `vars.tweenspeed` is Atlas's 1-12 scale
             and the speed is that times 10 studs/s (Atlas handler 186
             clamps it to 1-12 unless _G.unlocktween is set, then uses
             tweenspeed * 10).
      Walk   uses Humanoid:MoveTo, re-issued every 2 s (Roblox drops MoveTo
             after 8 s) and jumps when stuck.

    Only one movement runs at a time; starting a new one or calling
    Movement.stop() cancels the current one.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Config = require("Configuration/ConfigManager")
local Player = require("Game/Player")

local Movement = {}

local generation = 0
local activeTween
local holdConnection

local function clearTween()
    if activeTween then
        pcall(function()
            activeTween:Cancel()
        end)
        activeTween = nil
    end
    if holdConnection then
        holdConnection:Disconnect()
        holdConnection = nil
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

local function tweenTo(token, target, options)
    local root = Player.root()
    if not root then
        return false
    end
    local speed = tonumber(options.speed) or Movement.tweenSpeed() -- studs/s
    local travel = (root.Position - target).Magnitude
    local duration = travel / speed
    local goal = CFrame.new(target) * (root.CFrame - root.CFrame.Position) -- keep facing

    clearTween()
    activeTween = Services.TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = goal })
    -- Hold the body still while gliding so gravity does not fight the tween.
    holdConnection = Services.RunService.Heartbeat:Connect(function()
        if root.Parent then
            root.AssemblyLinearVelocity = Vector3.zero
        end
    end)
    activeTween:Play()

    local deadline = os.clock() + duration + 2
    while os.clock() < deadline do
        if not Movement.isCurrent(token) or not Player.alive() then
            clearTween()
            return false
        end
        if options.shouldContinue and not options.shouldContinue() then
            clearTween()
            return false
        end
        if activeTween and activeTween.PlaybackState == Enum.PlaybackState.Completed then
            break
        end
        task.wait(0.05)
    end
    clearTween()
    return Player.root() ~= nil and distance(Player.root().Position, target) <= (options.tolerance or 6)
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
        speed           tween speed override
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
