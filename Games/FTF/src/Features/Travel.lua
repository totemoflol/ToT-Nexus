--[[
    Features/Travel.lua
    Gets the character to a spot, by `farm.mode`:
      Blatant  tweens the character there in a straight line through walls at `farm.tweenspeed` studs a second
               (a teleport got the owner kicked, 2026-12-24: never set the character far in one frame)
      Normal   walks a path planned over the map's real geometry (Game/NavGrid): windows are double-jumped through,
               vents crawled through (the crawl key held), closed doors opened with E, and cells near the beast cost
               more. While the beast is within 60 studs the path is planned again every 2 s; a stuck leg is planned
               again too, up to 4 times. When nothing is found it walks straight.

        Travel.to(position, stop) -> true when the character stands within REACH studs of it
        stop: optional function, true = give up now
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local Input = require("Game/Input")
local NavGrid = require("Game/NavGrid")
local NavLinks = require("Game/NavLinks")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local REACH = 3.5 -- studs
local STEP_LIMIT = 3 -- s to reach one waypoint
local REPATHS = 4
local BEAST_WATCH = 60 -- studs: closer than this, the path is worked out again every REPLAN s
local REPLAN = 2

local Travel = { lastRoute = "" }

local function body()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local human = character and character:FindFirstChildOfClass("Humanoid")
    if root and human and human.Health > 0 then
        return root, human
    end
    return nil
end

local function flat(a, b)
    return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

function Travel.near(position, reach)
    local root = body()
    return root ~= nil and flat(root.Position, position) <= (reach or REACH) and math.abs(root.Position.Y - position.Y) < 8
end

-- The floor under a spot (solid parts only, no characters), or nil. Measured: a trigger's centre is 3.2 studs above
-- the floor and a standing character's root 3.0, so standing on the floor under one puts the torso in it.
function Travel.floor(position)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.RespectCanCollide = true
    local characters = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(characters, player.Character)
        end
    end
    params.FilterDescendantsInstances = characters
    local hit = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, -16, 0), params)
    return hit and hit.Position or nil
end

-- Where the root stands on the floor under a spot.
local function standPoint(position)
    local floor = Travel.floor(position)
    return floor and floor + Vector3.new(0, 3, 0) or position
end

-- Moves the root to the spot in a straight line at `farm.tweenspeed`, through walls (the body does not collide
-- meanwhile), a little each frame. stop(): give up. True when it got there.
function Travel.tween(position, stop)
    local root = body()
    if not root then
        return false
    end
    local goal = standPoint(position)
    local character = root.Parent
    local solid = {}
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("BasePart") and part.CanCollide then
            solid[part] = true
        end
    end
    local noclip = RunService.Stepped:Connect(function()
        for part in pairs(solid) do
            if part.Parent then
                part.CanCollide = false
            end
        end
    end)
    local arrived = false
    local ok = pcall(function()
        while true do
            local dt = RunService.Heartbeat:Wait()
            if not root.Parent or (stop and stop()) then
                return
            end
            local offset = goal - root.Position
            local distance = offset.Magnitude
            local stepLength = math.max(Config.get("farm.tweenspeed"), 1) * math.min(dt, 0.1)
            local look = Vector3.new(offset.X, 0, offset.Z)
            local at = distance <= stepLength and goal or root.Position + offset.Unit * stepLength
            root.AssemblyLinearVelocity = Vector3.zero
            root.CFrame = look.Magnitude > 0.1 and CFrame.lookAt(at, at + look) or CFrame.new(at) * root.CFrame.Rotation
            if distance <= stepLength then
                arrived = true
                return
            end
        end
    end)
    noclip:Disconnect()
    for part in pairs(solid) do
        if part.Parent then
            part.CanCollide = true
        end
    end
    return ok and arrived
end

local function beastDistance(root)
    local beast = Facility.beast()
    local theirs = beast and beast ~= Players.LocalPlayer and Facility.root(beast)
    return theirs and (theirs.Position - root.Position).Magnitude or math.huge
end

-- Walks to one waypoint. jump: keep jumping (a window); stop(): give up.
local function walkTo(human, root, target, stop, jump, limit)
    human:MoveTo(target)
    local started, last, lastAt = os.clock(), root.Position, os.clock()
    while flat(root.Position, target) > 2 do
        if stop and stop() or human.Health <= 0 then
            return false
        end
        if os.clock() - started > (limit or STEP_LIMIT) then
            return false
        end
        if jump then
            human.Jump = true
        elseif (root.Position - last).Magnitude > 1 then
            last, lastAt = root.Position, os.clock()
        elseif os.clock() - lastAt > 0.6 then
            human.Jump = true -- a ledge or a door frame
            lastAt = os.clock()
        end
        human:MoveTo(target) -- MoveTo stops by itself after 8 s
        task.wait(0.1)
    end
    return true
end

-- A closed door at a link end: stand in its DoorTrigger and press E until it opens.
local function openDoor(item)
    local trigger = item and Facility.triggers(item.model, "DoorTrigger")[1]
    local sign = trigger and trigger:FindFirstChild("ActionSign")
    if not sign or sign.Value ~= 10 then
        return -- open, or not a door the script knows
    end
    local started = os.clock()
    while sign.Value == 10 and os.clock() - started < 2.5 do
        if Facility.stat(Players.LocalPlayer, "OnTrigger") == true then
            Input.pressE()
        end
        task.wait(0.4)
    end
end

-- Crosses a link from where the character is to `target`.
local function cross(kind, human, root, target, stop, from)
    if kind == "Window" or kind == "climb" then
        -- a window sill is 4 studs up, a jump lifts 3.3: the game's double jump (a second Space while in the air)
        human:MoveTo(target)
        if not Input.press(Enum.KeyCode.Space) then
            human.Jump = true
        end
        task.wait(0.3)
        Input.press(Enum.KeyCode.Space)
        return walkTo(human, root, target, stop, false, 3)
    elseif kind == "jump" then
        human.Jump = true
        return walkTo(human, root, target, stop, false, 3)
    elseif kind == "Vent" then
        Input.hold(Enum.KeyCode.LeftShift, true)
        local ok = walkTo(human, root, target, stop, false, 6)
        Input.hold(Enum.KeyCode.LeftShift, false)
        return ok
    elseif kind == "Door" then
        openDoor(NavLinks.info(from))
        return walkTo(human, root, target, stop, false, 4)
    end
    return walkTo(human, root, target, stop)
end

local function beastPosition()
    local beast = Facility.beast()
    local theirs = beast and beast ~= Players.LocalPlayer and Facility.root(beast)
    return theirs and theirs.Position or nil
end

local function describe(steps)
    local counts = {}
    for _, step in ipairs(steps) do
        if step.kind then
            counts[step.kind] = (counts[step.kind] or 0) + 1
        end
    end
    local text = #steps .. " steps"
    for kind, count in pairs(counts) do
        text ..= (", %d %s"):format(count, kind:lower())
    end
    return text
end

local function pathTo(position, stop)
    local goal = Travel.floor(position) or position
    for _ = 1, REPATHS do
        local root, human = body()
        if not root then
            return false
        end
        NavLinks.ensure(Facility.map())
        local steps, why = NavGrid.plan(root.Position, goal + Vector3.new(0, 3, 0), { beast = beastPosition() })
        Travel.lastRoute = steps and describe(steps) or ("walking straight: " .. tostring(why))
        steps = steps or { { position = goal } }
        if stop and stop() or human.Health <= 0 then
            return false
        end
        local planned, again = os.clock(), false
        for _, step in ipairs(steps) do
            local ok
            if step.kind then
                ok = cross(step.kind, human, root, step.position, stop, root.Position)
            else
                ok = walkTo(human, root, step.position, stop)
            end
            if stop and stop() or human.Health <= 0 then
                return false
            end
            if not ok then
                again = true -- stuck: plan again from here
                break
            end
            if os.clock() - planned > REPLAN and beastDistance(root) < BEAST_WATCH then
                again = true -- the beast moved: a new way around it
                break
            end
        end
        if not again and Travel.near(position) then
            return true
        end
    end
    return Travel.near(position)
end

function Travel.to(position, stop)
    if Travel.near(position) then
        return true
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.tween(position, stop)
        return Travel.near(position, REACH + 1)
    end
    return pathTo(position, stop)
end

-- A short move: a tween in Blatant, a walk of at most 2 s in Normal.
function Travel.step(position)
    local root, human = body()
    if not root then
        return
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.tween(position)
    else
        walkTo(human, root, position, nil, false, 2)
    end
end

-- Keeps the character on the spot (Blatant tweens back, Normal walks back).
function Travel.hold(position)
    if Travel.near(position, 2.5) then
        return
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.tween(position)
    else
        local root, human = body()
        if root then
            human:MoveTo(position)
        end
    end
end

return Travel
