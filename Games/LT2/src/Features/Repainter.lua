--[[
    Features/Repainter.lua
    The vehicle spawner: presses the spawn button of the chosen pads again and again until the vehicle comes in the chosen colour.

        Repainter.start(pads, colour, budget) -> true, or false and why      budget: $ in this run at most
        Repainter.running()    Repainter.stop()    Repainter.unload()
        Repainter.state = { text, doing, done, total, rolls, spent }
        Repainter.OnEnd = function(state, text)

    Every spawn costs money and takes the vehicle that stands there away. So a vehicle that carries something, that somebody sits in or that pulls a trailer is
    never replaced: that is looked at again before every single press. One pad at a time.
    NOT run live yet (owner: do not test the spawner first). Read there: pads, their price, SpawnId and Color (Game/Vehicles.lua). Assumed: that the button
    takes RemoteProxy like every other button, that the server wants the character near it (it goes there when nothing comes), and how long a spawn takes.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Phantom = require("Features/Phantom")
local Vehicles = require("Game/Vehicles")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ANSWER = 3.5 -- s until a press counts as not taken
local ARRIVE = 5 -- s until the new vehicle is there with its colour
local PRESSED = 1.5 -- s that a press is still waited for after Stop
local REST = 0.5 -- s between two presses
local TRIES = 3 -- presses of one pad that nothing comes of
local ABOVE = 9 -- studs over the button: closer the server might sit the character down in the vehicle

local Repainter = { state = { text = "", doing = "", done = 0, total = 0, rolls = 0, spent = 0 } }
local run = nil

local function money()
    local stats = Players.LocalPlayer:FindFirstChild("leaderstats")
    local value = stats and stats:FindFirstChild("Money")
    return value and tonumber(value.Value) or 0
end

function Repainter.running()
    return run ~= nil
end

function Repainter.stop()
    if run then
        run.going = false
        run.state.text, run.state.doing = "Stopping", "Stopping"
    end
end

local function untilTrue(mine, seconds, fn)
    local began = os.clock()
    repeat
        local found = fn()
        if found then
            return found
        end
        task.wait()
        local gone = os.clock() - began
    until gone > seconds or not mine.going and gone > PRESSED -- one that is paid already is waited for, and counted
    return fn()
end

-- The reason why its vehicle has to stay, or nil.
local function keep(vehicle)
    if not vehicle then
        return nil
    elseif Vehicles.occupied(vehicle) then
        return "somebody sits in it"
    elseif Vehicles.hitched(vehicle) then
        return "it has a trailer"
    elseif Vehicles.loaded(vehicle) > 0 then
        return "it is loaded"
    end
    return nil
end

-- One pad until it has the colour. Returns what became of it when it did not.
local function paint(mine, pad)
    local state, silent = mine.state, 0
    while mine.going do
        if not pad.Parent then
            return "it is gone"
        end
        local vehicle = Vehicles.ofPad(pad)
        if vehicle and Vehicles.colour(vehicle) == mine.colour then
            state.done += 1
            return nil
        end
        local why = keep(vehicle)
        if why then
            return why
        end
        local cost = Vehicles.cost(pad)
        if not cost then
            return "it does not say its price"
        elseif state.spent + cost > mine.budget then
            mine.over = "Spend Limit reached"
            return "the limit is reached"
        elseif money() < cost then
            mine.over = "Out of money"
            return "out of money"
        end
        local remote = ReplicatedStorage:FindFirstChild("Interaction") and ReplicatedStorage.Interaction:FindFirstChild("RemoteProxy")
        if not remote then
            return "the game's button is not there"
        end
        local before, had, wealth = Vehicles.idOf(pad), vehicle, money()
        state.doing = ("Rolling %s, %d so far"):format(Vehicles.title(pad), state.rolls)
        remote:FireServer(pad.ButtonRemote_SpawnButton)
        local came = untilTrue(mine, ANSWER, function()
            local id = Vehicles.idOf(pad)
            return id and id ~= 0 and id ~= before
        end)
        if not came then
            local paid = wealth - money()
            if paid > 0 then
                state.spent += paid
                return "it took money and nothing came"
            end
            silent += 1
            if silent >= TRIES then
                return "its button does nothing"
            elseif mine.going and not mine.body then -- perhaps from too far away
                local body, reason = Phantom.start()
                if not body then
                    return reason
                end
                mine.body = body
            end
            if mine.body then
                mine.body.Put(CFrame.new(pad.SpawnButton.Position + Vector3.new(0, ABOVE, 0)))
                task.wait(0.4)
            end
        else
            silent = 0
            state.rolls += 1
            local new = untilTrue(mine, ARRIVE, function()
                local found = Vehicles.ofPad(pad)
                return found and found ~= had and Vehicles.colour(found) and found or nil
            end)
            local paid = wealth - money()
            state.spent += paid > 0 and paid or cost
            local colour = new and Vehicles.colour(new)
            if colour then
                mine.seen[colour] = (mine.seen[colour] or 0) + 1
            elseif mine.going then
                return "the new one did not come"
            end
            if colour ~= mine.colour then
                task.wait(REST)
            end
        end
    end
    return "stopped"
end

function Repainter.start(pads, colour, budget)
    if run then
        return false, "Still rolling"
    elseif #pads == 0 then
        return false, "Choose your spawn pads first"
    elseif Phantom.busy() then
        return false, "Your character is busy with something else"
    end
    local state = { text = "Rolling for " .. colour, doing = "Rolling", done = 0, total = #pads, rolls = 0, spent = 0 }
    local mine = { going = true, state = state, colour = colour, budget = budget, seen = {} }
    run, Repainter.state = mine, state
    task.spawn(function()
        local left = {} -- reason -> pads
        local ok, wrong = xpcall(function()
            for _, pad in ipairs(pads) do
                if not mine.going or mine.over then
                    break
                end
                local why = paint(mine, pad)
                if why and why ~= "stopped" then
                    left[why] = (left[why] or 0) + 1
                    Logger.info(("Vehicle: a %s keeps its colour: %s"):format(pad.Parent and Vehicles.title(pad) or "vehicle", why))
                end
            end
        end, debug.traceback)
        if not ok then
            Logger.error("Vehicle: " .. tostring(wrong))
        end
        if mine.body then
            mine.body.Stop()
        end
        run = nil
        local reason, most = nil, 0
        for why, number in pairs(left) do
            if number > most then
                reason, most = why, number
            end
        end
        local result = not ok and "Something went wrong, see the log" or not mine.going and "Stopped" or mine.over
            or state.done == state.total and "Done" or ("%d left as %s: %s"):format(state.total - state.done, state.total - state.done == 1 and "it is" or "they are", reason or "stopped")
        state.text, state.doing = result, result
        local seen = {}
        for name, number in pairs(mine.seen) do
            table.insert(seen, number .. "x " .. name)
        end
        table.sort(seen)
        Logger.info(("Vehicle: %d of %d are %s after %d rolls for $%d. %s. Came: %s"):format(state.done, state.total, colour, state.rolls, state.spent, result, #seen > 0 and table.concat(seen, ", ") or "nothing"))
        if Repainter.OnEnd then
            Repainter.OnEnd(state, result)
        end
    end)
    return true
end

function Repainter.unload()
    Repainter.OnEnd = nil
    Repainter.stop()
    if run and run.body then
        run.body.Stop()
    end
end

return Repainter
