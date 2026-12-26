--[[
    Features/WoodWorker.lua
    Dismembers cut trees at their joints, puts pieces into a sawmill, or both. The real character does it, the player walks on as a phantom.

        WoodWorker.start(models, mode, mills) -> true, or false and why     mode: "Dismember", "Saw", "Both"; mills: a list out of Game/Sawmills
        WoodWorker.running()    WoodWorker.stop()    WoodWorker.state = { text, doing, done, total, mode }
        WoodWorker.OnEnd = function(state, text)     WoodWorker.unload()

    A branch is cut off at its lower end, where it hangs on another piece; that leaves a stub of 0.3 studs on the other one (the game cuts no lower). What
    is longer than the sawmill takes is cut to length. With "Both" a piece is sawn as soon as it is loose. The axe swings at its own pace and damage.
    With several sawmills every piece goes to the smallest that takes it.
    Planks that come to rest at the mouth of a mill are stacked beside the player: a plank as wide as the channel hardly moves on and jams it (live). What a conveyor takes away is left alone.
    Seen live 2026-12-26: an Elm of 13 pieces in 23 s with the Many Axe (one swing a joint), a piece about 1 s in the mill.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Ground = require("Game/Ground")
local Items = require("Game/Items")
local Logger = require("Core/Logger")
local Phantom = require("Features/Phantom")
local Sawmills = require("Game/Sawmills")
local TreeSelect = require("Features/TreeSelect")
local Trees = require("Game/Trees")
local WoodCarry = require("Features/WoodCarry")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local STUB = 0.5 -- studs: shorter is what a cut left behind
local SPARE = 0.3 -- studs shorter than the sawmill allows
local OVER = 7 -- studs over the joint
local ARRIVE = 0.12 -- s until the server knows that the character is there
local DRAW = 0.25 -- s until a drawn axe cuts
local SETTLE = 0.1 -- s until the cut off piece is there
local LATE = 0.3 -- s for the last cut to arrive
local LONGEST = 40 -- s for one joint
local AROUND = 60 -- studs round a cut where its pieces lie
local BEFORE, BEHIND, STRIDE = -2, 2.6, 0.35 -- studs of the front end round the blade
local BEAT, LEG = 0.07, 0.1 -- s for one stride; for the way there and after the last one
local PUSH = 1.45 -- s: with the way there, what the game hands a piece over for
local TRIES, JAMMED = 3, 6 -- times for one piece; misses in a row
local REST, STILL = 0.35, 1 -- s that a plank moves less than so many studs before it is taken away
local ARRIVED, NEAR = 0.4, 4 -- s until it is seen whether a plank stayed; studs it may have slid
local MOUTH = 6 -- studs behind the mill that have to be free
local PILE = { Long = 12, Columns = 4, Layers = 4 } -- one stack
local LYING = 0.15 -- s a plank is held at its place
local LAST = 3 -- s to wait for the last planks
local HURT = 40 -- health

local WoodWorker = { state = { text = "", doing = "", done = 0, total = 0 } }
local TITLES = { Dismember = "Dismembering", Saw = "Sawing", Both = "Dismembering and sawing" }
local run = nil

function WoodWorker.running()
    return run ~= nil
end

function WoodWorker.stop()
    if run then
        run.going = false
        run.state.text, run.state.doing = "Stopping", "On my way back"
    end
end

local function going(mine)
    return mine.going and mine.body.Alive()
end

local function pieces(model)
    local list = {}
    for _, part in ipairs(Trees.sections(model)) do
        if part.Size.Y > STUB then
            table.insert(list, part)
        end
    end
    return list
end

-- The next cut on that tree: a piece and the height on it, or nil when there is none left.
local function cutOf(mine, model)
    local list, byId = pieces(model), {}
    for _, part in ipairs(Trees.sections(model)) do
        byId[part.ID.Value] = part
    end
    for _, part in ipairs(list) do
        local parent = byId[part.ParentID.Value]
        if parent and parent ~= part and parent.Size.Y > STUB then
            return part, nil
        end
    end
    for _, part in ipairs(list) do
        local reach = Sawmills.reach(mine.mills, part.Size.X)
        if reach and part.Size.Y > reach then
            return part, math.min(reach - SPARE, part.Size.Y / 2)
        end
    end
    return nil
end

local function human()
    local character = Players.LocalPlayer.Character
    return character and character:FindFirstChildOfClass("Humanoid")
end

local function putAway(mine)
    if mine.drawn then -- an axe that stays in the hand while wood is carried cuts nothing any more
        human():UnequipTools()
        mine.drawn = false
    end
end

local function adopt(mine, at)
    for _, model in ipairs(Trees.mine()) do
        if not mine.known[model] and (Trees.sections(model)[1].Position - at).Magnitude < AROUND then
            mine.known[model] = true
            table.insert(mine.family, model)
        end
    end
end

local function nextCut(mine)
    for _, model in ipairs(mine.family) do
        if model.Parent and not mine.stuck[model] then
            local part, height = cutOf(mine, model)
            if part then
                return model, part, height
            end
        end
    end
    return nil
end

local function chop(mine, model, part, height)
    local state = mine.state
    state.doing = height and "Cutting to length" or "Cutting at the joints"
    local foot = (part.CFrame * CFrame.new(0, (height or 0) - part.Size.Y / 2, 0)).Position
    mine.carry.Travel(CFrame.new(foot + Vector3.new(0, OVER, 0)))
    local long, began, name = part.Size.Y, os.clock(), Trees.nameOf(model)
    while going(mine) and os.clock() - began < LONGEST do
        local axe = Trees.axe(name, part)
        if not axe then
            mine.going, mine.why = false, "You have no axe with you"
            return
        elseif axe.tool.Parent ~= Players.LocalPlayer.Character then
            human():EquipTool(axe.tool)
            mine.drawn = true
            task.wait(DRAW)
        end
        task.wait(math.max(ARRIVE, Trees.rest(axe) - os.clock()))
        if not going(mine) or not part.Parent then
            return
        end
        Trees.cut({ model = model, section = part }, axe, height)
        mine.foot = foot
        repeat
            RunService.Heartbeat:Wait()
            if not part.Parent or part.Parent ~= model or part.Size.Y < long - 0.1 then
                mine.cuts += 1
                Trees.through(name, part)
                task.wait(SETTLE)
                adopt(mine, foot)
                return
            elseif human().Health < HURT then
                mine.going, mine.why = false, "It hurts there, so I came back"
                return
            end
        until os.clock() >= Trees.ready or not going(mine)
    end
    mine.stuck[model] = true
end

-- Through the mill in this client's hands: left to the belt it crawled for a minute on a server with thousands of things (live). Whether it was sawn.
local function push(mine, mill, model, part)
    if not mine.carry.Fly(part, Sawmills.lane(mill, part, BEFORE), LEG) then
        return true
    end
    local front, over = BEFORE, os.clock() + PUSH
    while going(mine) and os.clock() < over do
        front = front >= BEHIND and BEFORE or front + STRIDE -- missed: once more
        if not model.Parent or not mine.carry.Keep(part, Sawmills.lane(mill, part, front), BEAT) then
            return true
        end
    end
    task.wait(LEG)
    return not part.Parent or not model.Parent
end

local function feed(mine)
    for _, model in ipairs(mine.family) do
        if model.Parent and not mine.skipped[model] then
            local list = pieces(model)
            local part = #list == 1 and list[1]
            local why, suited = "branches", nil
            if part then
                why, suited = Sawmills.best(mine.mills, part)
            end
            if suited then
                local mill = suited[mine.sawn % #suited + 1]
                mine.state.doing = #mine.mills > 1 and "Into the " .. mill.title or "Into the sawmill"
                putAway(mine)
                if mine.carry.Take(model) and push(mine, mill, model, part) then
                    mine.sawn += 1
                    mine.missed = 0
                elseif going(mine) then
                    mine.tries[model] = (mine.tries[model] or 0) + 1
                    mine.missed += 1
                    if mine.tries[model] >= TRIES then
                        mine.skipped[model] = "stuck"
                    end
                    if mine.missed >= JAMMED then
                        mine.going, mine.why = false, "The sawmill is blocked"
                    end
                end
                return true
            elseif why == "thick" or mine.mode == "Saw" or mine.stuck[model] then
                mine.skipped[model] = why
            end
        end
    end
    return false
end

-- Planks of this run that lie still behind the mill, and older ones in its mouth.
local function plank(mine)
    for model, entry in pairs(mine.planks) do
        local part = model.Parent and model:FindFirstChild("WoodSection")
        if not part or entry.tries >= TRIES then
            mine.planks[model] = nil
        elseif Items.mine(model) then
            if (part.Position - (entry.at or Vector3.zero)).Magnitude > STILL then
                entry.at, entry.since = part.Position, os.clock()
            end
            if entry.goal then -- it was brought there: whether it stayed
                if os.clock() - entry.brought > ARRIVED then
                    if (part.Position - entry.goal.Position).Magnitude < NEAR then
                        mine.planks[model] = nil
                    else
                        return model, part, entry
                    end
                end
            elseif os.clock() - entry.since > REST then
                for _, mill in ipairs(mine.mills) do
                    local main = mill.model.Main
                    local at = main.CFrame:PointToObjectSpace(part.Position)
                    if at.X > 0 and at.X < main.Size.X / 2 + 25 and math.abs(at.Z) < 20 then
                        return model, part, entry
                    end
                end
            end
        end
    end
    return nil
end

-- Where the next plank goes: side by side, then one behind the other, then on top.
local function spot(mine, size)
    local pile = mine.pile
    while pile do
        while pile.column <= PILE.Columns do
            local from = pile.filled
            if from == 0 or from + size.Y <= PILE.Long then
                pile.filled = from + size.Y + 0.1
                return pile.base * CFrame.new((pile.layer + 0.5) * size.Z + 0.02 - pile.high / 2, from + size.Y / 2 - PILE.Long / 2, (pile.column - 0.5 - PILE.Columns / 2) * (size.X + 0.1))
                    * CFrame.fromMatrix(Vector3.zero, Vector3.zAxis, Vector3.yAxis)
            end
            pile.column, pile.filled = pile.column + 1, 0
        end
        pile.layer, pile.column = pile.layer + 1, 1
        if pile.layer >= PILE.Layers then
            pile, mine.pile = nil, nil
        end
    end
    local high = size.Z * PILE.Layers
    local base = Ground.free(mine.body.Home, Vector3.new(high, PILE.Long, (size.X + 0.1) * PILE.Columns), { Players.LocalPlayer.Character, mine.body.Copy }, function()
        return going(mine)
    end)
    if not base then
        return nil
    end
    mine.pile = { base = base, high = high, layer = 0, column = 1, filled = 0 }
    return spot(mine, size)
end

local function stack(mine)
    local model, part, entry = plank(mine)
    if not model then
        return false
    end
    mine.state.doing = "Stacking the planks"
    putAway(mine)
    entry.tries += 1
    if mine.carry.Take(model) then
        entry.goal = entry.goal or spot(mine, part.Size)
        if entry.goal then
            entry.brought = os.clock()
            mine.carry.Fly(part, entry.goal, LYING)
            entry.brought = os.clock()
        elseif going(mine) then
            mine.going, mine.why = false, "No free ground for the planks near you"
        end
    end
    mine.ending = nil
    return true
end

local function count(mine)
    local state, joints, whole = mine.state, 0, 0
    for _, model in ipairs(mine.family) do
        if model.Parent then
            local list = pieces(model)
            joints += #list - 1
            whole += #list
            for _, part in ipairs(list) do
                local reach = Sawmills.reach(mine.mills, part.Size.X)
                if reach and part.Size.Y > reach then
                    joints += 1
                    whole += 1
                end
            end
        end
    end
    if mine.mode == "Dismember" then
        state.done, state.total = mine.cuts, mine.cuts + joints
    else
        local left = 0
        for model in pairs(mine.skipped) do
            left += model.Parent and #pieces(model) or 0
        end
        state.done, state.total = mine.sawn, math.max(mine.sawn + whole - left, 1)
    end
end

local function work(mine)
    local cuts, saws = mine.mode ~= "Saw", mine.mode ~= "Dismember"
    while going(mine) do
        count(mine)
        if not going(mine) then
            break
        elseif not (saws and (stack(mine) or feed(mine))) then
            local model, part, height
            if cuts then
                model, part, height = nextCut(mine)
            end
            if model then
                chop(mine, model, part, height)
            else
                mine.ending = mine.ending or os.clock()
                if not saws or next(mine.planks) == nil or os.clock() - mine.ending > LAST then
                    break
                end
                task.wait(0.05)
            end
        end
    end
    count(mine)
end

local REASONS = {
    { "branches", "%d still have branches, dismember them first" },
    { "long", "%d too long for the sawmill" },
    { "thick", "%d too thick for the sawmill" },
    { "stuck", "%d would not go in" },
}

local function rest(mine)
    local list = {}
    for _, reason in ipairs(REASONS) do
        local number = 0
        for _, why in pairs(mine.skipped) do
            number += why == reason[1] and 1 or 0
        end
        if number > 0 then
            table.insert(list, (reason[2]):format(number))
        end
    end
    return #list > 0 and table.concat(list, ", ") or nil
end

function WoodWorker.start(models, mode, mills)
    local list = {}
    for _, model in ipairs(models) do
        if model.Parent and Trees.isMine(model) then
            table.insert(list, model)
        end
    end
    if run then
        return false, "Still working"
    elseif #list == 0 then
        return false, "Select a tree first"
    elseif mode ~= "Dismember" and #mills == 0 then
        return false, "You have no sawmill"
    elseif mode ~= "Saw" and not Trees.axe(Trees.nameOf(list[1])) then
        return false, "You have no axe with you"
    elseif Config.get("opener.enabled") then
        return false, "Switch the Gift Opener off first, both need your character"
    end
    Config.set("fly.enabled", false)
    local body, why = Phantom.start()
    if not body then
        return false, why == "Get out of the vehicle first, or switch Truck Buy on" and "Get out of the vehicle first" or why
    end
    local state = { text = TITLES[mode], doing = "Getting ready", done = 0, total = 0, mode = mode }
    local mine = {
        going = true, body = body, mode = mode, mills = mills, state = state, family = list, known = {}, stuck = {}, skipped = {},
        cuts = 0, sawn = 0, tries = {}, missed = 0, planks = {},
    }
    for _, model in ipairs(Trees.mine()) do
        mine.known[model] = true
    end
    mine.carry = WoodCarry.new(body, function()
        return going(mine)
    end)
    run, WoodWorker.state = mine, state
    count(mine)
    local folder, link = Items.folder(), nil
    if mode ~= "Dismember" then
        for _, model in ipairs(folder:GetChildren()) do
            local part = model.Name == "Plank" and Items.mine(model) and model:FindFirstChild("WoodSection")
            for _, mill in ipairs(part and mills or {}) do
                local main = mill.model.Main
                local at = main.CFrame:PointToObjectSpace(part.Position)
                if at.X > 0 and at.X < main.Size.X / 2 + MOUTH and math.abs(at.Z) < main.Size.Z / 2 and at.Y < 8 then
                    mine.planks[model] = { tries = 0 }
                end
            end
        end
        link = folder.ChildAdded:Connect(function(model)
            if model.Name == "Plank" then
                mine.planks[model] = { tries = 0 }
            end
        end)
    end
    task.spawn(function()
        local ok, wrong = xpcall(work, debug.traceback, mine)
        if not ok then
            Logger.error("Wood: " .. tostring(wrong))
        end
        if link then
            link:Disconnect()
        end
        local alive = body.Alive()
        if alive then
            putAway(mine)
            mine.carry.Travel(body.Home)
        end
        body.Stop()
        if mine.foot then -- stopped while a cut was on its way: what it took off belongs to it as well
            task.wait(LATE)
            adopt(mine, mine.foot)
        end
        run = nil
        local left = {}
        for _, model in ipairs(mine.family) do
            if model.Parent and #Trees.sections(model) > 0 then
                table.insert(left, model)
            end
        end
        TreeSelect.add(left) -- the pieces are what the next press is about
        local result = not ok and "Something went wrong, see the log" or not alive and "Your character died" or mine.why or not mine.going and "Stopped"
            or rest(mine) or "Done"
        state.text, state.doing = result, result
        if WoodWorker.OnEnd then
            WoodWorker.OnEnd(state, result)
        end
    end)
    return true
end

function WoodWorker.unload()
    WoodWorker.OnEnd = nil
    if run then
        run.going = false
        run.body.Stop()
    end
end

return WoodWorker
