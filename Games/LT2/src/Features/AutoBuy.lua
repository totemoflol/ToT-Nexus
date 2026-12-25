--[[
    Features/AutoBuy.lua
    Buys things in the shops and brings them to where the player pressed Purchase, with the player's own money.

    In rounds: the character goes to the shelf, is handed a box (as when dragging it) and puts it on the counter, the next one beside or on top of it,
    until the counter is full, FILL is over or nothing is left to buy. The cashier sells everything that lies there at once (Game/Cashier.lua), then the boxes go
    to the player one after the other. The player walks on as a phantom meanwhile (Features/Phantom.lua).

        AutoBuy.start(items, amount, { open }) -> true, or false and why     items: from Shop.list(); amount: of each (a blueprint: one)
        AutoBuy.stop()          what is paid is still brought, but not opened any more
        AutoBuy.running()       AutoBuy.state -> { text, done, total, spent }
        AutoBuy.OnEnd = function(state, why) end
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Cashier = require("Game/Cashier")
local Items = require("Game/Items")
local Logger = require("Core/Logger")
local Phantom = require("Features/Phantom")
local Shop = require("Game/Shop")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ROUND = 12 -- boxes at a time
local FILL = 2.6 -- s of laying down: the game forgets after some four seconds who put a box there
local HIGH = 5 -- studs of boxes on top of each other on the counter
local NEAR = 13 -- studs: boxes that near are handed over without going there (granted at 17, refused at 30.6, live)
local GRAB = 2 -- s to be handed a box
local SETTLE = 0.1 -- s for a move to reach the server
local ARRIVE = 0.12 -- s, the same for a box brought to the player: 0 of 16 jumped back at 0.1 s, 3 of 16 at 0.07 (live)
local STRAY = 40 -- studs from where it was put: it may roll, but not that far
local OPENING = 6 -- s for one box to open (2.1 and 2.6 were measured)
local HOP = 0.05 -- s after the character was put somewhere
local NOTICE = 0.3 -- s until the cashier has seen the last box. Asking earlier names fewer, and the next question has to wait 0.7 s (live)
local PAY = 6 -- s of asking for one round
local MEET = 6 -- s to get to know a cashier
local QUIET = 2 -- rounds in a row that the cashier did not sell
local REFILL = 90 -- s to wait for a shelf
local FAILS = 6 -- boxes in a row that could not be fetched
local OPENS = { Tool = true, ["Loose Item"] = true } -- everything else is placed by hand when its box is opened
local WIDE, DEEP, GAP = 16, 16, 0.4 -- studs: how the boxes are laid out before the player

local AutoBuy = { state = { text = "", done = 0, total = 0, spent = 0 }, OnEnd = nil }
local run = nil

local function money()
    local stats = Players.LocalPlayer:FindFirstChild("leaderstats")
    local value = stats and stats:FindFirstChild("Money")
    return value and tonumber(value.Value) or 0
end

local function finish(mine, why)
    if mine.going then
        mine.going, mine.why = false, why
    end
end

local function paid(entry)
    local model = entry.model
    return model:FindFirstChild("PurchasedBoxItemName") ~= nil or model.Parent ~= nil and model.Parent.Name == "PlayerModels"
end

-- Carrying ---------------------------------------------------------------------------------------------------------------

local function go(mine, position)
    mine.body.Put(CFrame.new(position))
    mine.at = position
    task.wait(HOP)
end

-- The box in the hands of this client.
local function hold(mine, model, part)
    if mine.at and (mine.at - part.Position).Magnitude <= NEAR then
        if Items.grab(model, GRAB / 4) then
            return true
        end
    end
    go(mine, part.Position + Vector3.new(0, 3, 0))
    return Items.grab(model, GRAB)
end

-- Rows of boxes, layer on layer: pack:Next(size) -> x, y, z of the middle (from a corner), or nil when it would be higher than allowed.
local function newPack(wide, deep, high)
    local pack = { x = 0, y = 0, z = 0, row = 0, layer = 0, count = 0 }
    function pack:Next(size)
        local x, y, z, row, layer = self.x, self.y, self.z, self.row, self.layer
        if x > 0 and x + size.X > wide then
            x, z, row = 0, z + row + GAP, 0
        end
        if z > 0 and z + size.Z > deep then
            x, z, row, y, layer = 0, 0, 0, y + layer + 0.05, 0
        end
        if self.count > 0 and (y + size.Y > high or size.X > wide or size.Z > deep) then
            return nil
        end
        self.x, self.y, self.z, self.row, self.layer = x + size.X + GAP, y, z, math.max(row, size.Z), math.max(layer, size.Y)
        self.count += 1
        return x + size.X / 2, y + size.Y / 2, z + size.Z / 2
    end
    return pack
end

-- The next free place on the counter; a box that is too big for it comes alone, in the middle.
local function counterFrame(pack, counter, size)
    local top = counter.CFrame * CFrame.new(0, counter.Size.Y / 2 + 0.05, 0)
    local turned = (size.X >= size.Z) == (counter.Size.X >= counter.Size.Z) -- its short side along the counter: more fit
        and math.max(size.X, size.Z) <= math.min(counter.Size.X, counter.Size.Z)
    local lies = turned and Vector3.new(size.Z, size.Y, size.X) or size
    local x, y, z = pack:Next(lies)
    if not x then
        return nil
    elseif lies.X > counter.Size.X or lies.Z > counter.Size.Z then
        x, z = counter.Size.X / 2, counter.Size.Z / 2
    end
    return top * CFrame.new(x - counter.Size.X / 2, y, z - counter.Size.Z / 2) * (turned and CFrame.Angles(0, math.rad(90), 0) or CFrame.identity)
end

local function nextSpot(mine, size)
    local x, y, z = mine.pack:Next(size)
    return mine.target * CFrame.new(x - WIDE / 2, y + 0.1, -z - 4)
end

local function deliver(mine, entry)
    mine.state.text = "Bringing " .. entry.want.item.name
    if Items.held(entry.model) or hold(mine, entry.model, entry.part) then
        entry.spot = entry.spot or nextSpot(mine, entry.part.Size)
        Items.place(entry.model, entry.spot)
        table.insert(mine.brought, entry)
        task.wait(ARRIVE)
        return
    end
    entry.spot = entry.spot or nextSpot(mine, entry.part.Size)
    table.insert(mine.brought, entry) -- fetchStrays has another go
end

-- A box now and then jumps back to the shop when the next one is asked for (1 of 3, live): fetched again. The last one is not taken back
-- by anything, so it needs no look.
local function fetchStrays(mine)
    for _ = 1, 4 do
        local strays = {}
        for _, entry in ipairs(mine.brought) do
            if entry.model.Parent and not Items.held(entry.model) and (entry.part.Position - entry.spot.Position).Magnitude > STRAY then
                table.insert(strays, entry)
            end
        end
        mine.lost = #strays
        if #strays == 0 or not mine.body.Alive() then
            return
        end
        for _, entry in ipairs(strays) do
            mine.state.text = "Fetching " .. entry.want.item.name .. " again"
            if hold(mine, entry.model, entry.part) then
                Items.place(entry.model, entry.spot)
                task.wait(ARRIVE)
            end
        end
        task.wait(0.2)
    end
end

local function openBoxes(mine)
    local folder = ReplicatedStorage:FindFirstChild("Interaction")
    local remote = folder and folder:FindFirstChild("ClientInteracted")
    if not remote then
        return
    end
    mine.body.Put(mine.target * CFrame.new(0, 3, 0))
    task.wait(0.4)
    for index, entry in ipairs(mine.brought) do
        if mine.halt then
            return
        elseif OPENS[entry.want.item.kind] then
            mine.state.text = ("Opening box %d of %d"):format(index, #mine.brought)
            local model, deadline = entry.model, os.clock() + OPENING
            while model.Parent and mine.body.Alive() and os.clock() < deadline do -- one at a time: the game takes no other meanwhile
                remote:FireServer(model, "Open box")
                local again = os.clock() + 0.5
                repeat
                    task.wait()
                until not model.Parent or os.clock() > again
            end
        end
    end
end

-- Paying -------------------------------------------------------------------------------------------------------------------

-- "Buy this Basic Hatchet for $12?", "Buy these 5 items for $60?"
local function readPrompt(text)
    local cost = tonumber((text:match("%$([%d,]+)") or ""):gsub(",", ""), 10)
    return tonumber(text:match("these (%d+) items")) or 1, cost
end

local function closedHint(store)
    local from, to, open = Shop.hours(store)
    return from and not open and (" It is open from %s to %s"):format(from, to) or ""
end

-- Marks what has become the player's; returns how many are still unpaid.
local function markSold(mine, round)
    local left = 0
    for _, entry in ipairs(round) do
        if not entry.sold and paid(entry) then
            entry.sold = true
            mine.state.done += 1
            mine.state.spent += entry.want.item.price
        elseif not entry.sold and entry.model.Parent then
            left += 1
        end
    end
    return left
end

local function pay(mine, store, round)
    local strange, laid = nil, os.clock()
    mine.state.text = "Paying"
    task.wait(NOTICE)
    local deadline = os.clock() + PAY
    repeat
        local left, owed = 0, 0
        for _, entry in ipairs(round) do
            if not entry.sold and entry.model.Parent then
                left += 1
                owed += entry.want.item.price
            end
        end
        if left == 0 then
            return
        end
        local before = left
        local result, text = Cashier.turn(store, function(prompt) -- never more than what we put there
            local count, cost = readPrompt(prompt)
            return cost ~= nil and count <= left and cost <= owed
        end)
        if result == "sold" then
            local seen = os.clock() + 1.5
            repeat
                left = markSold(mine, round)
                if left == before then
                    task.wait()
                end
            until left < before or os.clock() > seen
            task.wait() -- the rest of them
            markSold(mine, round)
            laid = os.clock()
        elseif result == "money" then
            finish(mine, "Out of money")
            return
        elseif result == "broken" then
            finish(mine, "The shop does not answer any more. Rejoin the game, then it does")
            return
        elseif result == "other" then
            strange = text -- not all of them seen yet, or something of the player's from before: the game forgets that in a few seconds
        end
        if os.clock() - laid > FILL then -- the game may have forgotten whose they are
            for _, entry in ipairs(round) do
                if not entry.sold and entry.model.Parent and mine.body.Alive() and hold(mine, entry.model, entry.part) and not paid(entry) then
                    Items.place(entry.model, entry.frame)
                    task.wait(SETTLE)
                end
            end
            laid = os.clock()
        end
        task.wait()
    until os.clock() > deadline or not mine.body.Alive()
    if strange then
        finish(mine, "Something else lies on the counter. The cashier asks: " .. tostring(strange))
    end
end

-- The round ----------------------------------------------------------------------------------------------------------------

-- The game tells a cashier's number when somebody stands before it.
local function meet(mine, store)
    if Cashier.info(store) then
        return true
    end
    mine.state.text = "Going to the counter"
    local place = store.counter.CFrame * CFrame.new(0, 3, 0)
    for _, child in ipairs(store.model:GetChildren()) do
        if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") then
            place = child:GetPivot() * CFrame.new(0, 0, -5)
        end
    end
    local deadline = os.clock() + MEET
    mine.at = place.Position
    mine.body.Put(CFrame.new(place.Position))
    repeat
        task.wait(0.1)
    until Cashier.info(store) or not mine.going or os.clock() > deadline
    if not Cashier.info(store) and mine.going then
        finish(mine, "The cashier did not notice you." .. closedHint(store))
        return false
    end
    return mine.going
end

-- The next box for this store (nil: any store). Nothing: nil, and why: "money", "closed" and that store, or nothing (the shelf is empty).
local function pick(mine, store, round, budget)
    local now = os.clock()
    local except = {}
    for model, till in pairs(mine.skip) do
        except[model] = till > now or nil
    end
    for _, entry in ipairs(round) do
        except[entry.model] = true
    end
    local why, shut = nil, nil
    for _, want in ipairs(mine.wants) do
        if want.left > 0 and want.item.price > budget then
            why = why or "money"
        elseif want.left > 0 then
            local model, where = Shop.onShelf(want.item.id, except)
            if model and not Shop.isOpen(where) then -- its cashier does not notice anybody then (live)
                why, shut = "closed", where
            elseif model and (not store or where.model == store.model) then
                return want, model, where
            end
        end
    end
    return nil, why, shut
end

-- Lays boxes on one store's counter. Returns the store, what lies there, and why there is no more.
local function fill(mine)
    local round, store, pack, began, owed = {}, nil, nil, nil, 0
    while mine.going and mine.body.Alive() and #round < ROUND and not (began and os.clock() - began > FILL) do
        local want, model, where = pick(mine, store, round, money() - owed)
        if not want then
            return store, round, model or "empty", where
        elseif not meet(mine, where) then
            break
        end
        store = where
        pack = pack or newPack(store.counter.Size.X, store.counter.Size.Z, HIGH)
        local part = Shop.main(model)
        local frame = counterFrame(pack, store.counter, part.Size)
        if not frame then
            break
        end
        mine.state.text = "Fetching " .. want.item.name
        if hold(mine, model, part) then
            mine.fails = 0
            Items.place(model, frame)
            table.insert(round, { model = model, part = part, want = want, frame = frame })
            began = began or os.clock()
            want.left -= 1
            owed += want.item.price
            task.wait(SETTLE)
        else
            mine.skip[model] = os.clock() + 10
            mine.fails += 1
            if mine.fails >= FAILS then
                finish(mine, "The game does not hand over anything from the shelves")
            end
        end
    end
    return store, round, nil
end

local function carrier(mine)
    local quiet = 0
    while mine.going do
        if not mine.body.Alive() then
            finish(mine, "Your character died")
            break
        end
        local store, round, why, shut = fill(mine)
        if #round > 0 then
            mine.empty = nil
            if mine.going then
                pay(mine, store, round)
            end
            markSold(mine, round)
            local sold = 0
            for _, entry in ipairs(round) do
                if entry.sold and mine.body.Alive() and entry.model.Parent then
                    sold += 1
                    deliver(mine, entry)
                elseif not entry.sold then
                    entry.want.left += 1
                end
            end
            quiet = sold > 0 and 0 or quiet + 1
            if quiet >= QUIET then
                local hint = closedHint(store)
                finish(mine, "The cashier does not answer." .. (hint ~= "" and hint or " If no shop does, rejoin the game"))
            end
        elseif why == "money" then
            finish(mine, "Out of money")
        elseif why == "closed" then
            local from, to = Shop.hours(shut)
            finish(mine, ("%s is closed, it is open from %s to %s"):format(Shop.storeName(shut), from, to))
        elseif why == "empty" then
            local left = 0
            for _, want in ipairs(mine.wants) do
                left += want.left
            end
            if left == 0 then
                finish(mine, nil)
            else
                mine.empty = mine.empty or os.clock()
                mine.state.text = "Waiting for the shelf to fill up"
                if os.clock() - mine.empty > REFILL then
                    finish(mine, "The shelf stays empty")
                end
                task.wait(0.1)
            end
        else
            task.wait()
        end
    end
    fetchStrays(mine)
    if mine.open and not mine.halt and mine.body.Alive() and #mine.brought > 0 then
        openBoxes(mine)
    end
end

function AutoBuy.running()
    return run ~= nil
end

function AutoBuy.start(items, amount, options)
    if run then
        return false, "Still buying"
    elseif #items == 0 then
        return false, "Choose something to buy first"
    end
    local wants, total = {}, 0
    for _, item in ipairs(items) do
        local count = item.kind == "Blueprint" and 1 or math.max(1, math.floor(amount))
        table.insert(wants, { item = item, left = count })
        total += count
    end
    local cheapest = math.huge
    for _, want in ipairs(wants) do
        cheapest = math.min(cheapest, want.item.price)
    end
    if money() < cheapest then
        return false, "Not enough money"
    end
    local body, why = Phantom.start()
    if not body then
        return false, why
    end
    local look = body.Home.LookVector * Vector3.new(1, 0, 1)
    look = look.Magnitude > 0.1 and look.Unit or Vector3.new(0, 0, -1)
    local ground = body.Home.Position - Vector3.new(0, 3, 0)
    local state = { text = "Starting", done = 0, total = total, spent = 0 }
    local mine = {
        going = true, wants = wants, brought = {}, skip = {}, fails = 0, lost = 0, state = state, body = body,
        open = options.open == true,
        target = CFrame.lookAt(ground, ground + look), pack = newPack(WIDE, DEEP, math.huge),
    }
    run, AutoBuy.state = mine, state
    task.spawn(function()
        local ok, wrong = xpcall(carrier, debug.traceback, mine)
        if not ok then
            Logger.error("Auto Buy: " .. tostring(wrong))
            finish(mine, "Something went wrong, see the log")
        end
        body.Stop()
        run = nil
        if mine.lost > 0 then
            local left = ("%d paid %s still at the shop"):format(mine.lost, mine.lost == 1 and "box is" or "boxes are")
            mine.why = mine.why and mine.why .. ". " .. left or left
        end
        state.text = mine.why or "Done"
        Logger.info(("Auto Buy: %d of %d bought for $%s. %s"):format(state.done, state.total, Shop.commas(state.spent), state.text))
        if AutoBuy.OnEnd then
            AutoBuy.OnEnd(state, mine.why)
        end
    end)
    return true
end

function AutoBuy.stop()
    if run then
        run.halt = true -- no more opening either
        finish(run, "Stopped")
        run.state.text = "Stopping"
    end
end

-- At once, for closing the script: nothing more is brought.
function AutoBuy.unload()
    AutoBuy.OnEnd = nil
    if run then
        finish(run, "Stopped")
        run.body.Stop()
    end
end

return AutoBuy
