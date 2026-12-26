--[[
    Features/AutoBuy.lua
    Buys things in the shops and brings them to where the player pressed Purchase, with the player's own money.

    In rounds: the character goes to the shelf, is handed a box (as when dragging it) and puts it on the counter, the next one beside or on top of it,
    until the counter is full, FILL is over or nothing is left to buy. The cashier sells everything that lies there at once (Game/Cashier.lua), then the boxes go
    to the player one after the other. The player walks on as a phantom meanwhile (Features/Phantom.lua).
    Truck Buy (`truck`): the player sits in their truck. It goes upside down from shelf to shelf; everything loose under it is this client's after 0.3 s and stays so
    for 2 s when the truck is gone (Game/Truck.lua). So it goes round the shelves of one store, puts all of it on the counter in one moment, and while that cashier
    is paid it does the same in the next store. Boxes go home the moment they are paid. The truck returns to where it stood. A shelf is full again 0.8 s after its
    boxes were PAID, not after they were taken (live): the truck waits over it then.
    On foot the real character gets into an empty truck of the player's by itself for that (Truck.find, Phantom.Board) and out again; without one, or when the
    truck cannot get to a shelf, it goes on by hand.
    It puts itself right (owner, 2026-12-26): what an earlier run left behind paid is fetched first (`leftBehind`), what it left unpaid on a counter goes back to the shelf
    (`clearCounter`), a truck with something in its way goes home and the rest is done by hand, and a run that got stuck starts over up to REPAIRS times (`repair`).
    A gift unboxes itself (its script GiftAutoUnbox, live 2026-12-26): in the frame it is paid its box moves to PlayerModels and is destroyed, a new model comes there at
    once, still empty, and has its Main, ItemName and Owner 0.1 s later, in the server's hands. So what is sold is told by PlayerModels.ChildAdded (`ledger`): looked at a
    moment later the box is gone, and 2.0.114 counted nothing and bought more. `reborn` takes the new model for the old one.
    Boxes that were not paid go back to their place on the shelf: else the next buyer at that counter would be asked to pay them.

        AutoBuy.money() -> what the player has
        AutoBuy.wants(items, amount) -> { { item, left } }, how many in all
        AutoBuy.start(items, amount, { open, truck, place }) -> true, or false and why     items: from Shop.list(); amount: of each (a blueprint: one), or { [item.id] = count }
        AutoBuy.share(items, budget) -> { [item.id] = count }, how many in all, what they cost     as many as the budget (and the money there is) pays for
            place = { base = CFrame, size, slots = { [item.id] = { { at }, ... } } }: where every box goes (UI/ArrangeView.lua), else free ground before the player
        AutoBuy.stop()          what is paid is still brought, but not opened any more
        AutoBuy.running()       AutoBuy.state -> { text, doing, done, total, spent }     doing: the same with where the real character is
        AutoBuy.OnEnd = function(state, why) end
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Cashier = require("Game/Cashier")
local Items = require("Game/Items")
local Logger = require("Core/Logger")
local Phantom = require("Features/Phantom")
local Shop = require("Game/Shop")
local Stack = require("Features/Stack")
local Things = require("Game/Things")
local Truck = require("Game/Truck")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ROUND, TRUCK_ROUND = 24, 60 -- boxes at a time
local FILL = 8 -- s of laying down
local SWEEP = 0.7 -- s for the goods under the truck to be this client's (0.25 to 0.35, live)
local FIRST = 2 -- s when it gets nothing at all yet: the first time after a long way took over 0.7 (live)
local MORE = 0.15 -- s without another one, when it has some
local KEPT = 1.4 -- s of going round the shelves: what the truck got hold of is lost 1.6 to 2.1 s after it left
local ASIDE = 50 -- studs over it that the truck waits beside a counter that is paid: right over it the furniture shop's cashier says nothing (live)
local NEXT_TO = 26 -- studs from a counter that count as right over it
local REACH = 9 -- studs round the middle of the truck that it is waited for
local HIGH, TRUCK_HIGH = 5, 9 -- studs of boxes on top of each other on the counter
local NEAR = 13 -- studs: boxes that near are handed over without going there (granted at 17, refused at 30.6, live)
local GRAB = 2 -- s to be handed a box
local SETTLE, SLOWER, SETTLE_MOST = 0.08, 0.025, 0.16 -- s for a move to reach the server before anything else is asked for (0 of 12 jumped back at 0.07, 1 at 0.05, live); longer after boxes did
local STRAY = 40 -- studs from where it was put: it may roll, but not that far
local ROLLED = 1 -- studs past the edge of the counter
local HOP = 0.05 -- s until the server knows where the character is
local OPENING = 6 -- s for one box to open (2.1 and 2.6 were measured)
local NOTICE = 0.2 -- s until the cashier is asked: it sees a box after 0.1 to 0.4 s (live), and is asked again and again until then
local PAY = 6 -- s of asking for one round
local MEET = 6 -- s to get to know a cashier
local QUIET = 2 -- rounds in a row that the cashier did not sell
local REFILL = 90 -- s to wait for a shelf
local FAILS = 6 -- boxes in a row that could not be fetched
local OPENS = { Tool = true, ["Loose Item"] = true } -- everything else is placed by hand when its box is opened
local FAR = 90 -- studs from the truck that free ground for the boxes is looked for
local FEW = 4 -- things: fewer are there sooner by hand
local GAP = 0.4 -- studs between boxes on the counter
local BESIDE = Vector3.new(16, 4, 16) -- studs of ground that the player's phantom needs beside the truck
local APART = 4 -- studs between the player and the boxes
local HEAPS_FAR = 140 -- studs from the player that ground for more heaps is looked for
local REPAIRS, PAUSE = 3, 2 -- times a run that got stuck starts over, and s before the first of them, longer each time
local OVER_COUNTER = 14 -- studs above a counter that still count as on it
local FOREIGN = 1.5 -- s that the cashier may ask for more than ours before the counter is looked at
local ASIDE_SHOP = 7 -- studs beside the counter for a box whose shelf is not known any more
local NEAT = 1 -- studs from its slot that a box may lie
local TRIES = 3 -- times a box is fetched before it is left
local STUCK = 8 -- s without a slot that is ready before the rest gets a new heap
local PATIENCE = 1.2 -- s that something in the truck's way may take to go
local HAND_FOR = 15 -- s by hand before the truck is tried again
local TIDY = 8 -- rounds between two looks for what is lying around at the shop
local SHOP = 120 -- studs round a counter that count as that shop
local LEFT, HOME_FAR = 45, 100 -- studs round a counter where the player's own things were left behind, when what is bought goes at least that far from there
local BY_HAND = 12 -- so few that may have jumped back are fetched by hand: sooner done than waiting for them with the truck
local RESTOCK = 1.7 -- s after a payment that a shelf is given to fill up again: a round takes 2 s, for one gift as for eight (live)
local LAST = 20 -- s at most of looking after what jumped back, before the truck is left
local BORN, LATEST = 1.5, 15 -- s that the new model of something that unboxes itself is waited for, and that it is listened for
local EVEN = 0.6 -- studs that ground may be higher or lower at its corners

-- What is loose and the player's or nobody's is not in the way of the truck in a shop: a box that jumped back there once kept it from the shelf (live), and so did gifts
-- that had been left there and one that was just unboxing itself (owner). Vehicles are, whatever they carry, and what is somebody else's.
local OWN = setmetatable({}, { __index = function(_, model)
    local owner, kind = model:FindFirstChild("Owner"), model:FindFirstChild("Type")
    local vehicle = model:FindFirstChild("DriveSeat") or kind and kind:IsA("ValueBase") and kind.Value == "Vehicle" and not model:FindFirstChild("PurchasedBoxItemName")
    return not vehicle and (not owner or owner.Value == nil or owner.Value == Players.LocalPlayer)
end })

-- Kept over a restart of the script: paid things that are not home yet, and from where an unpaid one was taken.
local globals = type(getgenv) == "function" and getgenv() or _G
if type(globals.ToTLumberBuying) ~= "table" then
    globals.ToTLumberBuying = { astray = setmetatable({}, { __mode = "k" }), origins = setmetatable({}, { __mode = "k" }) }
end
local astray, origins = globals.ToTLumberBuying.astray, globals.ToTLumberBuying.origins

local AutoBuy = { state = { text = "", done = 0, total = 0, spent = 0 }, OnEnd = nil }
local run = nil
local settle = SETTLE

local function money()
    local stats = Players.LocalPlayer:FindFirstChild("leaderstats")
    local value = stats and stats:FindFirstChild("Money")
    return value and tonumber(value.Value) or 0
end

AutoBuy.money = money

-- `again`: worth another try (repair).
local function finish(mine, why, again)
    if mine.going then
        mine.going, mine.why, mine.again = false, why, again
    end
end

-- What is done now, and in which store the real character does it.
local function tell(mine, text, store)
    mine.state.text = text
    mine.state.doing = store and text .. " at " .. Shop.storeName(store) or text
end

local function paid(entry)
    local model = entry.model
    if entry.sold then
        return true
    end
    if entry.want.item.kind == "Blueprint" and Shop.hasBlueprint(entry.want.item.id) then
        return true
    end
    return model:FindFirstChild("PurchasedBoxItemName") ~= nil or model.Parent ~= nil and model.Parent.Name == "PlayerModels"
end

-- Carrying ---------------------------------------------------------------------------------------------------------------

local function go(mine, position)
    mine.body.Put(CFrame.new(position))
    mine.at, mine.since = position, os.clock()
end

-- The truck over that spot. False: a vehicle or something of somebody's is in the way, and does not go. The rest is done by hand for a while then.
local function steer(mine, position)
    local till, free, what = os.clock() + PATIENCE, nil, nil
    repeat
        free, what = mine.pilot.Over(position)
        if free then
            return true
        end
        task.wait(0.1)
    until os.clock() > till or mine.blocked
    if not mine.blocked then
        mine.blocked = true
        local thing = what and Things.fromPart(what)
        Logger.info(("Auto Buy: %s is in the way of the truck, going on by hand"):format(thing and (thing:FindFirstChild("DriveSeat") and "a vehicle" or Things.kind(thing)) or "something"))
    end
    return false
end

-- The box in the hands of this client.
local function hold(mine, model, part)
    if mine.truck then
        if not steer(mine, part.Position) then
            return false
        end
        local deadline = os.clock() + SWEEP * 2
        repeat
            task.wait()
        until Items.held(model) or not model.Parent or os.clock() > deadline
        return Items.held(model)
    end
    if mine.at and (mine.at - part.Position).Magnitude <= NEAR then
        task.wait(math.max(0, mine.since + HOP - os.clock()))
        if Items.grab(model, GRAB / 4) then
            return true
        end
    end
    go(mine, part.Position + Vector3.new(0, 3, 0))
    task.wait(HOP)
    return Items.grab(model, GRAB)
end

-- Rows of boxes, layer on layer: pack:Next(size) -> x, y, z of the middle (from a corner), or nil when it would be higher than allowed.
local function newPack(wide, deep, high, from)
    local pack = { x = 0, y = from or 0, z = 0, top = 0, row = 0, layer = 0, count = 0 }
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
        self.top = math.max(self.top, y + size.Y + 0.05)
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

-- A place in the pile for it, or nil: none is ready yet (Features/Stack.lua).
local function reserve(mine, entry)
    if not entry.slot then
        entry.slot = mine.stack:Take(entry.id or entry.want.item.id, entry.part.Size)
    end
    return entry.slot
end

local function release(mine, entry)
    if entry.slot then
        mine.stack:Free(entry.slot)
        entry.slot = nil
    end
end

-- To its place, when this client holds it; jumpedBack looks after it.
local function put(mine, entry)
    if Items.held(entry.model) or type(isnetworkowner) ~= "function" then
        Items.place(entry.model, entry.slot.frame)
    end
    entry.at = os.clock()
    table.insert(mine.watch, entry)
    if not entry.listed then
        entry.listed = true
        table.insert(mine.brought, entry)
    end
end

-- While a box settles the character is already on its way to the next one.
local function ahead(mine, part)
    if part and part.Parent and not mine.truck and not (mine.at and (mine.at - part.Position).Magnitude <= NEAR) then
        go(mine, part.Position + Vector3.new(0, 3, 0))
    end
end

-- On a store's counter, or over it.
local function onCounter(store, position)
    local counter = store.counter
    local at = counter.CFrame:PointToObjectSpace(position)
    return math.abs(at.X) <= counter.Size.X / 2 + ROLLED and math.abs(at.Z) <= counter.Size.Z / 2 + ROLLED and at.Y > 0 and at.Y < OVER_COUNTER
end

-- Paid things of the player's that lie at a shop: on a counter, near it (when home is far from there), and those that are known to be missing. Never out of a truck, nor
-- what this run is looking after already.
local function leftBehind(mine)
    local list, vehicles, had = {}, nil, {}
    local folder = Items.folder()
    if not folder then
        return list
    end
    for _, known in ipairs({ mine.watch, mine.born, mine.loose }) do
        for _, entry in ipairs(known) do
            had[entry.model] = true
        end
    end
    local function take(model)
        if model and not had[model] and Items.mine(model) and Things.usable(model) then
            had[model] = true
            vehicles = vehicles or Things.vehicles()
            if not Things.vehicleOf(model, vehicles) then
                table.insert(list, { model = model, part = Items.part(model), id = "left " .. Things.kind(model), want = { item = { name = "what was left behind", kind = "" } } })
            end
        end
    end
    local look = OverlapParams.new()
    look.FilterType = Enum.RaycastFilterType.Include
    look.FilterDescendantsInstances = { folder }
    for _, store in ipairs(Shop.stores()) do
        local away = (mine.home - store.counter.Position).Magnitude > HOME_FAR
        for _, part in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(store.counter.Position), Vector3.new(LEFT * 2, LEFT, LEFT * 2), look)) do
            local model = Things.fromPart(part)
            if model and (away and not model:FindFirstChild("WoodSection") or onCounter(store, part.Position)) then
                take(model)
            end
        end
        for model in pairs(astray) do
            local part = model.Parent and Items.part(model)
            if part and (part.Position - store.counter.Position).Magnitude < SHOP then
                take(model)
            end
        end
    end
    for _, entry in ipairs(list) do -- one that this run paid for and lost sight of takes the slot kept for it
        for index, lost in ipairs(mine.unborn) do
            if entry.id == "left " .. lost.want.item.id then
                table.remove(mine.unborn, index)
                entry.id, entry.want, entry.slot = nil, lost.want, lost.slot
                break
            end
        end
        if entry.id then
            mine.stack:Expect(entry.id, entry.part.Size, 1)
        end
    end
    return list
end

-- What was put to its place, once the server has it again: only then it shows where it really is. In its slot: the one above may come. Back where it came from (the server
-- never got the move: most of 110 taken in 2.4 s, live), or lying askew: returned, it keeps its slot. `last`: also what this client still holds.
local function jumpedBack(mine, last)
    local back, now = {}, os.clock()
    for index = #mine.watch, 1, -1 do
        local entry = mine.watch[index]
        local here = entry.model.Parent and entry.part.Parent
        if here and (now - entry.at < Items.late() or not last and Items.held(entry.model)) then
            continue
        end
        table.remove(mine.watch, index)
        local away = here and (entry.part.Position - entry.slot.frame.Position).Magnitude
        if not here then
            release(mine, entry) -- opened or taken away meanwhile
        elseif away <= NEAT then
            mine.stack:Sure(entry.slot)
            astray[entry.model] = nil
        elseif away > STRAY or not mine.truck then
            table.insert(back, entry)
        else
            table.insert(mine.loose, entry) -- in the pile: by hand, the truck would push it over
        end
    end
    return back
end

-- Brings them to their places, whatever it takes: by truck pile by pile, over it until its things are this client's and then all of them at once, or one by one by hand.
-- One without a slot that is ready waits for the others.
local function bring(mine, list, text)
    local open, since = table.clone(list), os.clock()
    local whole = #open
    while #open > 0 and mine.body.Alive() and not (mine.truck and mine.blocked) do
        for _, entry in ipairs(jumpedBack(mine)) do
            table.insert(open, entry)
            whole += 1
        end
        local first = nil
        for index = #open, 1, -1 do
            local entry = open[index]
            if not entry.model.Parent or (entry.tries or 0) >= TRIES then
                table.remove(open, index)
                mine.lost += entry.model.Parent and 1 or 0
                release(mine, entry)
            end
        end
        for _, entry in ipairs(open) do
            if reserve(mine, entry) then
                first = entry
                break
            end
        end
        if not first then
            if #open > 0 and os.clock() - since > STUCK then
                mine.stack:Renew(open[1].id or open[1].want.item.id)
                since = os.clock()
            end
            task.wait(0.05)
            continue
        end
        since = os.clock()
        tell(mine, text and text:format(whole - #open + 1, whole) or "Teleporting " .. first.want.item.name .. " home")
        if not mine.truck then
            table.remove(open, table.find(open, first))
            first.tries = (first.tries or 0) + 1
            if Items.held(first.model) or hold(mine, first.model, first.part) then
                put(mine, first)
                ahead(mine, open[1] and open[1].part)
                task.wait(settle)
            elseif first.model.Parent then
                table.insert(open, first)
            end
            continue
        end
        local at, near = first.part.Position, {}
        local top = at.Y
        for index = #open, 1, -1 do
            local entry = open[index]
            local there = entry.part.Position
            if (entry == first or ((there - at) * Vector3.new(1, 0, 1)).Magnitude < REACH) and reserve(mine, entry) then
                table.insert(near, entry)
                table.remove(open, index)
                top = math.max(top, there.Y)
            end
        end
        if steer(mine, Vector3.new(at.X, top, at.Z)) then
            local deadline = os.clock() + FIRST
            local held, changed = 0, os.clock()
            repeat
                task.wait()
                local now = 0
                for _, entry in ipairs(near) do
                    now += Items.held(entry.model) and 1 or 0
                end
                if now ~= held then
                    held, changed = now, os.clock()
                end
            until held == #near or held > 0 and os.clock() - changed > MORE or os.clock() > deadline
        end
        for _, entry in ipairs(near) do
            if Items.held(entry.model) then
                put(mine, entry)
            else
                entry.tries = (entry.tries or 0) + (mine.blocked and 0 or 1)
                table.insert(open, entry)
            end
        end
        task.wait(settle)
    end
    for _, entry in ipairs(open) do -- the truck cannot go on: by hand
        table.insert(mine.loose, entry)
    end
end

-- What came out of the paid boxes later than it was waited for.
local function lateBirths(mine)
    local list = {}
    for index = #mine.unborn, 1, -1 do
        if mine.match(mine.unborn[index]) then
            table.insert(list, table.remove(mine.unborn, index))
        end
    end
    return list
end

-- Everything that is still not where it belongs. Returns how many that were.
local function catchUp(mine, last)
    local list = lateBirths(mine)
    for _, entry in ipairs(jumpedBack(mine, last)) do
        table.insert(list, entry)
    end
    if not mine.truck then
        for _, entry in ipairs(mine.loose) do
            table.insert(list, entry)
        end
        mine.loose = {}
    end
    if #list > 0 then
        settle = mine.truck and settle or math.min(settle + SLOWER, SETTLE_MOST)
        bring(mine, list, "Going back for %d of %d")
    end
    return #list
end

-- At the end: until all of it is certain to be there.
local function lastLook(mine)
    local deadline = os.clock() + LAST
    local looked = false
    while mine.body.Alive() and not (mine.truck and mine.blocked) and os.clock() < deadline do
        if catchUp(mine, not mine.truck) > 0 then
            deadline = os.clock() + LAST
        elseif #mine.watch == 0 and (#mine.unborn == 0 or looked) then
            if looked then
                return
            end
            looked = true
            local list = leftBehind(mine)
            if #list > 0 then
                bring(mine, list, "Going back for %d of %d")
            end
        else
            tell(mine, "Making sure everything is there")
            task.wait(0.05)
        end
    end
end

local function rescue(mine)
    local list = leftBehind(mine)
    if #list > 0 then
        bring(mine, list, "Bringing %d of %d that were left behind")
        Logger.info(("Auto Buy: %d paid %s from an earlier run fetched"):format(#list, #list == 1 and "box" or "boxes"))
    end
end

-- Unpaid goods on the counter that are not of this round go back to the shelf: the cashier would want them paid. Not what somebody else is carrying. Returns how many.
local function clearCounter(mine, store, round, but)
    local ours, count = {}, 0
    for _, entry in ipairs(round) do
        ours[entry.model] = true
    end
    for _, model in ipairs(Shop.goods()) do
        local part, owner = Shop.main(model), model:FindFirstChild("Owner")
        if part and model ~= but and not ours[model] and not part.Anchored and onCounter(store, part.Position) and (not owner or owner.Value == nil or owner.Value == Players.LocalPlayer) then
            tell(mine, "Tidying the counter", store)
            local back = origins[model]
            if not back then
                for _, other in ipairs(model.Parent:GetChildren()) do -- on top of one of its kind
                    local shelf = other ~= model and Shop.idOf(other) == Shop.idOf(model) and Shop.main(other)
                    if shelf and not onCounter(store, shelf.Position) then
                        back = shelf.CFrame + Vector3.new(0, part.Size.Y + 0.1, 0)
                        break
                    end
                end
            end
            back = back or store.counter.CFrame * CFrame.new(count * 3 - 3, part.Size.Y / 2, store.counter.Size.Z / 2 + ASIDE_SHOP)
            if hold(mine, model, part) then
                Items.place(model, back)
                origins[model] = nil
                count += 1
                task.wait(settle)
            end
        end
    end
    if count > 0 then
        Logger.info(("Auto Buy: %d unpaid %s on the counter put back"):format(count, count == 1 and "box" or "boxes"))
        task.wait(NOTICE)
    end
    return count
end

-- Once for every store of a run.
local function visit(mine, store, round, but)
    if not mine.visited[store.model] then
        mine.visited[store.model] = true
        clearCounter(mine, store, round, but)
    end
end

local function openBoxes(mine)
    local folder = ReplicatedStorage:FindFirstChild("Interaction")
    local remote = folder and folder:FindFirstChild("ClientInteracted")
    if not remote then
        return
    end
    local list, number = {}, {}
    for index, entry in ipairs(mine.brought) do
        if entry.slot then
            table.insert(list, entry)
            number[entry] = index
        end
    end
    table.sort(list, function(a, b) -- square by square
        local x, y = a.slot.cell.order, b.slot.cell.order
        return x < y or x == y and number[a] < number[b]
    end)
    local cell = nil
    for index, entry in ipairs(list) do
        if entry.slot.cell ~= cell then -- the game opens only what is near
            cell = entry.slot.cell
            mine.body.PutBody(cell.frame + Vector3.new(0, mine.truck and 8 or 3, 0))
            task.wait(0.4)
        end
        if mine.halt then
            return
        elseif OPENS[entry.want.item.kind] or entry.want.item.kind == "Blueprint" and not Shop.hasBlueprint(entry.want.item.id) then
            tell(mine, ("Opening box %d of %d"):format(index, #list))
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

local function sell(mine, entry)
    if not entry.sold then
        entry.sold = true
        astray[entry.model], origins[entry.model] = true, nil
        entry.want.got += 1
        mine.state.done += 1
        mine.state.spent += entry.want.item.price
    end
end

-- Listens to what becomes the player's: the boxes that lie on a counter, and what comes out of those that unbox themselves.
local function ledger(mine)
    local folder = Items.folder()
    return folder and folder.ChildAdded:Connect(function(model)
        local entry = mine.laid[model]
        if entry then
            sell(mine, entry)
            return
        end
        task.spawn(function()
            local deadline = os.clock() + LATEST
            repeat
                local part, name, owner = model:FindFirstChild("Main"), model:FindFirstChild("ItemName"), model:FindFirstChild("Owner")
                if part and name and owner and owner.Value ~= nil then
                    if owner.Value == Players.LocalPlayer and mine.ids[name.Value] then
                        table.insert(mine.born, { model = model, part = part, id = name.Value })
                    end
                    return
                end
                task.wait()
            until not model.Parent or os.clock() > deadline
        end)
    end)
end

-- For what was paid and is gone: the model that came out of it, the nearest one.
local function match(mine, entry)
    local best, least = nil, STRAY
    for index, one in ipairs(mine.born) do
        local away = one.id == entry.want.item.id and one.model.Parent and (one.part.Position - entry.frame.Position).Magnitude or math.huge
        if away < least then
            best, least = index, away
        end
    end
    if best then
        local one = table.remove(mine.born, best)
        astray[entry.model] = nil
        entry.model, entry.part, entry.born = one.model, one.part, true
        astray[one.model] = true
    end
    return best ~= nil
end

-- Waits a moment for them; on a slow server they come later (lateBirths).
local function reborn(mine, round)
    local deadline = os.clock() + BORN
    local lacking
    repeat
        lacking = false
        for _, entry in ipairs(round) do
            if entry.sold and entry.unboxes and not entry.born and not match(mine, entry) then
                lacking = true
            end
        end
        if lacking then
            task.wait()
        end
    until not lacking or os.clock() > deadline or not mine.body.Alive()
    for _, entry in ipairs(round) do
        if entry.sold and entry.unboxes and not entry.born then
            table.insert(mine.unborn, entry)
        end
    end
end

-- Marks what has become the player's; returns how many are still unpaid.
local function markSold(mine, round)
    local left = 0
    for _, entry in ipairs(round) do
        if not entry.sold and paid(entry) then
            sell(mine, entry)
        elseif not entry.sold and not entry.gone and entry.model.Parent then
            left += 1
        end
    end
    return left
end

-- A box that rolled off the counter (a high pile topples, live) goes back onto it. Not in this client's hands any more: it is left out.
local function putBack(mine, store, round)
    local again, counter = false, store.counter
    for _, entry in ipairs(round) do
        local at = counter.CFrame:PointToObjectSpace(entry.part.Position)
        local off = at.Y < 0 or math.abs(at.X) > counter.Size.X / 2 + ROLLED or math.abs(at.Z) > counter.Size.Z / 2 + ROLLED
        if off and not entry.sold and not entry.gone and entry.model.Parent then
            if Items.held(entry.model) then
                Items.place(entry.model, entry.frame + Vector3.new(0, 0.3, 0))
                again = true
            else
                entry.gone = true
            end
        end
    end
    if again then
        task.wait(settle + NOTICE)
    end
end

local function pay(mine, store, round)
    local strange, since = nil, nil
    tell(mine, "Paying", store)
    task.wait(NOTICE)
    local deadline = os.clock() + PAY
    repeat
        putBack(mine, store, round)
        local left, owed = 0, 0
        for _, entry in ipairs(round) do
            if not entry.sold and not entry.gone and entry.model.Parent then
                left += 1
                owed += entry.want.item.price
            end
        end
        if left == 0 or not mine.going then
            return
        end
        local before, count = left, 1
        local result, text = Cashier.turn(store, function(prompt) -- never more than what we put there
            local cost
            count, cost = readPrompt(prompt)
            return cost ~= nil and count <= left and cost <= owed
        end)
        if result == "sold" then
            local seen = os.clock() + 1.5
            repeat -- they become the player's one after the other, over a frame or two
                left = markSold(mine, round)
                if left > before - count then
                    task.wait()
                end
            until left <= before - count or os.clock() > seen
        elseif result == "money" then
            finish(mine, "Out of money")
            return
        elseif result == "broken" then
            finish(mine, "The shop does not answer any more. Rejoin the game, then it does")
            return
        elseif result == "other" then
            strange = text -- not all of them seen yet, or something else lies there
            since = since or os.clock()
            if os.clock() - since > FOREIGN then
                if mine.truck then -- it is somewhere else: by hand it is put right
                    mine.blocked, mine.visited[store.model] = true, nil
                    return
                elseif clearCounter(mine, store, round) > 0 then
                    strange = nil
                end
                since = nil
            end
        end
        task.wait()
    until os.clock() > deadline or not mine.body.Alive()
    if strange then
        finish(mine, "Something else lies on the counter. The cashier asks: " .. tostring(strange), true)
    end
end

-- The round ----------------------------------------------------------------------------------------------------------------

-- The game tells a cashier's number when somebody stands before it.
local function meet(mine, store)
    if Cashier.info(store) then
        return true
    end
    tell(mine, "Greeting the cashier", store)
    local place = store.counter.CFrame * CFrame.new(0, 3, 0)
    for _, child in ipairs(store.model:GetChildren()) do
        if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") then
            place = child:GetPivot() * CFrame.new(0, 0, -5)
        end
    end
    local deadline = os.clock() + MEET
    mine.at, mine.since = place.Position, os.clock()
    if mine.truck then
        mine.pilot.To(mine.body.ForBody(CFrame.new(place.Position)))
    else
        mine.body.Put(CFrame.new(place.Position))
    end
    repeat
        task.wait()
    until Cashier.info(store) or not mine.going or os.clock() > deadline
    if not Cashier.info(store) and mine.going then
        finish(mine, "The cashier did not notice you." .. closedHint(store), closedHint(store) == "")
        return false
    end
    return mine.going
end

-- The next box for this store (nil: any store). Nothing: nil, and why: "money", "closed" and that store, or nothing (the shelf is empty).
local function pick(mine, store, round, budget)
    local busy = mine.busy or {}
    local now = os.clock()
    local except = {}
    for model, till in pairs(mine.skip) do
        except[model] = till > now or nil
    end
    for _, entry in ipairs(round) do
        except[entry.model] = true
    end
    for model in pairs(mine.taken or {}) do
        except[model] = true
    end
    local why, shut = nil, nil
    for _, want in ipairs(mine.wants) do
        if want.left > 0 and mine.noRoom[want.item.id] then
            why = why or "room"
            continue
        end
        if want.left > 0 and want.item.kind == "Blueprint" and Shop.hasBlueprint(want.item.id) then
            want.left = 0 -- not sold twice
        end
        if want.left > 0 and want.item.price > budget then
            why = why or "money"
        elseif want.left > 0 then
            local model, where = Shop.onShelf(want.item.id, except)
            while model and busy[where.model] do -- its cashier is being paid: goods from there would get mixed up with those on the counter
                except[model] = true
                model, where = Shop.onShelf(want.item.id, except)
            end
            if model and not Shop.isOpen(where) then -- its cashier does not notice anybody then (live)
                why, shut = "closed", where
            elseif model and (not store or where.model == store.model) then
                return want, model, where
            end
        end
    end
    return nil, why, shut
end

-- The truck goes round the shelves of one store for what is wanted and fits on the counter. Nothing is moved yet. `owed`: money that is not free.
-- Returns the store, what it got hold of, and why there is no more.
local function sweep(mine, owed)
    local round, store, pack, why, shut = {}, nil, nil, nil, nil
    mine.noRoom = {}
    while #round < TRUCK_ROUND do
        local want, model, where = pick(mine, store, round, money() - owed)
        if not want then
            why, shut = model or "empty", where
            break
        end
        local entry = { model = model, part = Shop.main(model), want = want }
        if want.item.kind ~= "Blueprint" and not reserve(mine, entry) then
            mine.noRoom[want.item.id] = true
            continue
        end
        store = where
        pack = pack or newPack(store.counter.Size.X, store.counter.Size.Z, TRUCK_HIGH)
        if not counterFrame(pack, store.counter, entry.part.Size) then
            release(mine, entry)
            break
        end
        table.insert(round, entry)
        want.left -= 1
        owed += want.item.price
    end
    local got = {}
    if #round > 0 and meet(mine, store) then
        visit(mine, store, round)
        tell(mine, "Emptying the shelves", store)
        mine.last = store
        local open, began = table.clone(round), os.clock()
        while #open > 0 and mine.going and mine.body.Alive() and os.clock() - began < KEPT do
            local first = open[1]
            local near, top = {}, nil
            for _, entry in ipairs(open) do
                local at = entry.part.Position
                if entry.part.Parent and ((at - first.part.Position) * Vector3.new(1, 0, 1)).Magnitude < REACH then
                    table.insert(near, entry)
                    top = math.max(top or at.Y, at.Y)
                end
            end
            if #near == 0 then -- it has gone meanwhile
                table.remove(open, 1)
                continue
            end
            local at = first.part.Position
            if not steer(mine, Vector3.new(at.X, top, at.Z)) then
                break
            end
            local since, held, changed = os.clock(), 0, os.clock()
            repeat
                task.wait()
                local now = 0
                for _, entry in ipairs(near) do
                    now += Items.held(entry.model) and 1 or 0
                end
                if now ~= held then
                    held, changed = now, os.clock()
                end
            until held == #near or held > 0 and os.clock() - changed > MORE or os.clock() - since > (#got > 0 and SWEEP or FIRST)
            for index = #open, 1, -1 do
                local entry = open[index]
                if table.find(near, entry) or Items.held(entry.model) then
                    table.remove(open, index)
                    if Items.held(entry.model) then
                        table.insert(got, entry)
                        mine.over = Vector3.new(at.X, top, at.Z)
                    else
                        mine.skip[entry.model] = os.clock() + 1
                    end
                end
            end
            mine.fails = held > 0 and 0 or mine.fails + 1
            if mine.fails >= FAILS then
                finish(mine, "The truck does not get hold of anything on the shelves", true)
            end
        end
    end
    for _, entry in ipairs(round) do
        if not table.find(got, entry) then
            entry.want.left += 1
            release(mine, entry)
        end
    end
    if #round > 0 then
        why = nil
    end
    return store, got, why, shut
end

-- All of it on the counter in one moment. What is not in this client's hands any more stays where it is.
local function layDown(mine, store, round)
    local pack = newPack(store.counter.Size.X, store.counter.Size.Z, TRUCK_HIGH)
    table.sort(round, function(a, b) -- from the end: the big ones first, at the bottom
        local x, y = a.part.Size, b.part.Size
        return x.X * x.Z * x.Y < y.X * y.Z * y.Y
    end)
    for index = #round, 1, -1 do
        local entry = round[index]
        local frame = entry.part.Parent and Items.held(entry.model) and counterFrame(pack, store.counter, entry.part.Size)
        if frame then
            entry.origin, entry.frame = origins[entry.model] or entry.part.CFrame, frame
            origins[entry.model] = entry.origin
            entry.unboxes = entry.model:FindFirstChild("GiftAutoUnbox") ~= nil
            mine.laid[entry.model] = entry
            Items.place(entry.model, frame)
        else
            entry.want.left += 1
            release(mine, entry)
            table.remove(round, index)
        end
    end
end

-- What nobody paid goes back to where it was.
local function giveBack(mine, round)
    for _, entry in ipairs(round) do
        if not entry.sold and not paid(entry) and entry.part.Parent and mine.body.Alive() and (Items.held(entry.model) or hold(mine, entry.model, entry.part)) then
            Items.place(entry.model, entry.origin)
            origins[entry.model] = nil
            if not mine.truck then
                task.wait(settle)
            end
        end
    end
    if mine.truck then
        task.wait(settle)
    end
end

-- The paid ones, all at once.
local function deliverLoad(mine, store, load)
    tell(mine, #load == 1 and "Teleporting 1 box home" or ("Teleporting %d boxes home"):format(#load))
    local function missing()
        for _, entry in ipairs(load) do
            if entry.model.Parent and entry.part.Parent and not Items.held(entry.model) then
                return true
            end
        end
        return false
    end
    if missing() then
        steer(mine, store.counter.Position + Vector3.new(0, 2, 0))
        local deadline = os.clock() + SWEEP
        repeat
            task.wait()
        until not missing() or os.clock() > deadline
    end
    for _, entry in ipairs(load) do
        if entry.model.Parent and entry.part.Parent and (entry.slot or reserve(mine, entry)) then
            put(mine, entry)
        end
    end
end

-- Lays boxes on one store's counter. Returns the store, what lies there, and why there is no more.
local function fill(mine)
    local round, store, pack, began, owed = {}, nil, nil, nil, 0
    mine.noRoom = {}
    while mine.going and mine.body.Alive() and #round < ROUND and not (began and os.clock() - began > FILL) do
        local want, model, where = pick(mine, store, round, money() - owed)
        if not want then
            return store, round, model or "empty", where
        elseif not meet(mine, where) then
            break
        end
        local entry = { model = model, part = Shop.main(model), want = want }
        if want.item.kind ~= "Blueprint" and not reserve(mine, entry) then
            mine.noRoom[want.item.id] = true
            continue
        end
        store = where
        mine.last = store
        visit(mine, store, round, model)
        pack = pack or newPack(store.counter.Size.X, store.counter.Size.Z, HIGH)
        local part = entry.part
        local frame = counterFrame(pack, store.counter, part.Size)
        if not frame then
            release(mine, entry)
            break
        end
        tell(mine, "Taking " .. want.item.name, store)
        if hold(mine, model, part) then
            mine.fails = 0
            local origin = origins[model] or part.CFrame
            origins[model] = origin
            Items.place(model, frame)
            entry.origin, entry.frame, entry.unboxes = origin, frame, model:FindFirstChild("GiftAutoUnbox") ~= nil
            mine.laid[model] = entry
            table.insert(round, entry)
            began = began or os.clock()
            want.left -= 1
            owed += want.item.price
            local following, model2 = pick(mine, store, round, money() - owed)
            ahead(mine, following and Shop.main(model2))
            task.wait(settle)
        else
            release(mine, entry)
            mine.skip[model] = os.clock() + 1.5 -- on a slow server the first one after a long way is often refused
            mine.fails += 1
            if mine.fails >= FAILS then
                finish(mine, "The game does not hand over anything from the shelves", true)
            end
        end
    end
    return store, round, nil
end

-- Nothing to fetch: waits for the shelf, or ends it.
local function idle(mine, why, shut)
    if why == "money" then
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
            tell(mine, "Waiting for new stock", mine.last)
            if os.clock() - mine.empty > REFILL then
                finish(mine, "The shelf stays empty")
            end
            task.wait(0.05)
        end
    elseif why == "room" then -- the ones below are not certain to be there yet
        mine.crowded = mine.crowded or os.clock()
        tell(mine, "Making sure the lower ones are there")
        if os.clock() - mine.crowded > (#mine.loose > 0 and mine.truck and 0.5 or STUCK) then
            mine.crowded = nil
            if #mine.loose > 0 and mine.truck then
                mine.blocked = true -- something lies askew in the pile: only by hand
            else
                for id in pairs(mine.noRoom) do
                    mine.stack:Renew(id)
                end
            end
        end
        task.wait(0.05)
    else
        task.wait()
    end
end

local function quietly(mine, store, sold)
    mine.quiet = sold > 0 and 0 or (mine.quiet or 0) + 1
    if mine.quiet >= QUIET then
        local hint = closedHint(store)
        finish(mine, "The cashier does not answer." .. (hint ~= "" and hint or " If no shop does, rejoin the game"), hint == "")
    end
end

-- More money gone than what was counted: something is paid that this does not see. Never again as with the gifts.
local function overspent(mine)
    if mine.money - money() > mine.cost then
        finish(mine, "More money went than this order costs, so it stopped to be safe")
        return true
    end
    return false
end

local function byHand(mine)
    while mine.going and not (mine.handTill and os.clock() > mine.handTill) do
        if not mine.body.Alive() then
            finish(mine, "Your character died")
            break
        end
        if overspent(mine) then
            break
        end
        catchUp(mine)
        local store, round, why, shut = fill(mine)
        if #round > 0 then
            mine.empty, mine.crowded = nil, nil
            if mine.going then
                pay(mine, store, round)
            end
            markSold(mine, round)
            giveBack(mine, round)
            reborn(mine, round)
            local load, sold = {}, 0
            for _, entry in ipairs(round) do
                sold += entry.sold and 1 or 0
                if entry.sold and entry.model.Parent then
                    table.insert(load, entry)
                elseif not entry.sold then
                    entry.want.left += 1
                    release(mine, entry)
                end
            end
            bring(mine, load)
            quietly(mine, store, sold)
        else
            idle(mine, why, shut)
        end
    end
end

-- Pays one counter and sends home what is paid, while the truck is somewhere else already.
local function checkout(mine, store, round)
    local ok, wrong = xpcall(pay, debug.traceback, mine, store, round)
    if not ok then
        Logger.error("Auto Buy: " .. tostring(wrong))
        finish(mine, "Something went wrong, see the log", true)
    end
    markSold(mine, round)
    reborn(mine, round)
    local load, waiting, back, sold = {}, {}, {}, 0
    for _, entry in ipairs(round) do
        if entry.sold then
            sold += 1
            if entry.model.Parent then
                table.insert(load, entry)
            end
        else
            entry.want.left += 1
            release(mine, entry)
            if not paid(entry) and entry.part.Parent then
                table.insert(back, entry)
            end
        end
    end
    if #load > 0 then
        tell(mine, #load == 1 and "Teleporting 1 box home" or ("Teleporting %d boxes home"):format(#load))
    end
    for _, entry in ipairs(load) do
        if Items.held(entry.model) and entry.slot then
            put(mine, entry)
        else -- the game has taken it back meanwhile: the truck has to get it
            table.insert(waiting, entry)
        end
    end
    if #waiting > 0 then
        table.insert(mine.waiting, { store = store, load = waiting })
    end
    for _, entry in ipairs(back) do
        if Items.held(entry.model) then
            Items.place(entry.model, entry.origin)
            origins[entry.model] = nil
        else
            table.insert(mine.unpaid, entry)
        end
    end
    if sold > 0 then
        mine.paidAt = os.clock()
    end
    quietly(mine, store, sold)
    for _, entry in ipairs(round) do
        mine.taken[entry.model] = nil
        mine.owed -= entry.want.item.price
    end
    mine.busy[store.model] = nil
    mine.active -= 1
end

-- Whether it is worth waiting: there is less than the shelves have held, and they are filling up.
local function restocking(mine)
    if not mine.paidAt or os.clock() - mine.paidAt > RESTOCK then
        return false
    end
    local there, wanted = {}, 0
    for _, model in ipairs(Shop.goods()) do
        local id, part, owner = Shop.idOf(model), Shop.main(model), model:FindFirstChild("Owner")
        if id and mine.ids[id] and part and not part.Anchored and not mine.taken[model] and (not owner or owner.Value == nil or owner.Value == Players.LocalPlayer) then
            there[id] = (there[id] or 0) + 1
        end
    end
    for _, want in ipairs(mine.wants) do
        local id = want.item.id
        mine.shelf[id] = math.max(mine.shelf[id] or 0, there[id] or 0)
        wanted += math.max(math.min(mine.shelf[id], want.left) - (there[id] or 0), 0)
    end
    return wanted > 0
end

local function byTruck(mine)
    local rounds = 0
    mine.busy, mine.taken, mine.waiting, mine.unpaid, mine.owed, mine.active = {}, {}, {}, {}, 0, 0
    while mine.active > 0 or #mine.waiting > 0 or mine.going and not mine.blocked do
        if not mine.body.Alive() then
            finish(mine, "You are not in the truck any more")
            break
        elseif #mine.waiting > 0 then
            local one = table.remove(mine.waiting, 1)
            deliverLoad(mine, one.store, one.load)
        elseif not mine.going or mine.blocked then
            task.wait()
        else
            if overspent(mine) then
                continue
            end
            if mine.active == 0 then -- on the counter it would be in the way of the next ones
                catchUp(mine)
                if rounds >= TIDY then
                    rounds = 0
                    local list = leftBehind(mine)
                    if #list > 0 then
                        bring(mine, list, "Going back for %d of %d")
                    end
                end
            end
            if mine.active == 0 and restocking(mine) then
                if mine.over then
                    steer(mine, mine.over) -- over the shelf already: what comes is this client's at once
                end
                task.wait(0.1)
                continue
            end
            local store, round, why, shut = sweep(mine, mine.owed)
            local count = {}
            for _, entry in ipairs(round) do
                local id = entry.want.item.id
                count[id] = (count[id] or 0) + 1
                mine.shelf[id] = math.max(mine.shelf[id] or 0, count[id])
            end
            if #round > 0 then
                layDown(mine, store, round)
            end
            if #round > 0 then
                rounds += 1
                mine.empty, mine.crowded = nil, nil
                mine.busy[store.model] = true
                mine.active += 1
                for _, entry in ipairs(round) do
                    mine.taken[entry.model] = true
                    mine.owed += entry.want.item.price
                end
                local at = mine.pilot.At()
                if at and ((at - store.counter.Position) * Vector3.new(1, 0, 1)).Magnitude < NEXT_TO then -- the cashier would say nothing
                    steer(mine, at + Vector3.new(0, ASIDE, 0))
                end
                task.spawn(checkout, mine, store, round)
                task.wait(settle)
            elseif mine.active > 0 then
                if mine.over then
                    steer(mine, mine.over + Vector3.new(0, ASIDE, 0)) -- near for when the shelf fills up, but not in the cashier's way
                end
                task.wait()
            else
                if why == "empty" and mine.over then
                    steer(mine, mine.over)
                end
                idle(mine, why, shut)
                if mine.empty and pick(mine, nil, round, money()) then
                    task.wait(0.08) -- the rest of the shelf comes in the same moment
                end
            end
        end
    end
    giveBack(mine, mine.unpaid)
    mine.busy, mine.taken = {}, {}
    if #mine.watch > BY_HAND or not mine.auto then
        lastLook(mine)
    end
    mine.pilot.Home()
    task.wait(mine.auto and 0 or Items.late()) -- what went astray shows then
end

-- One way of doing it, with a mistake in it caught: the rest is still tried again.
local function attempt(mine, work)
    local ok, wrong = xpcall(work, debug.traceback, mine)
    if not ok then
        Logger.error("Auto Buy: " .. tostring(wrong))
        finish(mine, "Something went wrong, see the log", true)
    end
end

-- Into an empty truck of the player's, when there is one that can go.
local function board(mine)
    local own = Truck.find(mine.body.Home.Position)
    if own and mine.going and mine.body.Board(own) then
        mine.truck, mine.auto, mine.blocked = own, true, false
        mine.pilot = Truck.pilot(mine.body, own, { Mine = OWN })
        return true
    end
    return false
end

-- By truck as long as that works, by hand while something is in its way, and by truck again.
local function work(mine)
    repeat
        if mine.truck then
            mine.blocked = false
            attempt(mine, byTruck)
            if mine.auto or mine.blocked or mine.again then -- also out of the one the player sat in: it stands where it stood
                if mine.body.Leave(true) then
                    mine.truck, mine.pilot, mine.at = nil, nil, nil
                    task.wait(#mine.brought > 0 and Items.late() or 0) -- the game takes everything back now: what did not arrive shows
                elseif not mine.auto then
                    finish(mine, "Something is in the way of your truck, and you did not get out of it")
                end
            end
        end
        if not mine.truck then
            mine.busy, mine.taken = {}, {}
            mine.handTill = mine.trucks and os.clock() + HAND_FOR or nil
            attempt(mine, byHand)
            if mine.going and mine.trucks then
                attempt(mine, catchUp)
                board(mine)
            end
        end
    until not mine.going
end

-- Stuck: a moment later once more from the start, with only what is still lacking.
local function repair(mine)
    for try = 1, REPAIRS do
        local lacking = 0
        for _, want in ipairs(mine.wants) do
            want.left = want.count - want.got
            lacking += want.left
        end
        if not mine.again or mine.halt or lacking == 0 or not mine.body.Alive() then
            return
        end
        Logger.info(("Auto Buy: %s. Trying again (%d of %d)"):format(tostring(mine.why), try, REPAIRS))
        tell(mine, ("Fixing it, try %d of %d"):format(try, REPAIRS))
        task.wait(PAUSE * try)
        if mine.halt then
            return
        end
        mine.going, mine.why, mine.again = true, nil, nil
        mine.fails, mine.quiet, mine.empty, mine.visited, mine.skip = 0, 0, nil, {}, {}
        work(mine)
    end
end

local function carrier(mine)
    if mine.auto then
        board(mine)
    elseif mine.truck then
        mine.pilot = Truck.pilot(mine.body, mine.truck, { Mine = OWN })
    end
    attempt(mine, rescue)
    work(mine)
    repair(mine)
    lastLook(mine)
    if mine.open and not mine.halt and mine.body.Alive() and #mine.brought > 0 then
        openBoxes(mine)
    end
end

-- The nearest ground of that size with nothing at all on it. `flat`: upright, at the height of the ground; half: from its middle to its edges. `level`: only where its
-- corners are as high as its middle. Returns its middle, looking away from there.
local function freeGround(flat, half, ignore, from, far, size, level)
    local params = OverlapParams.new()
    params.FilterDescendantsInstances = ignore
    for out = from, far, 6 do
        for _, side in ipairs({ { 0, half.Z }, { -90, half.X }, { 90, half.X }, { 180, half.Z } }) do -- front, right, left, back
            local space = flat * CFrame.Angles(0, math.rad(side[1]), 0) * CFrame.new(0, 0, -side[2] - out - APART - size.Z / 2)
            local ground = Workspace:Raycast(space.Position + Vector3.new(0, 3, 0), Vector3.new(0, -6, 0))
            local high = math.max(size.Y, 6)
            if ground and #Workspace:GetPartBoundsInBox(space + Vector3.new(0, high / 2 + 1, 0), Vector3.new(size.X + 3, high, size.Z + 3), params) == 0 then
                local even = true
                for _, corner in ipairs(level and { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } or {}) do
                    local under = Workspace:Raycast((space * CFrame.new(corner[1] * size.X / 2, 3, corner[2] * size.Z / 2)).Position, Vector3.new(0, -6, 0))
                    even = even and under ~= nil and math.abs(under.Position.Y - ground.Position.Y) <= EVEN
                end
                if even then
                    return space.Rotation + Vector3.new(space.X, ground.Position.Y, space.Z)
                end
            end
        end
    end
    return nil
end

function AutoBuy.running()
    return run ~= nil
end

-- The same number of each, one of every blueprint that is missing; what is left over goes to the cheapest.
function AutoBuy.share(items, budget)
    local left, counts, total, sum = math.min(budget, money()), {}, 0, 0
    local open = {}
    local start = left
    local list = table.clone(items)
    table.sort(list, function(a, b)
        return a.price < b.price
    end)
    local function add(item, count)
        counts[item.id] = (counts[item.id] or 0) + count
        total += count
        left -= count * item.price
    end
    for _, item in ipairs(list) do
        if item.kind ~= "Blueprint" then
            table.insert(open, item)
            sum += item.price
        elseif item.price <= left and not Shop.hasBlueprint(item.id) then
            add(item, 1)
        end
    end
    local each = sum > 0 and math.floor(left / sum) or 0
    for _, item in ipairs(open) do
        add(item, each)
    end
    for _, item in ipairs(open) do
        if item.price > 0 and item.price <= left then
            add(item, 1)
        end
    end
    return counts, total, start - left
end

function AutoBuy.wants(items, amount)
    local wants, total = {}, 0
    for _, item in ipairs(items) do
        local count = type(amount) == "table" and (amount[item.id] or 0) or item.kind == "Blueprint" and 1 or math.max(1, math.floor(amount))
        if count > 0 then
            table.insert(wants, { item = item, left = count, count = count, got = 0 })
            total += count
        end
    end
    return wants, total
end

function AutoBuy.start(items, amount, options)
    if run then
        return false, "Still buying"
    elseif #items == 0 then
        return false, "Choose something to buy first"
    end
    local wants, total = AutoBuy.wants(items, amount)
    if total == 0 then
        return false, "That budget does not pay for any of it"
    end
    local cheapest = math.huge
    for _, want in ipairs(wants) do
        cheapest = math.min(cheapest, want.item.price)
    end
    if money() < cheapest then
        return false, "Not enough money"
    end
    local truck, beside, why = nil, nil, nil
    local human = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    local seated = human and human.SeatPart ~= nil
    local flat, half, from = nil, Vector3.zero, 0 -- where the boxes are laid round
    if options.truck and seated then
        truck, why = Truck.current("Truck Buy")
        if not truck then
            return false, why
        end
        local look = truck.home.LookVector * Vector3.new(1, 0, 1)
        flat = CFrame.lookAt(truck.home.Position, truck.home.Position + look) * CFrame.new(truck.middle.X, truck.least.Y, truck.middle.Z)
        half, from = (truck.most - truck.least) / 2, 2
        beside = freeGround(flat, half, { truck.model, Players.LocalPlayer.Character }, from, FAR, BESIDE)
        if not beside then
            return false, "There is no free ground near the truck for the boxes"
        end
        beside *= CFrame.new(0, 3.2, BESIDE.Z / 2 + 1)
    end
    local body
    body, why = Phantom.start(truck, beside)
    if not body then
        return false, why
    end
    if not flat then
        local look = body.Home.LookVector * Vector3.new(1, 0, 1)
        look = look.Magnitude > 0.1 and look.Unit or Vector3.new(0, 0, -1)
        local ground = body.Home.Position - Vector3.new(0, 3, 0)
        flat = CFrame.lookAt(ground, ground + look)
    end
    local place = options.place
    if place then -- what has no slot there lies beside it
        flat, half, from = place.base, Vector3.one * math.max(place.size.X, place.size.Z) * 0.71, 0
    end
    local ignore = { Players.LocalPlayer.Character, body.Copy, truck and truck.model }
    local function ground(size, first)
        for turn = 0, 2 do -- straight on and to the sides, then between those
            local at = freeGround(flat * CFrame.Angles(0, math.rad(turn * 30), 0), half, ignore, from, HEAPS_FAR, size, true)
            if at then
                return at
            end
        end
        return first and (freeGround(flat, half, ignore, from, HEAPS_FAR, size) or flat * CFrame.new(0, 0, -half.Z - APART - size.Z / 2)) or nil -- else right before the player
    end
    local state = { text = "Starting", doing = "Getting ready", done = 0, total = total, spent = 0 }
    local mine = {
        going = true, wants = wants, brought = {}, skip = {}, fails = 0, lost = 0, state = state, body = body,
        open = options.open == true, truck = truck, auto = options.truck == true and not seated and total >= FEW, trucks = options.truck == true and total >= FEW, visited = {}, noRoom = {},
        stack = Stack.new({ Ignore = ignore, Ground = ground, Place = place }), home = flat.Position, unborn = {}, loose = {}, laid = setmetatable({}, { __mode = "k" }), born = {}, ids = {}, watch = {}, shelf = {}, money = money(), cost = 0,
    }
    function mine.match(entry)
        return match(mine, entry)
    end
    for _, want in ipairs(wants) do
        mine.ids[want.item.id] = true
        if not (place and place.slots[want.item.id]) and want.item.kind ~= "Blueprint" then
            mine.stack:Expect(want.item.id, want.item.size or Vector3.new(2, 2, 2), want.count)
        end
        mine.cost += want.count * want.item.price
    end
    run, AutoBuy.state = mine, state
    local link = ledger(mine)
    task.spawn(function()
        local ok, wrong = xpcall(carrier, debug.traceback, mine)
        if not ok then
            Logger.error("Auto Buy: " .. tostring(wrong))
            finish(mine, "Something went wrong, see the log")
        end
        body.Stop()
        if link then
            link:Disconnect()
        end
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
