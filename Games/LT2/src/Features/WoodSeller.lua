--[[
    Features/WoodSeller.lua
    Sells cut trees at Wood R Us: the real character brings one after the other to the wood dropoff, the player walks on as a phantom.

        WoodSeller.start(models) -> true, or false and why      only the player's own
        WoodSeller.running()    WoodSeller.stop()    WoodSeller.state = { text, doing, done, total, spent }     spent: the money that came in
        WoodSeller.OnEnd = function(state, text)     WoodSeller.unload()

    Seen live 2026-12-26: the dropoff burns what is held in one of its two furnaces (the box between BoundsA and BoundsB of Stores.WoodRUs.Furnace),
    about once a second, and pays at once. A big tree goes in pieces: the rest falls apart and is asked for again. No talking to anybody is needed.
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
local BURN = 1.6 -- s a piece is held in the furnace; the game hands it over for 1.75
local LONGEST = 45 -- s for one tree
local REFUSED = 3 -- times in a row that nothing is handed over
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

-- The middle of a furnace of the wood dropoff.
function WoodSeller.furnace()
    local stores = Workspace:FindFirstChild("Stores")
    local store = stores and stores:FindFirstChild("WoodRUs")
    for _, model in ipairs(store and store:GetChildren() or {}) do
        local a, b = model:FindFirstChild("BoundsA"), model:FindFirstChild("BoundsB")
        if model.Name == "Furnace" and a and b then
            return (a.Position + b.Position) / 2
        end
    end
    return nil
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

local function sell(mine, model)
    local began, refused = os.clock(), 0
    while mine.going and mine.body.Alive() and not gone(model) and os.clock() - began < LONGEST and refused < REFUSED do
        local part = mine.carry.Take(model)
        if part then
            refused = 0
            part = heaviest(model, part)
            local goal = CFrame.new(mine.furnace) * CFrame.Angles(0, 0, math.pi / 2)
            local since = os.clock()
            local there = (part.Position - mine.furnace).Magnitude < 40 or mine.carry.Fly(part, goal, HOLD)
            while there and mine.going and os.clock() - since < BURN do
                there = mine.carry.Keep(part, goal, HOLD)
            end
        elseif not gone(model) then
            refused += 1
        end
    end
    return gone(model)
end

local function work(mine)
    local state = mine.state
    for _, model in ipairs(mine.models) do
        if not mine.going or not mine.body.Alive() then
            break
        end
        if model.Parent and Trees.isMine(model) then
            state.doing = "Selling " .. Trees.nameOf(model)
            if sell(mine, model) then
                state.done += 1
                TreeSelect.remove(model)
            elseif mine.going then
                mine.left += 1
            end
        end
    end
end

function WoodSeller.start(models)
    local list = {}
    for _, model in ipairs(models) do
        if model.Parent and Trees.isMine(model) then
            table.insert(list, model)
        end
    end
    local furnace = WoodSeller.furnace()
    if run then
        return false, "Still selling"
    elseif #list == 0 then
        return false, "Select a tree first"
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
    local state = { text = "Selling trees", doing = "Getting ready", done = 0, total = #list, spent = 0 }
    local mine = { going = true, body = body, models = list, state = state, left = 0, furnace = furnace }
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
            Logger.error("Selling trees: " .. tostring(wrong))
        end
        local alive = body.Alive()
        if alive then
            mine.carry.Travel(body.Home)
        end
        body.Stop()
        task.wait(PAID)
        count()
        run = nil
        local result = not ok and "Something went wrong, see the log" or not alive and "Your character died" or not mine.going and "Stopped"
            or mine.left > 0 and ("%d would not go into the furnace"):format(mine.left) or "Done"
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
