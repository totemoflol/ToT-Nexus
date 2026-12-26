--[[
    Features/Woodcutter.lua
    Gets whole trees: the real character flies to a tree, cuts it at the root and brings it to where Get Tree was pressed; the player walks on as a phantom.

        Woodcutter.start(name, amount) -> true, or false and why       name: Game/Trees.NAMES
        Woodcutter.running()    Woodcutter.stop()    Woodcutter.state = { text, doing, done, total }
        Woodcutter.OnEnd = function(state, text)     Woodcutter.unload()

    The biggest tree that finds room round the player goes first: before anything is cut there has to be free ground for all of it, lying down, with nothing
    of anybody's under or beside it. Both the character and the wood go up, across and down: the server moves things along the straight line, and that line
    may lead through parked trucks.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AutoBuy = require("Features/AutoBuy")
local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Organiser = require("Features/Organiser")
local Phantom = require("Features/Phantom")
local Trees = require("Game/Trees")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BESIDE, OVER = 3.6, 2 -- studs: where the character stands, from the cut
local SIDES = 8
local HIGH = 90 -- studs over both ends of a trip
local FAR = 60 -- studs that need no such trip
local LEG = 0.1 -- s for one leg to arrive at the server
local ARRIVE = 0.35
local LONGEST = 240 -- s at one tree
local HURT = 45 -- health
local ABOVE = 9 -- studs over the wood while it is asked for
local ASK, ASKS = 0.35, 8 -- s, tries
local HOLD = 0.2 -- s the wood is kept at its place
local LIES = 0.5 -- s until it is seen whether it stayed
local OFF = 25 -- studs it may roll or tip and still count
local FIRST, STEP, LAST = 6, 7, 130 -- studs round the player that are looked at
local ANGLES = 16
local EYES, DEEP = 4, 14 -- studs over and under the player where ground is looked for: not on a roof
local PAD = 3 -- studs beside it
local UNDER = 0.5 -- studs over the ground that do not count: the ground itself
local LOOSE = 5 -- studs under the wood where nothing loose may lie
local SLICE = 0.006 -- s of looking in one frame

local Woodcutter = { state = { text = "", doing = "", done = 0, total = 0 } }
local run = nil

function Woodcutter.running()
    return run ~= nil
end

function Woodcutter.stop()
    if run then
        run.going = false
        run.state.text, run.state.doing = "Stopping", "On my way back"
    end
end

local function going(mine)
    return mine.going and mine.body.Alive()
end

local function pause(mine, seconds)
    if seconds <= 0 then
        return
    end
    local over = os.clock() + seconds
    repeat
        RunService.Heartbeat:Wait()
    until os.clock() >= over or not going(mine)
end

local function travel(mine, to)
    local from = mine.at
    if (to.Position - from).Magnitude > FAR then
        local top = math.max(from.Y, to.Position.Y) + HIGH
        mine.body.Put(CFrame.new(from.X, top, from.Z))
        task.wait(LEG)
        mine.body.Put(CFrame.new(to.Position.X, top, to.Position.Z))
        task.wait(LEG)
    end
    mine.body.Put(to)
    mine.at = to.Position
end

-- Free ground for a tree lying down, the nearest to the player: the frame its lowest piece has to get, or nil.
local function room(mine, tree)
    local size, middle = Trees.box(tree.model, tree.section)
    local ignore = { Players.LocalPlayer.Character, mine.body.Copy }
    local cast = RaycastParams.new()
    cast.FilterType = Enum.RaycastFilterType.Exclude
    cast.FilterDescendantsInstances = ignore
    local look = OverlapParams.new()
    look.FilterDescendantsInstances = ignore
    -- low things would count as ground: whatever is loose may not be under it either
    local under = OverlapParams.new()
    under.FilterType = Enum.RaycastFilterType.Include
    under.FilterDescendantsInstances = { Workspace:FindFirstChild("PlayerModels"), Trees.logs() }
    local function loose(base)
        for _, part in ipairs(Workspace:GetPartBoundsInBox(base * CFrame.new(-size.X / 2 - LOOSE / 2, 0, 0), Vector3.new(LOOSE, size.Y + PAD * 2, size.Z + PAD * 2), under)) do
            if not part.Anchored then
                return true
            end
        end
        return false
    end
    local home, since = mine.home.Position, os.clock()
    for ring = FIRST, LAST, STEP do
        for step = 0, ANGLES - 1 do
            local way = (mine.home.Rotation * CFrame.Angles(0, step / ANGLES * math.pi * 2, 0)).LookVector * Vector3.new(1, 0, 1)
            way = way.Magnitude > 0.1 and way.Unit or Vector3.xAxis
            local ground = Workspace:Raycast(home + way * (ring + size.Y / 2) + Vector3.new(0, EYES, 0), Vector3.new(0, -EYES - DEEP, 0), cast)
            if ground and ground.Normal.Y > 0.9 then
                -- its X goes up, its Y (the trunk) points away from the player
                local base = CFrame.fromMatrix(ground.Position + Vector3.new(0, size.X / 2 + 0.2, 0), Vector3.yAxis, way)
                local box = Vector3.new(size.X - UNDER, size.Y + PAD * 2, size.Z + PAD * 2)
                if #Workspace:GetPartBoundsInBox(base * CFrame.new(UNDER / 2, 0, 0), box, look) == 0 and not loose(base) then
                    return base * CFrame.new(-middle)
                end
            end
            if os.clock() - since > SLICE then
                RunService.Heartbeat:Wait()
                since = os.clock()
                if not going(mine) then
                    return nil
                end
            end
        end
    end
    return nil
end

local function pick(mine)
    for _, tree in ipairs(Trees.standing(mine.name)) do
        if not mine.skip[tree.model] then
            local goal = room(mine, tree)
            if goal then
                return tree, goal
            elseif not going(mine) then
                return nil
            end
            mine.tight, mine.skip[tree.model] = true, true -- there will not be more room later on
        end
    end
    return nil
end

-- Beside the root, where nothing is in the way of the axe.
local function stand(tree)
    local section = tree.section
    local cut = (section.CFrame * CFrame.new(0, -section.Size.Y / 2 + Trees.cutHeight(), 0)).Position
    local cast = RaycastParams.new()
    cast.FilterType = Enum.RaycastFilterType.Exclude
    cast.FilterDescendantsInstances = { tree.model, Players.LocalPlayer.Character }
    local away = BESIDE + math.max(section.Size.X, section.Size.Z) / 2
    local best = nil
    for side = 0, SIDES - 1 do
        local angle = side / SIDES * math.pi * 2
        local spot = cut + Vector3.new(math.cos(angle) * away, OVER, math.sin(angle) * away)
        local frame = CFrame.lookAt(spot, Vector3.new(cut.X, spot.Y, cut.Z))
        best = best or frame
        if not Workspace:Raycast(cut + Vector3.new(0, 1, 0), spot - cut - Vector3.new(0, 1, 0), cast) then
            return frame
        end
    end
    return best
end

local function newLog(mine, tree)
    for index = #mine.fresh, 1, -1 do
        local model = mine.fresh[index]
        local owner, kind = model:FindFirstChild("Owner"), model:FindFirstChild("TreeClass")
        if owner and owner.Value == Players.LocalPlayer and kind and kind.Value == Trees.className(mine.name) and Trees.lowest(model) then
            table.remove(mine.fresh, index)
            if (Trees.lowest(model).Position - tree.section.Position).Magnitude < math.max(tree.section.Size.Y, 20) * 2 then
                return model
            end
        end
    end
    return nil
end

local function chop(mine, tree)
    travel(mine, stand(tree))
    pause(mine, ARRIVE)
    local began, health = os.clock(), nil
    local human = Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    while going(mine) and os.clock() - began < LONGEST do
        local axe = Trees.axe(mine.name)
        if not axe then
            mine.going, mine.why = false, "You have no axe any more"
            return nil
        elseif axe.tool.Parent ~= human.Parent then
            human:EquipTool(axe.tool)
            pause(mine, 0.2)
        end
        if not tree.model.Parent or not tree.model:FindFirstChild("CutEvent") then
            return nil
        end
        pause(mine, (mine.swung or 0) - os.clock()) -- also from one tree to the next: never faster than the axe
        if not going(mine) then
            return nil
        end
        Trees.cut(tree, axe)
        local over = os.clock() + axe.cooldown
        mine.swung = over
        repeat
            RunService.Heartbeat:Wait()
            local model = newLog(mine, tree)
            if model then
                human:UnequipTools() -- drawn anew at every tree: an axe that stayed in the hand while wood was carried cut nothing any more (live)
                return model
            end
            health = human.Health
            if health < HURT then
                mine.going, mine.why = false, "It hurts there, so I came back"
                return nil
            end
        until os.clock() >= over or not going(mine)
    end
    return nil
end

local function still(model)
    for _, part in ipairs(Trees.sections(model)) do
        part.AssemblyLinearVelocity, part.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
    end
end

local function bring(mine, model, goal)
    local drag = ReplicatedStorage.Interaction:FindFirstChild("ClientIsDragging")
    if not drag then
        return false
    end
    local function held(part)
        local root = part.AssemblyRootPart or part -- the game tells it of that one only
        return type(isnetworkowner) ~= "function" or isnetworkowner(root) == true
    end
    for _ = 1, ASKS do
        local part = Trees.lowest(model)
        if not (going(mine) and model.Parent and part) then
            return false
        end
        travel(mine, CFrame.new(part.Position + Vector3.new(0, ABOVE, 0)))
        task.wait(LEG)
        drag:FireServer(model)
        local over = os.clock() + ASK
        repeat
            RunService.Heartbeat:Wait()
        until not part.Parent or held(part) or os.clock() > over
        if part.Parent and held(part) then
            local from = part.CFrame
            local top = math.max(from.Position.Y, goal.Position.Y) + HIGH
            local function keep(frame, seconds)
                local ends = os.clock() + seconds
                repeat
                    if not part.Parent then
                        return
                    end
                    model:PivotTo(frame * part.CFrame:ToObjectSpace(model:GetPivot()))
                    still(model)
                    RunService.Heartbeat:Wait()
                until os.clock() >= ends
            end
            keep(goal.Rotation + Vector3.new(from.Position.X, top, from.Position.Z), LEG)
            keep(goal.Rotation + Vector3.new(goal.Position.X, top, goal.Position.Z), LEG)
            keep(goal, HOLD)
            task.wait(LIES)
            if part.Parent and (part.Position - goal.Position).Magnitude < OFF then
                return true
            end
        end
    end
    return false
end

local function work(mine)
    local state = mine.state
    while going(mine) and state.done < state.total do
        state.text, state.doing = ("Getting %s"):format(mine.name), "Looking for a tree"
        local tree, goal = pick(mine)
        if not tree then
            if going(mine) then
                mine.why = mine.tight and "No free ground round you for the trees that are left" or state.done > 0 and "No more of them are standing" or "None of them is standing right now"
            end
            break
        end
        mine.skip[tree.model] = true
        state.doing = "Chopping " .. mine.name
        local model = chop(mine, tree)
        if model then
            state.doing = "Bringing it to you"
            if bring(mine, model, goal) then
                state.done += 1
            else
                mine.lost += 1
            end
        end
    end
end

function Woodcutter.start(name, amount)
    if run then
        return false, "Still getting trees"
    elseif AutoBuy.running() then
        return false, "Auto Buy is still buying"
    elseif Organiser.running() then
        return false, "Your items are still being moved"
    elseif Config.get("opener.enabled") then
        return false, "Switch the Gift Opener off first, both need your character"
    elseif not Trees.className(name) then
        return false, "Choose a tree first"
    elseif not Trees.axe(name) then
        return false, "You need an axe for that"
    elseif #Trees.standing(name) == 0 then
        return false, "None of them is standing right now"
    end
    Config.set("fly.enabled", false)
    local character = Players.LocalPlayer.Character
    local inHand = character and character:FindFirstChildOfClass("Tool")
    local body, why = Phantom.start()
    if not body then
        return false, why == "Get out of the vehicle first, or switch Truck Buy on" and "Get out of the vehicle first" or why
    end
    local state = { text = "Getting " .. name, doing = "Getting ready", done = 0, total = math.max(1, math.floor(amount)) }
    local mine = { going = true, name = name, body = body, home = body.Home, at = body.Home.Position, state = state, skip = {}, fresh = {}, lost = 0 }
    run, Woodcutter.state = mine, state
    local folder = Trees.logs()
    local link = folder and folder.ChildAdded:Connect(function(model)
        if model:IsA("Model") then
            table.insert(mine.fresh, model)
        end
    end)
    task.spawn(function()
        local ok, wrong = xpcall(work, debug.traceback, mine)
        if not ok then
            Logger.error("Get Tree: " .. tostring(wrong))
        end
        if link then
            link:Disconnect()
        end
        local alive = body.Alive()
        if alive then
            travel(mine, mine.home)
            local human = character:FindFirstChildOfClass("Humanoid")
            human:UnequipTools()
            if inHand and inHand.Parent == Players.LocalPlayer:FindFirstChildOfClass("Backpack") then
                human:EquipTool(inHand)
            end
        end
        body.Stop()
        run = nil
        local result = not ok and "Something went wrong, see the log" or not alive and "Your character died" or mine.why
            or not mine.going and "Stopped" or mine.lost > 0 and ("%d would not come along, it lies where it was cut"):format(mine.lost) or "Done"
        state.text, state.doing = result, result
        if Woodcutter.OnEnd then
            Woodcutter.OnEnd(state, result)
        end
    end)
    return true
end

function Woodcutter.unload()
    Woodcutter.OnEnd = nil
    if run then
        run.going = false
        run.body.Stop()
    end
end

return Woodcutter
