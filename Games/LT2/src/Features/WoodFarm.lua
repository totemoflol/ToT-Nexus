--[[
    Features/WoodFarm.lua
    Autofarm: cuts trees and sells the wood at the dropoff, one tree after the other, until it is stopped. The real character does it, the player walks
    on as a phantom.

        WoodFarm.start() -> true, or false and why      farm.tree: one kind, or BEST; farm.fast: with an empty truck of the player's
        WoodFarm.running()    WoodFarm.stop()    WoodFarm.state = { text, doing, done, total, spent, count, share }      spent: the money that came in
        WoodFarm.perHour()    WoodFarm.uptime()  of this run, or of the last one
        WoodFarm.history() -> money made in each of the last BARS minutes, oldest first, the last one still growing
        WoodFarm.offers() -> { { name, worth, seconds }, ... }    the best tree of each kind right now, the most money a second first
        WoodFarm.axes() -> what it cuts with, in words
        WoodFarm.OnEnd = function(state, text)   WoodFarm.OnFoot = function()      wanted a truck, but none can be used
        WoodFarm.unload()

    Measured live 2026-12-26 with the Many Axe and a Pickup1:
    - the character can swing its axe in the driver's seat, and a tree that falls beside the truck is this client's after 0.35 s, all of it
    - the furnace burns everything that lies in it at once, about once a second. Of a log with branches it burns what is inside, the rest snaps off as logs of
      their own that lie around the entrance. With the truck upside down over them they are this client's all together, up to 19 at once, so they are all put back in
      before it burns again: an Oak of 103 pieces in 6 s (45 s one by one)
    - a piece that lies in the furnace burns whether it is held or not. So the truck is only needed for a moment, and goes there while the axe is not ready.
    Without a truck: Features/Woodcutter.lua and WoodSeller.lua, one after the other.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AutoBuy = require("Features/AutoBuy")
local AxeRack = require("Features/AxeRack")
local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Organiser = require("Features/Organiser")
local Phantom = require("Features/Phantom")
local Stats = require("Features/Stats")
local TaskManager = require("Core/TaskManager")
local Trees = require("Game/Trees")
local TreeSelect = require("Features/TreeSelect")
local Truck = require("Game/Truck")
local WoodCarry = require("Features/WoodCarry")
local Woodcutter = require("Features/Woodcutter")
local WoodSeller = require("Features/WoodSeller")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local LENGTHWISE = CFrame.Angles(math.pi / 2, 0, 0) -- a piece is long along its own Y; the way into the furnace is Z, the crown outside
local ENTRANCE = Vector3.new(0, 1, 18) -- studs from the middle of the furnace: over what falls off a tree
local LANES, LAYERS = { -3.4, -1.7, 0, 1.7, 3.4 }, { -2.2, 0, 2.2 } -- studs: where pieces lie in it
local INSIDE = Vector3.new(5.3, 4.5, 4.8) -- half of the furnace
local PUT = 0.15 -- s a piece is held there: until the server knows
local BURNS = 1.7 -- s; what is still there is put in anew
local BRANCHY = 3 -- pieces in one log: more are held in the middle
local TRIES = 6 -- for one piece
local TWIG, TWIGS = 1.5, 40 -- cubic studs: a few dollars, so nothing waits for these until so many lie there
local OVERHEAD = 35 -- studs over the entrance, when somebody's wood lies there
local NEAR = 60 -- studs round the furnace that belong to it
local STAY = 0.8 -- s over one heap while others wait
local GRAB = 1.2 -- s to get hold of a tree
local STUMP = 1 -- studs: what is left of a tree
local LAND = 0.12 -- s until the server knows that the character is at the tree
local FALLS = 0.3 -- s after a swing until the tree is a log
local TRIP = 1.35 -- s: there, a moment at the furnace, back. A faster axe leaves no time for that
local BACK = 0.45 -- s from the furnace to the tree
local ENOUGH, MANY = 200, 30 -- cubic studs, logs: what may still wait when the next tree is begun; the rest of a tree goes in between its swings
local ASIDE = 0.6 -- studs between the truck and the trunk
local HURT = 45 -- health
local LOOK = 15 -- s between two looks at the forest
local MOST = 1.6 -- times the swings it should take
local SHORT, BRIEF = 6, 1.5 -- s: a tree that is down in less; what selling it costs then, the rest burns while the next one is cut
local SELLING, PIECE, ONE = 2.5, 0.035, 0.4 -- s that selling a tree takes, and for each piece more; without a truck
local PAID = 1.2 -- s until the last money is there
local OTHERS = 30 -- studs round another player whose trees are left alone

local WoodFarm = { BEST = "Best Money", BARS = 12, state = { text = "", doing = "", done = 0, total = 0, spent = 0 } }
local run, last = nil, nil
local forest, looked, looking = {}, -math.huge, false

function WoodFarm.running()
    return run ~= nil
end

function WoodFarm.stop()
    if run then
        run.going = false
        run.state.text, run.state.doing = "Stopping", "On my way back"
    end
end

function WoodFarm.uptime()
    local mine = run or last
    return mine and (mine.ended or os.clock()) - mine.began or 0
end

function WoodFarm.perHour()
    return WoodFarm.state.spent / math.max(WoodFarm.uptime(), 30) * 3600
end

function WoodFarm.history()
    local mine, list = run or last, {}
    local now = WoodFarm.uptime() // 60
    for index = math.max(0, now - WoodFarm.BARS + 1), now do
        table.insert(list, mine and mine.minutes[index] or 0)
    end
    return list
end

local function going(mine)
    return mine.going and mine.body.Alive()
end

-- The forest is gone through in the background: it takes some frames, and hardly changes.
local function look()
    if not looking and os.clock() - looked > LOOK then
        looking = true
        task.spawn(function()
            local ok, list = pcall(Trees.forest)
            if ok then
                forest = list
            end
            looked, looking = os.clock(), false
        end)
    end
end

local function stands(tree)
    local owner = tree.model:FindFirstChild("Owner")
    return tree.model.Parent ~= nil and tree.section.Parent == tree.model and tree.section.Size.Y > STUMP and tree.model:FindFirstChild("CutEvent") ~= nil
        and not (owner and owner.Value and owner.Value ~= Players.LocalPlayer)
end

-- $ a second, about.
local function rate(tree, axe, fast)
    local cut, sold = axe.time + 1, SELLING + tree.count * (fast and PIECE or ONE)
    return Trees.worth(tree) / (fast and axe.cooldown > TRIP and math.max(cut, sold) or fast and cut < SHORT and cut + BRIEF or cut + sold)
end

local function ranked(name, fast)
    local list, carried = {}, Trees.carried()
    for _, tree in ipairs(forest) do
        if (name == WoodFarm.BEST or tree.name == name) and stands(tree) then
            local axe = Trees.axe(tree.name, tree.section, carried)
            if axe then
                table.insert(list, { tree = tree, axe = axe, rate = rate(tree, axe, fast) })
            end
        end
    end
    table.sort(list, function(a, b)
        return a.rate > b.rate
    end)
    return list
end

-- The kinds that may be cut now, each once.
local function kinds()
    local name, list, seen = Config.get("farm.tree"), {}, {}
    for _, tree in ipairs(forest) do
        if not seen[tree.name] and (name == WoodFarm.BEST or tree.name == name) then
            seen[tree.name] = true
            table.insert(list, tree.name)
        end
    end
    return list
end

-- What it would cut with, in words.
function WoodFarm.axes()
    local list = {}
    for _, axe in ipairs(Trees.carried()) do
        table.insert(list, axe.title)
    end
    local text = #list == 0 and "You carry no axe" or "You carry: " .. table.concat(list, ", ")
    if Config.get("farm.axes") and not run then
        for _, one in ipairs(AxeRack.wanted(kinds())) do
            text ..= (". Fetches your %s for %s"):format(one.title, #one.names > 3 and "most trees" or table.concat(one.names, ", "))
        end
    end
    return text
end

function WoodFarm.offers()
    look()
    local list, seen = {}, {}
    for _, one in ipairs(ranked(WoodFarm.BEST, Config.get("farm.fast"))) do
        if not seen[one.tree.name] then
            seen[one.tree.name] = true
            table.insert(list, { name = one.tree.name, worth = Trees.worth(one.tree), seconds = Trees.worth(one.tree) / one.rate })
        end
    end
    return list
end

local function taken(tree)
    for _, player in ipairs(Players:GetPlayers()) do
        local root = player ~= Players.LocalPlayer and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if root and ((root.Position - tree.section.Position) * Vector3.new(1, 0, 1)).Magnitude < OTHERS then
            return true
        end
    end
    return false
end

-- Beside the trunk, the tree at the side of the truck where its seat is, and nothing of anybody's there.
local function stand(mine, tree)
    local truck, section = mine.truck, tree.section
    local cut = (section.CFrame * CFrame.new(0, -section.Size.Y / 2 + Trees.cutHeight(), 0)).Position
    local seat = truck.model:GetPivot():PointToObjectSpace(truck.seat.Position)
    local left = seat.X <= truck.middle.X
    local wide = (left and -truck.least.X or truck.most.X) + ASIDE + math.max(section.Size.X, section.Size.Z) / 2
    for side = 0, 7 do
        local turned = CFrame.Angles(0, side / 8 * math.pi * 2, 0)
        local pivot = turned + cut + turned * Vector3.new(left and wide or -wide, -truck.least.Y, -seat.Z)
        if Truck.room(truck, pivot, mine.logs) then
            return pivot
        end
    end
    return nil
end

local function pick(mine)
    for _, one in ipairs(ranked(Config.get("farm.tree"), mine.truck ~= nil)) do
        local tree = one.tree
        if (mine.skip[tree.model] or 0) < os.clock() then
            local place = nil
            if not taken(tree) then
                place = not mine.truck and tree.section.CFrame or stand(mine, tree)
            end
            if place then
                return { tree = tree, place = place, at = tree.section.Position, slow = one.axe.cooldown <= TRIP and one.axe.time > SHORT, swings = 0, most = math.ceil(Trees.swings(tree, one.axe) * MOST) + 3 }
            end
            mine.skip[tree.model] = os.clock() + 60
        end
    end
    return nil
end

local function owned(part)
    return isnetworkowner(part.AssemblyRootPart or part)
end

local function place(part, frame)
    local root = part.AssemblyRootPart or part
    if part.AssemblyRootPart then
        root.CFrame = frame * part.CFrame:ToObjectSpace(root.CFrame)
    else
        part.Parent:PivotTo(frame * part.CFrame:ToObjectSpace(part.Parent:GetPivot()))
    end
    root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
end

local function human()
    local character = Players.LocalPlayer.Character
    return character and character:FindFirstChildOfClass("Humanoid")
end

-- The middle of a log: its biggest piece. Looked for again only when it has lost some.
local function heart(model, info)
    local count = #model:GetChildren()
    if info.count ~= count or not info.part or info.part.Parent ~= model then
        local best, most, all, sections = nil, 0, 0, Trees.sections(model)
        for _, part in ipairs(sections) do
            local wood = part.Size.X * part.Size.Y * part.Size.Z
            all += wood
            if wood > most then
                best, most = part, wood
            end
        end
        info.count, info.part, info.wood, info.pieces = count, best, all, #sections
    end
    return info.part
end

-- What has been cut and is this player's joins the logs of this run.
local function adopt(mine)
    for index = #mine.cut, 1, -1 do
        local entry = mine.cut[index]
        local model = entry.model
        local part = model:FindFirstChild("WoodSection")
        local mines = Trees.isMine(model)
        if mines or part and Trees.isNobodys(model) and (part.Position - mine.furnace).Magnitude < NEAR then
            mine.logs[model] = mine.logs[model] or { tries = 0, free = not mines }
            table.remove(mine.cut, index)
        elseif os.clock() - entry.at > 2 or not model.Parent then
            table.remove(mine.cut, index)
        end
    end
end

-- One frame at the furnace: whatever is this client's goes in. Returns those that have to be got hold of, and how many are left at all.
local function feed(mine)
    adopt(mine)
    local open, left, twigs, wood, now = {}, 0, 0, 0, os.clock()
    for model, info in pairs(mine.logs) do
        local part = model.Parent and heart(model, info)
        if not part then
            mine.logs[model] = nil
        elseif model ~= mine.felled and info.tries < TRIES then
            local at = part.Position - mine.furnace
            local there = math.abs(at.X) < INSIDE.X and math.abs(at.Y) < INSIDE.Y and math.abs(at.Z) < INSIDE.Z
            local branchy = info.pieces > BRANCHY
            if info.wood > TWIG and not info.free then
                left += 1
                wood += info.wood
            else
                twigs += 1
            end
            if at.Magnitude < NEAR and owned(part) then
                if not info.at or not there and now - info.at > PUT * 2 or now - info.at > BURNS then
                    mine.slot = mine.slot % (#LANES * #LAYERS) + 1
                    info.spot = branchy and Vector3.zero or Vector3.new(LANES[(mine.slot - 1) % #LANES + 1], LAYERS[(mine.slot - 1) // #LANES + 1], 0)
                    info.at = now
                    info.tries += 1
                end
                if branchy or now - info.at < PUT then
                    place(part, CFrame.new(mine.furnace + info.spot) * LENGTHWISE)
                end
            elseif not (there and info.at and now - info.at < BURNS) then
                table.insert(open, { model = model, position = (part.AssemblyRootPart or part).Position, far = at.Magnitude >= NEAR, info = info })
            end
        end
    end
    mine.state.logs, mine.much = left, wood > ENOUGH or left > MANY
    if twigs > (mine.clean and 0 or TWIGS) then
        left += twigs
        mine.clean = true
    else
        mine.clean = nil
    end
    return open, left, twigs
end

-- One frame, wherever the truck is: the tree that it carries stays with it.
local function beat(mine)
    local model, part = mine.felled, nil
    if model then
        part = Trees.lowest(model)
    end
    if part and mine.lifted then
        local at = mine.pilot and mine.pilot.Frame().Position or part.Position
        if owned(part) then
            place(part, CFrame.new(at + Vector3.new(0, 12, 0)) * LENGTHWISE)
        end
    end
    RunService.Heartbeat:Wait()
end

local function pause(mine, seconds)
    local over = os.clock() + seconds
    repeat
        beat(mine)
    until os.clock() >= over
end

-- Over the most of them.
local function hover(mine, open)
    local best, most = nil, 0
    for _, one in ipairs(open) do
        if not one.far then
            local count = 0
            for _, other in ipairs(open) do
                local way = other.position - one.position
                count += math.abs(way.X) < 7 and math.abs(way.Z) < 8 and 1 or 0
            end
            if count > most then
                best, most = one, count
            end
        end
    end
    if best then
        local at = best.position
        mine.moved = os.clock()
        local spot = Vector3.new(at.X, math.clamp(at.Y, mine.furnace.Y - 4, mine.furnace.Y + 6), at.Z)
        if not mine.pilot.Over(spot) then -- somebody else's wood lies there as well
            best.info.tries += 1
        end
    end
    return best ~= nil
end

-- Brings the log that mine.felled is into the furnace. False: it did not come along.
local function bring(mine)
    local model = mine.felled
    local function root()
        local part = model.Parent and Trees.lowest(model)
        return part and (part.AssemblyRootPart or part)
    end
    local part, since = root(), os.clock()
    while part and going(mine) and not owned(part) and os.clock() - since < GRAB do
        beat(mine)
        part = root()
    end
    if not part or not owned(part) then
        mine.felled = nil
        return false
    end
    mine.lifted = true
    local ok, what = mine.pilot.Over(mine.furnace + ENTRANCE)
    for _, other in ipairs(not ok and WoodSeller.furnaces() or {}) do -- somebody else's wood lies there: the one beside it
        if not ok and other ~= mine.furnace then
            ok = mine.pilot.Over(other + ENTRANCE)
            mine.furnace = ok and other or mine.furnace
        end
    end
    if not ok then -- it keeps hold of the tree for a moment, so from higher up as well
        mine.state.blocked = what and what:GetFullName()
        mine.pilot.To(Truck.above(mine.truck, mine.furnace + ENTRANCE + Vector3.new(0, OVERHEAD, 0)))
        ok = true
    end
    local info = mine.logs[model]
    local over, middle = os.clock() + PUT, ok and info and heart(model, info)
    while middle and middle.Parent and os.clock() < over do -- from right over it into it
        if owned(middle) then
            place(middle, CFrame.new(mine.furnace) * LENGTHWISE)
        end
        RunService.Heartbeat:Wait()
    end
    mine.lifted, mine.felled, mine.moved = false, nil, os.clock()
    if ok and info and not info.counted then
        info.counted = true
        mine.state.done += 1
        mine.state.count = mine.state.done == 1 and "1 tree" or mine.state.done .. " trees"
    end
    return ok
end

-- At the furnace until then, or until nothing is left.
local function tend(mine, till)
    mine.state.doing = "Selling the wood"
    while going(mine) and os.clock() < till do
        local open, left = feed(mine)
        if left == 0 then
            return
        end
        local far = nil
        for _, one in ipairs(open) do
            far = far or one.far and one.info.wood > TWIG and one or nil
        end
        if far then -- lost on the way, or fell after the truck had left: fetched first, it is worth the most
            far.info.tries += 2
            if mine.pilot.Over(far.position) then
                mine.felled = far.model
                bring(mine)
            end
        elseif #open > 0 and os.clock() - mine.moved > STAY then
            hover(mine, open)
        end
        beat(mine)
    end
end

-- One swing at that tree.
local function swing(mine, job)
    local tree, body = job.tree, human()
    mine.state.doing = "Chopping " .. tree.name
    if mine.at ~= job then
        mine.pilot.To(job.place)
        mine.at, mine.moved = job, 0
        pause(mine, LAND)
    end
    local axe = Trees.axe(tree.name, tree.section)
    if not axe then
        mine.going, mine.why = false, "You have no axe with you"
        return
    elseif axe.tool.Parent ~= Players.LocalPlayer.Character then
        body:EquipTool(axe.tool)
        pause(mine, 0.2)
    end
    while going(mine) and os.clock() < Trees.rest(axe) do
        beat(mine)
    end
    if not going(mine) or not stands(tree) then
        return
    end
    Trees.cut(tree, axe)
    job.swings += 1
end

local function fallen(mine, job)
    adopt(mine)
    for model, info in pairs(mine.logs) do
        if info.tries == 0 and not info.at and model:FindFirstChild("TreeClass") and model.TreeClass.Value == job.tree.class then
            local part = Trees.lowest(model)
            if part and (part.Position - job.at).Magnitude < math.max(job.tree.section.Size.Y, 20) * 2 then
                return model
            end
        end
    end
    return nil
end

local function withTruck(mine)
    local state, job = mine.state, nil
    local own = setmetatable({}, { __index = function(_, model) -- also what has just snapped off and is not in the list yet
        return mine.logs[model] or not mine.before[model] and Trees.isMine(model) or Trees.isNobodys(model)
    end })
    mine.pilot = Truck.pilot(mine.body, mine.truck, { Mine = own, Wait = function(seconds)
        pause(mine, seconds)
    end })
    while going(mine) do
        look()
        if human().Health < HURT then
            mine.going, mine.why = false, "It hurts there, so I came back"
            break
        end
        local _, left, twigs = feed(mine)
        if job and job.swings > 0 and fallen(mine, job) then -- a moment after the truck had left
            job = nil
        end
        job = job or pick(mine)
        if not job and left == 0 and twigs > 0 then -- nothing better to do
            mine.clean, left = true, twigs
        end
        local untouched, time = not job or job.swings == 0, Trees.ready - os.clock()
        if left > 0 and (untouched and (not job or job.slow or mine.much) or time > (mine.at and TRIP or BACK + 0.1)) then
            mine.at = nil
            tend(mine, untouched and math.max(os.clock() + 0.3, Trees.ready - BACK) or Trees.ready - BACK)
        elseif not job then
            state.doing = looked < 0 and "Looking for trees" or "Waiting for trees to grow"
            if looked > 0 and mine.pilot.Frame() ~= mine.truck.home then
                mine.pilot.Home()
                mine.at = nil
            end
            pause(mine, 0.5)
        else
            swing(mine, job)
            local over, model = os.clock() + FALLS, nil
            repeat
                beat(mine)
                model = fallen(mine, job)
            until model or os.clock() > over or not going(mine)
            if model then
                mine.skip[job.tree.model] = os.clock() + 300
                Trees.through(job.tree.name, job.tree.section)
                mine.felled = model
                state.doing = "Off to the furnace"
                bring(mine)
                mine.at, job = nil, nil
                look()
            elseif not stands(job.tree) or job.swings > job.most then
                mine.skip[job.tree.model] = os.clock() + 300
                job = nil
            end
            state.share = job and math.min(job.swings / job.most * MOST, 1) or 0
        end
    end
    mine.pilot.Home()
    mine.body.Leave()
end

local function onFoot(mine)
    local state = mine.state
    mine.carry = WoodCarry.new(mine.body, function()
        return going(mine)
    end)
    while going(mine) do
        look()
        local job = pick(mine)
        if job then
            mine.skip[job.tree.model] = os.clock() + 300
            mine.name = job.tree.name
            table.clear(mine.fresh)
            state.doing = "Chopping " .. mine.name
            local model = Woodcutter.fell(mine, job.tree)
            if model then
                state.doing = "Selling the wood"
                if WoodSeller.burn(mine, model) then
                    state.done += 1
                    state.count = state.done == 1 and "1 tree" or state.done .. " trees"
                end
            end
        else
            state.doing = looked < 0 and "Looking for trees" or "Waiting for trees to grow"
            mine.carry.Travel(mine.body.Home)
            task.wait(0.5)
        end
    end
    if mine.body.Alive() then
        mine.carry.Travel(mine.body.Home)
    end
end

function WoodFarm.start()
    local name = Config.get("farm.tree")
    local furnace = WoodSeller.furnace()
    if run then
        return false, "Already farming"
    elseif AutoBuy.running() then
        return false, "Auto Buy is still buying"
    elseif Organiser.running() then
        return false, "Your items are still being moved"
    elseif Config.get("opener.enabled") then
        return false, "Switch the Gift Opener off first, both need your character"
    elseif not Trees.axe(name == WoodFarm.BEST and "Oak" or name) and #(Config.get("farm.axes") and AxeRack.wanted({ "Oak" }) or {}) == 0 then
        return false, "You need an axe for that"
    elseif not furnace then
        return false, "The wood dropoff is not there"
    end
    Config.set("fly.enabled", false)
    local character = Players.LocalPlayer.Character
    local inHand = character and character:FindFirstChildOfClass("Tool")
    local body, why = Phantom.start()
    if not body then
        return false, why == "Get out of the vehicle first, or switch Truck Buy on" and "Get out of the vehicle first" or why
    end
    local state = { text = "Farming wood", doing = "Getting ready", done = 0, total = 0, spent = 0, count = "0 trees", share = 0 }
    local mine = { going = true, body = body, home = body.Home, state = state, furnace = furnace, logs = {}, cut = {}, fresh = {}, before = {}, skip = {}, minutes = {}, slot = 0, moved = 0, began = os.clock() }
    for _, model in ipairs(Trees.logs():GetChildren()) do
        local own, part = Trees.isMine(model), model:FindFirstChild("WoodSection")
        if part and (part.Position - furnace).Magnitude < NEAR and (own or Trees.isNobodys(model)) then -- left over from last time
            mine.logs[model] = { tries = 0, free = not own }
        elseif own then
            mine.before[model] = true
        end
    end
    run, last, WoodFarm.state = mine, mine, state
    local link = Trees.logs().ChildAdded:Connect(function(model)
        if model:IsA("Model") then
            if mine.truck then
                table.insert(mine.cut, { model = model, at = os.clock() })
            else
                table.insert(mine.fresh, model)
            end
        end
    end)
    local money = Stats.money()
    TaskManager:Loop("farm.money", 0.2, function()
        local now = Stats.money()
        if now and money and now > money then -- what the player spends meanwhile does not count against it
            state.spent += now - money
            local minute = WoodFarm.uptime() // 60
            mine.minutes[minute] = (mine.minutes[minute] or 0) + now - money
        end
        money = now or money
        return run == mine or mine.ended == nil or os.clock() - mine.ended < PAID
    end)
    task.spawn(function()
        local ok, wrong = xpcall(function()
            if Config.get("farm.axes") then
                look()
                local over = os.clock() + 3
                while looked < 0 and mine.going and os.clock() < over do
                    task.wait()
                end
                state.doing = "Fetching your axes"
                AxeRack.take(body, AxeRack.wanted(kinds()), function()
                    return going(mine)
                end)
            end
            if Config.get("farm.fast") then
                local truck = Truck.find(body.Home.Position)
                if truck and mine.going and body.Board(truck) then
                    mine.truck = truck
                    withTruck(mine)
                    return
                elseif mine.going and WoodFarm.OnFoot then
                    WoodFarm.OnFoot()
                end
            end
            state.text = "Farming wood on foot"
            onFoot(mine)
        end, debug.traceback)
        if not ok then
            Logger.error("Autofarm: " .. tostring(wrong))
        end
        link:Disconnect()
        local alive = body.Alive()
        if alive then
            state.doing = "Putting your axes back"
            AxeRack.giveBack(body)
        end
        if alive then
            human():UnequipTools()
            if inHand and inHand.Parent == Players.LocalPlayer:FindFirstChildOfClass("Backpack") then
                human():EquipTool(inHand)
            end
        end
        body.Stop()
        local rest = {}
        for model in pairs(mine.logs) do
            if Trees.isMine(model) then
                table.insert(rest, model)
            end
        end
        TreeSelect.add(rest) -- Sell Selected takes them
        mine.ended = os.clock()
        run = nil
        local result = not ok and "Something went wrong, see the log" or not alive and "Your character died" or mine.why or "Stopped"
        state.text, state.doing = result, result
        if WoodFarm.OnEnd then
            WoodFarm.OnEnd(state, result)
        end
    end)
    return true
end

function WoodFarm.unload()
    WoodFarm.OnEnd, WoodFarm.OnFoot = nil, nil
    if run then
        run.going = false
        run.body.Stop()
    end
end

return WoodFarm
