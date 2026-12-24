--[[
    Features/Travel.lua
    Gets the character to a spot, by `farm.mode`:
      Blatant  sets the character there at once (a teleport)
      Normal   walks a PathfindingService path that knows the map's windows (jumped through), vents (crawled through,
               the crawl key held) and doors (opened with E when closed) and keeps away from the beast
               (Game/NavLinks). While the beast is within 60 studs the path is worked out again every 2 s; a stuck
               leg is worked out again too, up to 4 times, then it walks straight.

        Travel.to(position, stop) -> true when the character stands within REACH studs of it
        stop: optional function, true = give up now
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local Input = require("Game/Input")
local NavLinks = require("Game/NavLinks")

local Players = game:GetService("Players")
local PathfindingService = game:GetService("PathfindingService")

local REACH = 3.5 -- studs
local STEP_LIMIT = 3 -- s to reach one waypoint
local REPATHS = 4
local BEAST_WATCH = 60 -- studs: closer than this, the path is worked out again every REPLAN s
local REPLAN = 2
local AROUND = { Vector3.zero, Vector3.new(3, 0, 0), Vector3.new(-3, 0, 0), Vector3.new(0, 0, 3), Vector3.new(0, 0, -3) }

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

-- Stands the character on the floor under the spot, facing the way it faced.
function Travel.teleport(position)
    local root = body()
    if not root then
        return false
    end
    local floor = Travel.floor(position)
    local at = floor and floor + Vector3.new(0, 3, 0) or position
    local look = root.CFrame.LookVector
    root.AssemblyLinearVelocity = Vector3.zero
    root.CFrame = CFrame.lookAt(at, at + Vector3.new(look.X, 0, look.Z))
    return true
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
    if kind == "Window" then
        return walkTo(human, root, target, stop, true, 3)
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

local function compute(root, goal)
    NavLinks.ensure(Facility.map())
    NavLinks.placeBeast()
    for _, offset in ipairs(AROUND) do
        local path = PathfindingService:CreatePath({
            AgentRadius = 1.5,
            AgentHeight = 5,
            AgentCanJump = true,
            WaypointSpacing = 4,
            Costs = NavLinks.COSTS,
        })
        local ok = pcall(function()
            path:ComputeAsync(root.Position, goal + offset)
        end)
        if ok and path.Status == Enum.PathStatus.Success then
            local points = path:GetWaypoints()
            table.insert(points, { Position = goal, Action = Enum.PathWaypointAction.Walk, Label = "" })
            return points
        end
    end
    return nil
end

local function describe(points)
    local counts = {}
    for _, point in ipairs(points) do
        local label = point.Label
        if label and label ~= "" and point.Action == Enum.PathWaypointAction.Custom then
            counts[label] = (counts[label] or 0) + 1
        end
    end
    local text = #points .. " steps"
    for label, count in pairs(counts) do
        text ..= (", %d %s"):format(count, label:lower())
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
        local points = compute(root, goal)
        Travel.lastRoute = points and describe(points) or "no path, walking straight"
        points = points or { { Position = goal, Action = Enum.PathWaypointAction.Walk, Label = "" } }
        local planned, again = os.clock(), false
        for index, point in ipairs(points) do
            if index > 1 or #points == 1 then
                local before = points[index - 1]
                local kind = before and before.Action == Enum.PathWaypointAction.Custom and before.Label or nil
                local ok
                if kind and kind ~= "" and kind ~= "Beast" then
                    ok = cross(kind, human, root, point.Position, stop, before.Position)
                else
                    if point.Action == Enum.PathWaypointAction.Jump then
                        human.Jump = true
                    end
                    ok = walkTo(human, root, point.Position, stop)
                end
                if stop and stop() or human.Health <= 0 then
                    return false
                end
                if not ok then
                    again = true -- stuck: a new path from here
                    break
                end
                if os.clock() - planned > REPLAN and beastDistance(root) < BEAST_WATCH then
                    again = true -- the beast moved: a new path around it
                    break
                end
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
        Travel.teleport(position)
        task.wait(0.15)
        return Travel.near(position, REACH + 1)
    end
    return pathTo(position, stop)
end

-- A short move: a teleport in Blatant, a walk of at most 2 s in Normal.
function Travel.step(position)
    local root, human = body()
    if not root then
        return
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.teleport(position)
        task.wait(0.1)
    else
        walkTo(human, root, position, nil, false, 2)
    end
end

-- Keeps the character on the spot (Blatant puts it back, Normal walks back).
function Travel.hold(position)
    if Travel.near(position, 2.5) then
        return
    end
    if Config.get("farm.mode") == "Blatant" then
        Travel.teleport(position)
    else
        local root, human = body()
        if root then
            human:MoveTo(position)
        end
    end
end

return Travel
