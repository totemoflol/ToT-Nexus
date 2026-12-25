--[[
    Features/Travel.lua
    Gets the character to a spot, by `farm.mode`:
      Blatant  flies the character there in a straight line through walls at `farm.tweenspeed` studs a second,
               physics-driven (see "Flights" below; a teleport got the owner kicked, 2026-12-24: never set the
               character far in one frame). Travel.hide goes straight up onto the roof when the beast comes.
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
local Logger = require("Core/Logger")
local Pace = require("Core/Pace")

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

--[[
    Flights (Blatant). The old tween set the root's CFrame every Heartbeat with the velocity at zero: the physics step
    in between pulled at it every frame (stutter) and the body moved with no speed of its own. Now physics moves it,
    the way the Bee Swarm script flies (Games/BSS/src/Game/Movement.lua, smooth in live tests there): an AlignPosition
    on the root's attachment (unlimited force, MaxVelocity = `farm.tweenspeed`), a rigid AlignOrientation facing the
    way it flies, the Humanoid in the Physics state (no walking or standing up meanwhile) and collisions off. It
    speeds up and settles by itself, and consecutive flights (a hover, then down to a computer) keep the same movers,
    so there is no drop in between. `Core/Pace`: MaxVelocity is raised on a slow client, where Roblox runs less
    physics than real time, so the speed in real seconds stays the setting.
]]
local ARRIVE = 0.75 -- studs from the goal: arrived
local GIVE_UP = 3 -- s (Core/Pace) without getting a stud nearer
local SENT_BACK = 30 -- studs in one frame on top of the flight = the game put the character somewhere else

local flight = nil -- { root, human, align, orientation, noclip, solid } while movers are on the character

-- Takes the movers off and lets the Humanoid fall and stand up by itself. Safe to call at any time.
function Travel.land()
    local current = flight
    if not current then
        return
    end
    flight = nil
    current.noclip:Disconnect()
    pcall(current.align.Destroy, current.align)
    pcall(current.orientation.Destroy, current.orientation)
    for part in pairs(current.solid) do
        if part.Parent then
            part.CanCollide = true
        end
    end
    local human = current.human
    if human.Parent and human.Health > 0 then
        pcall(human.ChangeState, human, Enum.HumanoidStateType.Freefall)
    end
end

local function startFlight(root, human)
    if flight and flight.root == root and flight.align.Parent and flight.orientation.Parent then
        return flight
    end
    Travel.land()
    local attachment = root:FindFirstChild("RootAttachment")
    if not attachment or not attachment:IsA("Attachment") then
        attachment = Instance.new("Attachment")
        attachment.Name = "RootAttachment"
        attachment.Parent = root
    end
    local solid = {}
    for _, part in ipairs(root.Parent:GetDescendants()) do
        if part:IsA("BasePart") and part.CanCollide then
            solid[part] = true
        end
    end
    local align = Instance.new("AlignPosition")
    align.Name = "ToTMove"
    align.Mode = Enum.PositionAlignmentMode.OneAttachment
    align.Attachment0 = attachment
    align.MaxForce = math.huge
    align.Responsiveness = 200
    align.MaxVelocity = math.max(Config.get("farm.tweenspeed"), 1)
    align.Position = root.Position
    local orientation = Instance.new("AlignOrientation")
    orientation.Name = "ToTFacing"
    orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
    orientation.Attachment0 = attachment
    orientation.RigidityEnabled = true
    orientation.CFrame = root.CFrame.Rotation
    local noclip = RunService.Stepped:Connect(function()
        for part in pairs(solid) do
            if part.Parent then
                part.CanCollide = false
            end
        end
    end)
    align.Parent = root
    orientation.Parent = root
    pcall(human.ChangeState, human, Enum.HumanoidStateType.Physics)
    flight = { root = root, human = human, align = align, orientation = orientation, noclip = noclip, solid = solid }
    return flight
end

-- Flies the root to `goal` (a root position). keep: the movers stay on after arriving (a hover). True when there.
local function fly(goal, stop, keep)
    local root, human = body()
    if not root then
        return false
    end
    local current = startFlight(root, human)
    local offset = goal - root.Position
    local across = Vector3.new(offset.X, 0, offset.Z)
    if across.Magnitude > 1 then -- face the way it flies; straight up or down keeps the facing
        current.orientation.CFrame = CFrame.lookAt(Vector3.zero, across)
    end
    current.align.Position = goal
    local best, since = offset.Magnitude, Pace.clock()
    local last, arrived = root.Position, false
    while true do
        local speed = math.max(Config.get("farm.tweenspeed"), 1) * Pace.slowness()
        current.align.MaxVelocity = speed
        local dt = RunService.Heartbeat:Wait()
        if flight ~= current or not root.Parent or human.Health <= 0 or (stop and stop()) then
            break
        end
        local position = root.Position
        if (position - last).Magnitude > SENT_BACK + speed * dt then
            Logger.info(("Travel: the game moved the character %d studs in one frame, flight stopped"):format(
                math.floor((position - last).Magnitude)))
            break
        end
        last = position
        local remaining = (goal - position).Magnitude
        if remaining <= ARRIVE then
            arrived = true
            break
        elseif remaining < best - 1 then
            best, since = remaining, Pace.clock()
        elseif Pace.clock() - since > GIVE_UP then
            break
        end
    end
    if flight == current and not (keep and arrived) then
        Travel.land()
    end
    return arrived
end

-- Flies to stand on the floor under the spot, through walls, and lands. stop(): give up. True when it got there.
function Travel.tween(position, stop)
    return fly(standPoint(position), stop, false)
end

--[[
    Where to hide from the beast: straight above the character, on top of whatever roof is over it (the topmost
    surface within HIDE_STACK studs over the first ceiling, root HEADROOM above it), or HOVER studs up in the air
    where nothing is above within ROOF_LIMIT. A short vertical flight instead of a long one across the map.
    Returns the root position and "roof" or "air", or nil without a character.
]]
local ROOF_LIMIT = 70 -- studs: a ceiling higher than this is not used
local HIDE_STACK = 30 -- studs over the ceiling that still count as its roof
local HEADROOM = 3.2 -- the root over the roof's top (a standing root is 3.0 above its floor)
local HOVER = 22 -- studs up where there is no roof

local function solidRay(from, direction)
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
    return workspace:Raycast(from, direction, params)
end

function Travel.hideSpot()
    local root = body()
    if not root then
        return nil
    end
    local from = root.Position
    local ceiling = solidRay(from, Vector3.new(0, ROOF_LIMIT, 0))
    if not ceiling then
        return from + Vector3.new(0, HOVER, 0), "air"
    end
    local top = solidRay(Vector3.new(from.X, ceiling.Position.Y + HIDE_STACK, from.Z), Vector3.new(0, -HIDE_STACK, 0))
    local surface = top and top.Position.Y or ceiling.Position.Y
    return Vector3.new(from.X, surface + HEADROOM, from.Z), "roof"
end

-- Flies to the spot and stays there (the movers keep holding it) until the next flight or Travel.land().
function Travel.hide(position, stop)
    return fly(position, stop, true)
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
    Travel.land() -- a hover left from Blatant: the Humanoid cannot walk in the Physics state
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
