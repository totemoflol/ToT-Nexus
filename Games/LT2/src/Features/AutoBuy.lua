--[[
    Features/AutoBuy.lua
    Buys things in the shops and brings them to where the player pressed Purchase, with the player's own money.

    One thing: the character goes to the shelf, is handed the box (as when dragging it), the box is put on the counter, the cashier is paid
    (Game/Cashier.lua), the box goes to the player. The player walks on as a phantom meanwhile (Features/Phantom.lua).
    It is a pipeline, because of what was measured live (2026-12-25): the cashier notices a box some 0.3 s after it was put there, and answers at once when it
    already lies there. So the next box is brought while the last one is being paid (CAP), and paid boxes are fetched when there is no room or nothing else to do.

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

local CAP = 2 -- unpaid boxes on the counter: one being paid, one that the cashier has noticed when its turn comes
local PAID = 4 -- paid boxes that may wait there: fetching several in a row saves the way
local GRAB = 2 -- s to be handed a box
local SETTLE = 0.1 -- s for a move to reach the server
local ARRIVE = 0.12 -- s, the same for a box brought to the player: 0 of 16 jumped back at 0.1 s, 3 of 16 at 0.07 (live)
local STRAY = 40 -- studs from where it was put: it may roll, but not that far
local OPENING = 6 -- s for one box to open (2.1 and 2.6 were measured)
local HOP = 0.05 -- s after the character was put somewhere
local NEAR = 13 -- studs: boxes that near are handed over without going there (granted at 17, refused at 30.6, live)
local TOWARDS = 11 -- studs from the box towards the counter: there both are within reach in a small shop
local KEEP = 2.5 -- s: the game forgets who put a box on the counter after some four seconds, so it is touched again
local MEET = 6 -- s to get to know a cashier
local SILENT = 10 -- s without a sale although something lies there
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
local function hold(mine, model, part, counter)
    if mine.at and (mine.at - part.Position).Magnitude <= NEAR then
        if Items.grab(model, GRAB / 4) then
            return true
        end
    end
    local stand = part.Position
    if counter then
        local way = (counter.Position - stand) * Vector3.new(1, 0, 1)
        if way.Magnitude > 0.1 then
            stand += way.Unit * math.min(way.Magnitude, TOWARDS)
        end
    end
    go(mine, stand + Vector3.new(0, 3, 0))
    return Items.grab(model, GRAB)
end

-- A free stretch of the counter that is long enough, along its longer side.
local function room(mine, counter, size)
    local alongX = counter.Size.X >= counter.Size.Z
    local length, need = alongX and counter.Size.X or counter.Size.Z, math.max(size.X, size.Z)
    local taken = {}
    for _, entry in ipairs(mine.queue) do
        if entry.store.counter == counter then
            table.insert(taken, entry)
        end
    end
    table.sort(taken, function(a, b)
        return a.from < b.from
    end)
    if #taken == 0 and need >= length then
        return -need / 2, need / 2, alongX -- in the middle
    end
    local at = -length / 2
    for _, entry in ipairs(taken) do
        if entry.from - at >= need + GAP then
            return at, at + need, alongX
        end
        at = math.max(at, entry.to + GAP)
    end
    if length / 2 - at >= need then
        return at, at + need, alongX
    end
    return nil
end

local function counterFrame(counter, size, from, to, alongX)
    local turn = (size.X >= size.Z) ~= alongX and CFrame.Angles(0, math.rad(90), 0) or CFrame.identity
    local middle = (from + to) / 2
    return counter.CFrame * CFrame.new(alongX and middle or 0, counter.Size.Y / 2 + size.Y / 2 + 0.05, alongX and 0 or middle) * turn
end

local function bring(mine, want, model, store)
    local part = Shop.main(model)
    local from, to, alongX = room(mine, store.counter, part.Size)
    if not from then
        return false
    end
    mine.state.text = "Fetching " .. want.item.name
    if not hold(mine, model, part, store.counter) then
        mine.skip[model] = os.clock() + 10
        mine.fails += 1
        if mine.fails >= FAILS then
            finish(mine, "The game does not hand over anything from the shelves")
        end
        return true
    end
    mine.fails = 0
    local frame = counterFrame(store.counter, part.Size, from, to, alongX)
    Items.place(model, frame)
    table.insert(mine.queue, { model = model, part = part, want = want, store = store, from = from, to = to, frame = frame, touched = os.clock() })
    want.left -= 1
    mine.last = os.clock()
    task.wait(SETTLE)
    return true
end

-- Where the next box goes: rows before the player, layer on layer.
local function nextSpot(mine, size)
    local pack = mine.pack
    if pack.x > 0 and pack.x + size.X > WIDE then
        pack.x, pack.z, pack.row = 0, pack.z + pack.row + GAP, 0
    end
    if pack.z > 0 and pack.z + size.Z > DEEP then
        pack.x, pack.z, pack.row, pack.y, pack.layer = 0, 0, 0, pack.y + pack.layer + 0.1, 0
    end
    local frame = mine.target * CFrame.new(pack.x + size.X / 2 - WIDE / 2, pack.y + size.Y / 2 + 0.1, -(pack.z + size.Z / 2) - 4)
    pack.x += size.X + GAP
    pack.row, pack.layer = math.max(pack.row, size.Z), math.max(pack.layer, size.Y)
    return frame
end

local function deliver(mine, entry)
    mine.state.text = "Bringing " .. entry.want.item.name
    if Items.held(entry.model) or hold(mine, entry.model, entry.part) then
        entry.spot = entry.spot or nextSpot(mine, entry.part.Size)
        Items.place(entry.model, entry.spot)
        table.insert(mine.brought, entry)
        task.wait(ARRIVE)
        return true
    end
    entry.tries = (entry.tries or 0) + 1
    if entry.tries >= 3 then
        entry.spot = entry.spot or nextSpot(mine, entry.part.Size)
        table.insert(mine.brought, entry) -- fetchStrays has another go
        return true
    end
    return false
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

local function ours(mine, text)
    for _, entry in ipairs(mine.queue) do
        if not entry.sold and text:find(entry.want.item.name, 1, true) then
            return true
        end
    end
    return false
end

local function markSold(mine)
    local deadline = os.clock() + 1.5
    repeat
        for _, entry in ipairs(mine.queue) do
            if not entry.sold and paid(entry) then
                entry.sold = true
                mine.state.done += 1
                mine.state.spent += entry.want.item.price
                mine.last = os.clock()
                return
            end
        end
        task.wait()
    until os.clock() > deadline
end

local function closedHint(store)
    local from, to, open = Shop.hours(store)
    return from and not open and (" It is open from %s to %s"):format(from, to) or ""
end

local function payer(mine)
    local strange = 0
    while mine.going do
        local store = nil
        for _, entry in ipairs(mine.queue) do
            if not entry.sold and entry.model.Parent then
                store = entry.store
                break
            end
        end
        if store and Cashier.info(store) then
            mine.talking = true
            local result, text = Cashier.turn(store, function(prompt)
                return ours(mine, prompt)
            end)
            if result == "sold" then
                strange = 0
                markSold(mine)
            elseif result == "money" then
                finish(mine, "Out of money")
            elseif result == "broken" then
                finish(mine, "The shop does not answer any more. Rejoin the game, then it does")
            elseif result == "other" then
                strange += 1
                if strange >= 3 then
                    finish(mine, "Something else lies on the counter. The cashier asks: " .. tostring(text))
                end
            end
            mine.talking = false
            if mine.going and os.clock() - mine.last > SILENT then
                local hint = closedHint(store)
                finish(mine, "The cashier does not answer." .. (hint ~= "" and hint or " If no shop does, rejoin the game"))
            end
        end
        task.wait(0.03)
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
    mine.last = os.clock()
    return mine.going
end

-- The next box for this store (nil: any store).
local function pick(mine, store)
    local now = os.clock()
    local except = {}
    for model, till in pairs(mine.skip) do
        except[model] = till > now or nil
    end
    for _, entry in ipairs(mine.queue) do
        except[entry.model] = true
    end
    for _, want in ipairs(mine.wants) do
        if want.left > 0 then
            local model, where = Shop.onShelf(want.item.id, except)
            if model and (not store or where.model == store.model) then
                return want, model, where
            end
        end
    end
    return nil
end

local function carrier(mine)
    local store = nil
    while mine.going do
        if not mine.body.Alive() then
            finish(mine, "Your character died")
            break
        end
        local waiting, sold, soldEntry, oldest, owed = 0, 0, nil, nil, 0
        for index = #mine.queue, 1, -1 do
            local entry = mine.queue[index]
            if not entry.model.Parent then
                table.remove(mine.queue, index)
                if not entry.sold then
                    entry.want.left += 1 -- it vanished from the counter: another one
                end
            elseif entry.sold then
                sold += 1
                if not soldEntry or not Items.held(soldEntry.model) then
                    soldEntry = entry
                end
            else
                waiting += 1
                owed += entry.want.item.price
                if not oldest or entry.touched < oldest.touched then
                    oldest = entry
                end
            end
        end
        local want, model, where = nil, nil, nil
        local stale = oldest and os.clock() - oldest.touched > KEEP
        if not stale and waiting < CAP and sold < PAID then
            want, model, where = pick(mine, waiting > 0 and store or nil)
        end
        if want and (sold > 0 and where.model ~= store.model or sold + waiting > 0 and not room(mine, where.counter, Shop.main(model).Size)) then
            want = nil -- first take away what lies there
        end
        if stale then
            if hold(mine, oldest.model, oldest.part) and not paid(oldest) then
                Items.place(oldest.model, oldest.frame)
                task.wait(SETTLE)
            end
            oldest.touched = os.clock()
        elseif soldEntry and not want then
            if deliver(mine, soldEntry) then
                table.remove(mine.queue, table.find(mine.queue, soldEntry))
            end
        else
            local acted = false
            if want and money() < owed + want.item.price then
                if waiting == 0 then
                    finish(mine, "Out of money")
                end
            elseif want then
                store = where
                mine.empty = nil
                if meet(mine, store) then
                    acted = bring(mine, want, model, store)
                end
            elseif waiting == 0 then
                local left = 0
                for _, each in ipairs(mine.wants) do
                    left += each.left
                end
                if left == 0 then
                    finish(mine, nil)
                else
                    mine.empty = mine.empty or os.clock()
                    mine.state.text = "Waiting for the shelf to fill up"
                    if os.clock() - mine.empty > REFILL then
                        finish(mine, "The shelf stays empty")
                    end
                    task.wait(0.3)
                end
            end
            if not acted then
                if waiting > 0 then
                    mine.state.text = "Paying"
                end
                task.wait(0.03)
            end
        end
    end
    -- what is paid is brought, whatever ended it
    local deadline = os.clock() + 3
    while mine.talking and os.clock() < deadline do
        task.wait()
    end
    for _ = 1, 3 do
        for index = #mine.queue, 1, -1 do
            local entry = mine.queue[index]
            if (entry.sold or paid(entry)) and mine.body.Alive() and entry.model.Parent and deliver(mine, entry) then
                table.remove(mine.queue, index)
            end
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
        going = true, wants = wants, queue = {}, brought = {}, skip = {}, fails = 0, lost = 0, state = state, body = body,
        open = options.open == true, last = os.clock(),
        target = CFrame.lookAt(ground, ground + look), pack = { x = 0, y = 0, z = 0, row = 0, layer = 0 },
    }
    run, AutoBuy.state = mine, state
    task.spawn(function()
        local ok, wrong = xpcall(payer, debug.traceback, mine)
        if not ok then
            mine.talking = false
            Logger.error("Auto Buy: " .. tostring(wrong))
            finish(mine, "Something went wrong, see the log")
        end
    end)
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
