--[[
    Features/WoodSeller.lua
    Sells cut trees and planks at Wood R Us: the real character brings one after the other to the wood dropoff, the player walks on as a phantom.

        WoodSeller.start(models) -> true, or false and why      only the player's own
        WoodSeller.running()    WoodSeller.stop()    WoodSeller.state = { text, doing, done, total, spent }     spent: the money that came in
        WoodSeller.OnEnd = function(state, text)     WoodSeller.unload()

    Seen live 2026-12-26: the dropoff burns what is held in one of its two furnaces (the box between BoundsA and BoundsB of Stores.WoodRUs.Furnace),
    about once a second, and pays at once. A tree goes in pieces: what does not burn at once snaps off and lies beside the furnace as logs of its own (up to
    half the wood), so those are thrown in as well before a tree counts as sold.
    The furnace is 10 studs wide with rollers on its floor along Z: whatever lies on them lengthwise is burnt about a second later without being held; laid
    across, a branch of 13 studs rests on the walls and rolls off. A piece with branches of its own pressed down there is pushed out through the floor and gone:
    those are held in the middle like the tree. No talking to anybody is needed.
    Planks (live the same day): they go whole. One that is let go in the furnace burns within 0.4 to 1.9 s, also when several are in it, and it may be put there while the
    character stays at the pile. Elm planks pay $10 for a cubic stud.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Phantom = require("Features/Phantom")
local Stats = require("Features/Stats")
local TreeSelect = require("Features/TreeSelect")
local Trees = require("Game/Trees")
local WoodCarry = require("Features/WoodCarry")

local Workspace = game:GetService("Workspace")

local HOLD = 0.1 -- s between two looks
local LENGTHWISE = CFrame.Angles(math.pi / 2, 0, 0) -- a piece of a tree is long along its own Y
local FLOOR = -2.4 -- studs from the middle of the furnace to where a piece lies on the rollers
local LANES = { -2.5, 0, 2.5 } -- studs to the side: pieces beside each other, not in each other
local BURN = 1.6 -- s a piece is held in the furnace; the game hands it over for 1.75
local LONGEST = 45 -- s for one tree
local REFUSED = 3 -- times in a row that nothing is handed over
local TOSS = 0.12 -- s a snapped off piece is held in the furnace; it burns by itself afterwards
local BESIDE = 45 -- studs round the furnace where such pieces lie
local LOST = -60 -- height below which a piece is gone
local TWIGS = 3 -- pieces that hang together and may be thrown in; more are held
local AGAIN = 1.4 -- s until a piece that was thrown in is asked for again: it burns within about 1.2
local GIVE_UP = 4 -- times that nothing is handed over
local SWEEP = 90 -- s for the pieces of one tree
local TRIES = 2 -- asks for one piece before the next one
local OVER = 10 -- studs over the furnace, where the character waits meanwhile
local PLANK = 0.1 -- s a plank is held in the furnace before the next one is taken
local LAYER = 2.2 -- studs between the two layers of planks
local CROWD = 9 -- planks in the furnace at a time
local LONG = 9 -- studs: longer ones are held until they burn
local SLOW, BACK = 3, 0.6 -- s until one that is still in the furnace, or that is not there any more, is taken again
local PLANK_TRIES = 4
local PAID = 1.2 -- s until the last money is there

local WoodSeller = { state = { text = "", doing = "", done = 0, total = 0 } }
local run = nil

function WoodSeller.running()
    return run ~= nil
end

function WoodSeller.stop()
    if run then
        run.going = false
        run.state.text, run.state.doing = "Stopping", "On my way back"
    end
end

-- The middle of each furnace of the wood dropoff.
function WoodSeller.furnaces()
    local list = {}
    local stores = Workspace:FindFirstChild("Stores")
    local store = stores and stores:FindFirstChild("WoodRUs")
    for _, model in ipairs(store and store:GetChildren() or {}) do
        local a, b = model:FindFirstChild("BoundsA"), model:FindFirstChild("BoundsB")
        if model.Name == "Furnace" and a and b then
            table.insert(list, (a.Position + b.Position) / 2)
        end
    end
    return list
end

function WoodSeller.furnace()
    return WoodSeller.furnaces()[1]
end

local function heaviest(model, part)
    local best, most = part, 0
    for _, other in ipairs(Trees.sections(model)) do
        local wood = other.Size.X * other.Size.Y * other.Size.Z
        if wood > most and (other.AssemblyRootPart or other) == (part.AssemblyRootPart or part) then
            best, most = other, wood
        end
    end
    return best
end

local function gone(model)
    return not model.Parent or #Trees.sections(model) == 0
end

-- In the middle of the furnace until that piece is burnt or the game takes it back.
local function hold(mine, part)
    local goal, since = CFrame.new(mine.furnace) * LENGTHWISE, os.clock()
    local there = (part.Position - mine.furnace).Magnitude < 40 or mine.carry.Fly(part, goal, HOLD)
    while there and mine.going and os.clock() - since < BURN do
        there = mine.carry.Keep(part, goal, HOLD)
    end
end

local function sell(mine, model)
    local began, refused = os.clock(), 0
    while mine.going and mine.body.Alive() and not gone(model) and os.clock() - began < LONGEST and refused < REFUSED do
        local part = mine.carry.Take(model)
        if part then
            refused = 0
            hold(mine, heaviest(model, part))
        elseif not gone(model) then
            refused += 1
        end
    end
    return gone(model)
end

-- The player's logs beside the furnace that were not there when the sale began.
local function scraps(mine)
    local list = {}
    for _, model in ipairs(Trees.mine()) do
        local at = Trees.sections(model)[1].Position
        if not mine.before[model] and at.Y > LOST and (at - mine.furnace).Magnitude < BESIDE then
            table.insert(list, model)
        end
    end
    return list
end

local function sweep(mine)
    local thrown, refused, lane = {}, {}, 0
    local over = os.clock() + SWEEP
    while mine.going and mine.body.Alive() and os.clock() < over do
        local waiting, best, lowest = false, nil, math.huge
        for _, model in ipairs(scraps(mine)) do
            if (refused[model] or 0) < GIVE_UP then
                waiting = true
                local height = Trees.sections(model)[1].Position.Y
                if height < lowest and os.clock() - (thrown[model] or -AGAIN) >= AGAIN then -- what slips through the floor first
                    best, lowest = model, height
                end
            end
        end
        if not waiting then
            break
        end
        if best then
            mine.carry.Travel(CFrame.new(mine.furnace + Vector3.new(0, OVER, 0)))
            local twigs = #Trees.sections(best) <= TWIGS
            local part = mine.carry.Take(best, TRIES)
            if part and twigs then
                lane = lane % #LANES + 1
                mine.carry.Keep(part, CFrame.new(mine.furnace + Vector3.new(LANES[lane], FLOOR, 0)) * LENGTHWISE, TOSS)
            elseif part then
                hold(mine, heaviest(best, part))
            else
                refused[best] = (refused[best] or 0) + 1
            end
            thrown[best] = twigs and os.clock() or nil
        else
            task.wait(HOLD)
        end
    end
    return #scraps(mine) == 0
end

-- For Features/WoodFarm.lua: one tree into the furnace, on foot. mine: going, body, carry, furnace, before.
function WoodSeller.burn(mine, model)
    local sold = sell(mine, model)
    return sweep(mine) and sold
end

local function sellPlanks(mine)
    local state, open, inside, tries, slot = mine.state, mine.planks, {}, {}, 0
    local last = mine.body.Home.Position
    state.doing = "Selling planks"
    while mine.going and mine.body.Alive() and (#open > 0 or next(inside)) do
        local crowd = 0
        for plank, since in pairs(table.clone(inside)) do
            local part, after = plank:FindFirstChild("WoodSection"), os.clock() - since
            if gone(plank) or not part then
                inside[plank] = nil
                state.done += 1
                TreeSelect.remove(plank)
            elseif after > SLOW or after > BACK and (part.Position - mine.furnace).Magnitude > BESIDE then
                inside[plank] = nil
                table.insert(open, plank)
            else
                crowd += 1
            end
        end
        local best, least = nil, math.huge
        for index = #open, 1, -1 do
            local part = open[index]:FindFirstChild("WoodSection")
            if not part or not open[index].Parent then -- somebody took it, or it burnt after all
                TreeSelect.remove(table.remove(open, index))
                state.done += 1
            elseif (part.Position - last).Magnitude < least then
                best, least = index, (part.Position - last).Magnitude
            end
        end
        if best and crowd < CROWD then
            local plank = table.remove(open, best)
            last = plank.WoodSection.Position
            tries[plank] = (tries[plank] or 0) + 1
            local part = mine.carry.Take(plank, TRIES + 1)
            if part then
                slot = slot % (#LANES * 2) + 1
                local size = part.Size
                if math.max(size.X, size.Y, size.Z) > LONG then
                    hold(mine, part)
                else
                    local place = Vector3.new(LANES[(slot - 1) % #LANES + 1], FLOOR + (slot > #LANES and LAYER or 0), 0)
                    mine.carry.Keep(part, CFrame.new(mine.furnace + place) * LENGTHWISE, PLANK)
                end
                inside[plank] = os.clock()
            elseif tries[plank] < PLANK_TRIES then
                table.insert(open, plank)
            else
                mine.left += 1
            end
            if inside[plank] and tries[plank] > PLANK_TRIES then
                inside[plank] = nil
                mine.left += 1
            end
        else
            task.wait()
        end
    end
end

local function work(mine)
    local state = mine.state
    sellPlanks(mine)
    for _, model in ipairs(mine.models) do
        if not mine.going or not mine.body.Alive() then
            break
        end
        if model.Parent and Trees.isMine(model) then
            state.doing = "Selling " .. Trees.nameOf(model)
            local sold = sell(mine, model)
            if sweep(mine) and sold then
                state.done += 1
                TreeSelect.remove(model)
            elseif mine.going then
                mine.left += 1
            end
        end
    end
end

function WoodSeller.start(models)
    local list, planks = {}, {}
    for _, model in ipairs(models) do
        if model.Parent and Trees.isMine(model) then
            table.insert(list, model)
        elseif Trees.isPlank(model) then
            table.insert(planks, model)
        end
    end
    local furnace = WoodSeller.furnace()
    if run then
        return false, "Still selling"
    elseif #list + #planks == 0 then
        return false, "Select trees or planks first"
    elseif Config.get("opener.enabled") then
        return false, "Switch the Gift Opener off first, both need your character"
    elseif not furnace then
        return false, "The wood dropoff is not there"
    end
    Config.set("fly.enabled", false)
    local body, why = Phantom.start()
    if not body then
        return false, why == "Get out of the vehicle first, or switch Truck Buy on" and "Get out of the vehicle first" or why
    end
    local from = body.Home.Position
    table.sort(list, function(a, b)
        return (Trees.lowest(a).Position - from).Magnitude < (Trees.lowest(b).Position - from).Magnitude
    end)
    local money = Stats.money() or 0
    local state = { text = "Selling wood", doing = "Getting ready", done = 0, total = #list + #planks, spent = 0 }
    local mine = { going = true, body = body, models = list, planks = planks, state = state, left = 0, furnace = furnace, before = {} }
    for _, model in ipairs(Trees.mine()) do
        mine.before[model] = true
    end
    mine.carry = WoodCarry.new(body, function()
        return mine.going and body.Alive()
    end)
    run, WoodSeller.state = mine, state
    local function count()
        state.spent = math.max(state.spent, (Stats.money() or money) - money)
    end
    task.spawn(function()
        while run == mine do
            count()
            task.wait(0.2)
        end
    end)
    task.spawn(function()
        local ok, wrong = xpcall(work, debug.traceback, mine)
        if not ok then
            Logger.error("Selling wood: " .. tostring(wrong))
        end
        TreeSelect.add(scraps(mine)) -- stopped halfway: pressing Sell again sells the rest
        local alive = body.Alive()
        if alive then
            mine.carry.Travel(body.Home)
        end
        body.Stop()
        task.wait(PAID)
        count()
        run = nil
        local result = not ok and "Something went wrong, see the log" or not alive and "Your character died" or not mine.going and "Stopped"
            or mine.left > 0 and ("%d did not burn completely"):format(mine.left) or "Done"
        state.text, state.doing = result, result
        if WoodSeller.OnEnd then
            WoodSeller.OnEnd(state, result)
        end
    end)
    return true
end

function WoodSeller.unload()
    WoodSeller.OnEnd = nil
    if run then
        run.going = false
        run.body.Stop()
    end
end

return WoodSeller
