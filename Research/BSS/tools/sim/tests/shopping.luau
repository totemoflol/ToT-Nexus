-- Lumber Tycoon 2's Auto Buy (Games/LT2/src/Features/AutoBuy.lua) against a stand-in shop that does what was seen live on 2026-12-25:
--   a box is handed to a client whose character is near it (as the server knows it, HOP_LAG late), one at a time, for 1.75 s
--   the cashier sells everything at once that the player put on the counter within the last 4 s (stacked too), notices it NOTICE s after that, takes
--   the confirmation only PACE s after the question, and answers nothing for AGAIN s after an EndChat
--   a call without the cashier's ID breaks the shops for that player for good
--   OPEN = true     Open Boxes       TOUCH, VIEWX, VIEWY   a phone
--   Seen since: a box takes 2 s to open and no other is taken meanwhile; now and then a paid box jumps back to the shop when the next one is asked for
--   TRUCK = true    only Truck Buy, with a truck
--   MANY = true     full shelves       HUNDREDS = 300   only one big order of that many hatchets (BIG = true: in boxes 7 studs high, which take several heaps), REFILL s until a shelf is full again
--   PLACE = true    only Purchase And Place and Use All My Money (also with TOUCH, OPEN)
--   UNBOX = true    gifts, which unbox themselves when they are paid (live 2026-12-26), a pile left behind by an earlier run; with TRUCK by truck
--   HOLES = true    with UNBOX, TRUCK: big gifts in several layers, every fifth goes back to the shop, somebody's truck stands over the shelf for a while
--   MENDS = true    only what goes wrong: things an earlier run left on the counter, a shop that hands over nothing for a while
--   Says nothing about the real server beyond that.
local mk = SIM.w.mk
OPEN = OPEN == true
local MANY = MANY == true
PACE, NOTICE, AGAIN = PACE or 0.15, NOTICE or 0.28, AGAIN or 0.6
LAG = LAG or 0.05
recOf(game).p.PlaceId = 13822889
recOf(game:GetService("Players")).p.MaxPlayers = 6
recOf(game:GetService("Lighting")).p.ClockTime = 14.5
for _, name in ipairs({ "Map", "FlowerZones", "Flowers", "Honeycombs", "HivePlatforms", "Toys", "NPCs", "Gates", "MonsterSpawners", "Territories" }) do
    local object = workspace:FindFirstChild(name)
    if object then
        object:Destroy()
    end
end
workspace.FallenPartsDestroyHeight = -400
mk("Part", { Name = "Ground", Position = Vector3.new(0, -1, 0), Size = Vector3.new(2000, 2, 2000), Anchored = true }, workspace)
local storage = game:GetService("ReplicatedStorage")
local models = mk("Folder", { Name = "PlayerModels" }, workspace)
do
    local interaction = mk("Folder", { Name = "Interaction" }, storage)
    for _, name in ipairs({ "RemoteProxy", "ClientInteracted", "ClientIsDragging" }) do
        mk("RemoteEvent", { Name = name }, interaction)
    end
end
local talk = mk("Folder", { Name = "NPCDialog" }, storage)
mk("RemoteFunction", { Name = "PlayerChatted" }, talk)
local prompt = mk("RemoteEvent", { Name = "PromptChat" }, talk)
local stats = SIM.player:FindFirstChild("leaderstats") or mk("Folder", { Name = "leaderstats" }, SIM.player)
local money = mk("IntValue", { Name = "Money", Value = 100000 }, stats)
local blueprints = mk("Folder", { Name = "PlayerBlueprints" }, SIM.player)
mk("Folder", { Name = "Wall" }, blueprints)

local GOODS = { -- id, name, price, type, size, shelf spots, seconds to refill
    { "Hatchet", "Basic Hatchet", 12, "Tool", BIG and Vector3.new(3.4, 7, 3.4) or Vector3.new(3, 1, 1), MANY and 8 or 3, REFILL or 4 },
    { "Conveyor", "Straight Conveyor", 80, "Structure", Vector3.new(2, 2, 3), MANY and 6 or 2, 4 },
    { "ConveyorB", "Straight Conveyor", 95, "Structure", Vector3.new(2, 2, 3), 1, 4 },
    { "Wall", "Corrugated Wall", 60, "Blueprint", Vector3.new(2, 1, 2), 1, 4 },
    { "Door", "Basic Door", 100, "Blueprint", Vector3.new(2, 1, 2), 1, 4 },
    { "Car", "Hauler", 90000, "Vehicle", Vector3.new(4, 4, 4), 1, 30 },
}
if UNBOX then
    table.insert(GOODS, { "2026CGift_Dice", "Pentagonal Present", 55, "Gift", HOLES and Vector3.new(3.6, 3, 3.6) or Vector3.new(1.9, 1.6, 1.9), 6, 0.8 })
end
local info = mk("Folder", { Name = "ClientItemInfo" }, storage)
for _, good in ipairs(GOODS) do
    local entry = mk("Folder", { Name = good[1] }, info)
    mk("StringValue", { Name = "ItemName", Value = good[2] }, entry)
    mk("IntValue", { Name = "Price", Value = good[3] }, entry)
end
local stores = mk("Folder", { Name = "Stores" }, workspace)
local function store(name, at, id)
    local model = mk("Model", { Name = name }, stores)
    local counter = mk("Part", { Name = "Counter", Position = at, Size = Vector3.new(7.6, 0.4, 3.6), Anchored = true }, model)
    local seller = mk("Model", { Name = name .. "Seller" }, model)
    mk("Part", { Name = "HumanoidRootPart", Position = at + Vector3.new(0, 1, 4), Size = Vector3.new(2, 2, 1), Anchored = true, CanCollide = false }, seller)
    mk("Humanoid", {}, seller)
    local choice = mk("DialogChoice", { Name = "BuyPrompt" }, seller)
    return { counter = counter, seller = seller, id = id, choice = choice, thanks = mk("DialogChoice", { Name = "Thanks" }, seller), poor = mk("DialogChoice", { Name = "NoThanks" }, seller) }
end
local wood, cars = store("Wood", Vector3.new(300, 2, 0), 12), store("Cars", Vector3.new(700, 2, 0), 13)
local shelves = { (mk("Model", { Name = "ShopItems" }, stores)), (mk("Model", { Name = "ShopItems" }, stores)) }
local function stock(good, spot)
    local car = good[1] == "Car"
    local box = mk("Model", { Name = "Box" })
    local row = table.find(GOODS, good)
    mk("Part", { Name = "Main", Position = (car and Vector3.new(720, 2.1, 0) or Vector3.new(310 + spot * 5, 0.6 + good[5].Y / 2, row * 6)), Size = good[5] }, box)
    mk("StringValue", { Name = "BoxItemName", Value = good[1] }, box)
    mk("StringValue", { Name = "Type", Value = good[4] }, box)
    mk("ObjectValue", { Name = "Owner" }, box)
    if good[4] == "Gift" then
        mk("Script", { Name = "GiftAutoUnbox" }, box)
    end
    box.Parent = shelves[car and 2 or 1]
    return box
end
local goodOf, spotOf = {}, {}
for _, good in ipairs(GOODS) do
    for spot = 1, good[6] do
        local box = stock(good, spot)
        goodOf[box], spotOf[box] = good, spot
    end
end

-- the stand-in server
local count = { sold = 0, tooFast = 0, refused = 0, opened = 0, foreign = 0, rounds = 0, ended = -9, jumped = 0, jumps = 0, opening = false }
local known = nil -- where the server thinks the character is
local holder, heldTill = nil, 0
local touched, broken, lastWord, asked = {}, false, -1e9, nil
local function body()
    local character = SIM.player.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end
game:GetService("RunService").Heartbeat:Connect(function()
    local root = body()
    if root then
        local at = root.Position
        task.delay(LAG, function()
            known = at
        end)
        for _, each in ipairs({ wood, cars }) do
            local near = known and (known - each.seller.HumanoidRootPart.Position).Magnitude < 9
            if near and not each.told then
                each.told = true
                task.delay(0.3, function()
                    fireEvent(recOf(prompt), "OnClientEvent", true, { Character = each.seller, Name = "Seller", ID = each.id, Dialog = each.seller })
                end)
            end
        end
    end
end)
isnetworkowner = function(part)
    return holder ~= nil and part.Parent == holder and os.clock() < heldTill
end
getgenv().isnetworkowner = isnetworkowner
SIM.invoke.ClientIsDragging = function(model)
    if os.clock() < (count.deaf or 0) then
        return
    end
    task.delay(0.04, function()
        local part = model.Parent and model:FindFirstChild("Main")
        if part and known and (known - part.Position).Magnitude < 20 then
            if holder and holder ~= model and holder.Parent == models then
                count.jumps += 1
                if count.jumps % 6 == 2 then
                    holder.Main.CFrame = count.heldFrom
                    count.jumped += 1
                end
            end
            if holder ~= model then
                count.heldFrom = part.CFrame
            end
            holder, heldTill = model, os.clock() + 1.75
            model.Owner.Value = SIM.player
            touched[model] = os.clock()
        else
            count.refused += 1
        end
    end)
end
local function on(each)
    local list, cost = {}, 0
    for _, shelf in ipairs(shelves) do
        for _, box in ipairs(shelf:GetChildren()) do
            local away = (box.Main.Position - each.counter.Position)
            if math.abs(away.X) < 4.5 and math.abs(away.Z) < 2.5 and math.abs(away.Y) < 11 and touched[box] and (TRUCKING or MENDS or os.clock() - touched[box] < 4) and os.clock() - touched[box] > NOTICE
                and not (goodOf[box][4] == "Blueprint" and blueprints:FindFirstChild(goodOf[box][1])) then
                table.insert(list, box)
                cost += goodOf[box][3]
            end
        end
    end
    return #list > 0 and list or nil, cost
end
count.unbox = function(box) -- in the same frame: the box is gone, a new model is there, still empty; its things come 0.1 s later
    local at = box.Main.CFrame
    local gift = mk("Model", { Name = "Model" })
    gift.Parent = models
    box:Destroy()
    task.delay(0.1, function()
        mk("Part", { Name = "Main", CFrame = at, Size = HOLES and Vector3.new(3.6, 3, 3.6) or Vector3.new(1.9, 1.6, 1.9) }, gift)
        mk("StringValue", { Name = "ItemName", Value = "2026CGift_Dice" }, gift)
        mk("ObjectValue", { Name = "Owner", Value = SIM.player }, gift)
    end)
end
count.holes = function(ready, seated, owns, since, set, button)
    local hub, home, wanted = getgenv().ToTLumber, Vector3.new(40, 0, 40), 40
    ready()
    isnetworkowner = owns
    getgenv().isnetworkowner = owns
    money.Value = 10000
    set("buy.items", { ["Pentagonal Present  $55"] = true })
    set("buy.amount", wanted)
    SIM.run(3)
    local seen, came, back, bad, high, theirs, freed, satAfter, hand = {}, 0, 0, 0, 0, nil, nil, false, 0
    local watch = game:GetService("RunService").Heartbeat:Connect(function()
        for _, box in ipairs(shelves[1]:GetChildren()) do
            touched[box] = touched[box] or 0
        end
        local here = {}
        for _, gift in ipairs(models:GetChildren()) do
            local part = gift:FindFirstChild("ItemName") and gift.ItemName.Value == "2026CGift_Dice" and gift:FindFirstChild("Main")
            if part and (part.Position - home).Magnitude < 100 then
                table.insert(here, part.Position)
                if not seen[gift] then
                    seen[gift] = true
                    came += 1
                    if came % 5 == 0 then -- the server never got this move
                        back += 1
                        task.delay(0.3, function()
                            if holder == gift then
                                holder = nil
                            end
                            since[gift] = nil
                            part.CFrame = CFrame.new(wood.counter.Position + Vector3.new(back % 4 * 4 - 6, 1.8, 8))
                        end)
                    end
                end
            end
        end
        for _, at in ipairs(here) do
            high = math.max(high, at.Y)
            local held = at.Y < 2
            for _, other in ipairs(here) do
                held = held or ((other - at) * Vector3.new(1, 0, 1)).Magnitude < 0.6 and at.Y - other.Y > 2.5 and at.Y - other.Y < 3.5
            end
            bad += held and 0 or 1
        end
        if not theirs and hub.AutoBuy.state.done >= 12 and hub.AutoBuy.running() then
            theirs = mk("Model", { Name = "Theirs" }, models)
            mk("Part", { Name = "Main", Position = Vector3.new(327, 9, 42), Size = Vector3.new(30, 1, 8) }, theirs)
            mk("VehicleSeat", { Name = "DriveSeat", Position = Vector3.new(327, 11, 42), Size = Vector3.new(2, 1, 2) }, theirs)
            task.delay(5, function()
                theirs:Destroy()
                freed = os.clock()
            end)
        end
        hand += theirs and not freed and not seated() and 1 or 0
        satAfter = satAfter or freed ~= nil and seated()
    end)
    local began, sold = os.clock(), count.sold
    SIM.press(button("Purchase"), TOUCH)
    SIM.runUntil(function()
        return not hub.AutoBuy.running()
    end, 200)
    watch:Disconnect()
    local state, near, places = hub.AutoBuy.state, 0, {}
    for gift in pairs(seen) do
        near += gift.Parent and (gift.Main.Position - home).Magnitude < 100 and 1 or 0
        places[tostring(gift.Main.Position)] = true
    end
    local slots = 0
    for _ in pairs(places) do
        slots += 1
    end
    SIM.print(("RESULT holes: %d of %d in %.1f s, %d went back to the shop, %d here, highest %.1f: %s"):format(state.done, state.total, os.clock() - began, back, near, high, state.text))
    SIM.check("all of them here in the end, each in a place of its own", state.done == wanted and count.sold - sold == wanted and near == wanted and slots == wanted and back >= 8)
    SIM.check(("several layers, never one over a hole (%d)"):format(bad), high > 4 and bad == 0)
    SIM.check("their truck in the way: by hand meanwhile, then by truck again", hand > 0 and satAfter)
    SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
end
SIM.invoke.PlayerChatted = function(who, word)
    if type(who) ~= "table" or who.ID == nil then
        broken = true
        error("ServerScriptService.NPCDialog.NPCDialog:22: attempt to index nil with 'ChattedFuntion'")
    elseif broken then
        return nil
    end
    local each = who.ID == wood.id and wood or cars
    if word == "EndChat" then
        asked = nil
        count.ended = os.clock()
        return nil
    end
    if word == "Initiate" then
        if os.clock() - count.ended < AGAIN or TRUCKING and (known - each.counter.Position).Magnitude < 25 then -- or the truck is in the way
            return nil
        end
        local cost
        asked, cost = on(each)
        if asked then
            lastWord = os.clock()
            each.choice.ResponseDialog = #asked == 1 and ("Buy this %s for $%d?"):format(goodOf[asked[1]][2], cost) or ("Buy these %d items for $%d?"):format(#asked, cost)
            return each.choice
        end
        return nil
    end
    local boxes, cost = asked, 0
    asked = nil
    if os.clock() - lastWord < PACE then
        count.tooFast += 1
        return nil
    end
    if not boxes or on(each) == nil then
        return nil
    end
    for _, box in ipairs(boxes) do
        cost += goodOf[box][3]
    end
    if money.Value < cost then
        return each.poor
    end
    money.Value -= cost
    count.rounds += 1
    for _, box in ipairs(boxes) do
        local good, spot = goodOf[box], spotOf[box]
        count.sold += 1
        box.BoxItemName.Name = "PurchasedBoxItemName"
        box.Name = "Box Purchased by TestPlayer"
        box.Parent = models
        if good[4] == "Blueprint" then
            mk("Folder", { Name = good[1] }, blueprints)
        elseif good[4] == "Gift" then
            count.unbox(box)
        end
        task.delay(good[7], function()
            local new = stock(good, spot)
            goodOf[new], spotOf[new] = good, spot
        end)
    end
    return each.thanks
end
SIM.invoke.ClientInteracted = function(box, action)
    if action == "Open box" and box.Parent == models and (known - box.Main.Position).Magnitude < 30 then
        if count.opening then
            return
        end
        count.opening = true
        task.delay(2, function()
            count.opening = false
            count.opened += 1
            count.foreign += goodOf[box][4] ~= "Tool" and 1 or 0
            box:Destroy()
        end)
    end
end

-- the script
FILESYS["ToTHub/lumber-tycoon.json"] = game:GetService("HttpService"):JSONEncode({ ["ui.autoupdate"] = false, ["buy.open"] = OPEN, ["buy.fast"] = false })
SIM.run(1)
local root = body()
root.CFrame = CFrame.new(0, 3, 0)
SIM.run(1)
local source = SIM.http["https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/LT2/Main.lua"]
task.spawn(assert(loadstring(source, "=LT2")))
SIM.runUntil(function()
    return getgenv().ToTLumber ~= nil or #ERRORS > 0
end, 30)
local hub = getgenv().ToTLumber
SIM.check("it starts", hub ~= nil)
if not hub then
    SIM.printLogs(1, 30)
    SIM.report()
    return
end
local tab = hub.Window.TabsByName["Auto Buy"]
tab:Select()
SIM.run(1)
local function text(wanted)
    for _, object in ipairs(tab.Frame:GetDescendants()) do
        if (object:IsA("TextLabel") or object:IsA("TextButton")) and object.Text:find(wanted, 1, true) then
            return object
        end
    end
end
local function button(wanted)
    local label = text(wanted)
    return label and (label:IsA("TextButton") and label or label:FindFirstAncestorWhichIsA("TextButton"))
end
local set = hub.Config.set
do -- choosing: a mini window by group
    local picker
    local function find(name, wanted) -- a line of it by its text
        for _, object in ipairs(picker:GetDescendants()) do
            if object.Name == name and object:IsA("TextButton") and (not wanted or object.Label.Text == wanted) then
                return object
            end
        end
    end
    local function lines()
        local list = {}
        for _, object in ipairs(picker.Items:GetChildren()) do
            if object.Name == "Item" then
                table.insert(list, object.Label.Text .. " " .. object.Price.Text)
            end
        end
        return table.concat(list, ", ")
    end
    SIM.press(button("Items"), TOUCH)
    SIM.run(0.6)
    picker = hub.Window.Main:FindFirstChild("ItemPicker", true)
    SIM.check("the items open in a mini window", picker ~= nil and hub.Window.OverlayPanel == picker)
    local groups = {}
    for _, object in ipairs(picker.Groups:GetChildren()) do
        if object.Name == "Group" then
            table.insert(groups, object.Label.Text .. " " .. object.Count.Text)
        end
    end
    SIM.check("its groups: " .. table.concat(groups, ", "), table.concat(groups, ", ") == (GROUPS and table.concat(groups, ", ") or "Chosen 0, Axes 1, Trucks 1, Conveyors 2" .. (UNBOX and ", Gifts 1" or "")))
    SIM.check("the first group is open: " .. lines(), lines():find("Basic Hatchet $12", 1, true) == 1 or GROUPS)
    SIM.press(find("Group", "Conveyors"), TOUCH)
    SIM.run(0.3)
    SIM.check("another group, twins told apart: " .. lines(), lines():find("Straight Conveyor [Conveyor] $80, Straight Conveyor [ConveyorB] $95", 1, true) ~= nil)
    SIM.press(find("Item", "Straight Conveyor [Conveyor]"), TOUCH)
    SIM.press(find("Group", "Trucks"), TOUCH)
    SIM.run(0.3)
    SIM.press(find("Item", "Hauler"), TOUCH)
    SIM.run(0.3)
    local chosen = hub.Config.get("buy.items")
    SIM.check("two pressed, two chosen: " .. picker.Sum.Text, chosen["Straight Conveyor [Conveyor]  $80"] and chosen["Hauler  $90,000"] and picker.Sum.Text == "2 kinds, 2 in all, $90,080")
    if PICTURE then
        SIM.snap("buylist")
    end
    SIM.press(find("Group", "Chosen"), TOUCH)
    SIM.run(0.3)
    SIM.check("what is chosen, by group: " .. lines(), lines() == "Hauler $90,000, Straight Conveyor [Conveyor] $80")
    SIM.press(find("Item", "Hauler"), TOUCH)
    SIM.run(0.3)
    SIM.check("taken off again", hub.Config.get("buy.items")["Hauler  $90,000"] == nil)
    picker.Search.Text = "hatch"
    SIM.run(0.3)
    SIM.check("the search goes over all groups: " .. lines(), lines():find("Basic Hatchet $12", 1, true) ~= nil and not lines():find("Conveyor", 1, true))
    picker.Search.Text = "corrugated"
    SIM.run(0.3)
    SIM.check("no blueprints", lines() == "")
    if PICTURE then
        picker.Search.Text = "con"
        SIM.run(0.4)
        SIM.snap("buysearch")
    end
    SIM.press(find("Group", "Axes"), TOUCH) -- ends the search
    SIM.run(0.3)
    SIM.check("a group ends the search: " .. lines(), picker.Search.Text == "" and lines():find("Basic Hatchet", 1, true) ~= nil)
    SIM.press(find("Clear"), TOUCH)
    SIM.run(0.3)
    SIM.check("unselect all", next(hub.Config.get("buy.items")) == nil and picker.Sum.Text == "Nothing chosen")
    for _, object in ipairs(picker:GetDescendants()) do
        if object:IsA("TextLabel") and object.Text ~= "" and not object.TextFits then
            SIM.check("cut off: " .. object.Text, false)
        end
    end
    SIM.press(find("Done"), TOUCH)
    SIM.run(0.4)
    SIM.check("closed", hub.Window.OverlayPanel == nil and picker.Parent == nil)
end

if TRUCK then -- Truck Buy: the driver's client gets everything loose near the truck, all at once (GRAB s later), until the truck has been away for a second
    local function trucking()
        local human = SIM.player.Character:FindFirstChildOfClass("Humanoid")
        local truck = mk("Model", { Name = "Pickup1_Vehicle" }, models)
        local main = mk("Part", { Name = "Main", Position = Vector3.new(0, 2, 0), Size = Vector3.new(8, 1, 5) }, truck)
        mk("Part", { Name = "Bed", Position = Vector3.new(0, 2, 11), Size = Vector3.new(9, 1, 18), CanCollide = false }, truck)
        mk("Part", { Name = "Roof", Position = Vector3.new(0, 7.8, 0), Size = Vector3.new(8, 0.2, 5), CanCollide = false }, truck)
        local seat = mk("VehicleSeat", { Name = "DriveSeat", Position = Vector3.new(-2, 3, 0), Size = Vector3.new(2, 1, 2), CanCollide = false }, truck)
        mk("ObjectValue", { Name = "Owner", Value = SIM.player }, truck)
        truck.PrimaryPart = main
        recOf(main).p.AssemblyRootPart = main
        set("buy.fast", true)
        set("buy.items", { ["Basic Hatchet  $12"] = true, ["Straight Conveyor [Conveyor]  $80"] = true, ["Hauler  $90,000"] = true })
        set("buy.amount", 2)
        recOf(human).p.SeatPart = seat
        local cargo = mk("Model", { Name = "Log" }, models)
        mk("Part", { Name = "WoodSection", Position = Vector3.new(0, 4, 10), Size = Vector3.new(1, 1, 4) }, cargo)
        SIM.press(button("Purchase"), TOUCH)
        SIM.run(0.5)
        SIM.check("a loaded truck: nothing happens", not hub.AutoBuy.running())
        cargo.WoodSection.CFrame = CFrame.new(5, 1, 5)
        SIM.press(button("Purchase"), TOUCH)
        SIM.run(0.5)
        SIM.check("something against the truck: nothing happens", not hub.AutoBuy.running() and main.Position == Vector3.new(0, 2, 0))
        for side = -1, 1, 2 do -- other loads on both sides of it
            local load = mk("Model", { Name = "Load" }, models)
            mk("Part", { Name = "WoodSection", Position = Vector3.new(side * 9, 3, 5), Size = Vector3.new(4, 4, 12), Anchored = true }, load)
        end
        cargo:Destroy()
        local since, last = {}, {}
        game:GetService("RunService").Heartbeat:Connect(function()
            local human2 = SIM.player.Character:FindFirstChildOfClass("Humanoid")
            if recOf(human2).p.SeatPart == seat then
                root.CFrame = seat.CFrame * CFrame.new(0, 2, 0)
            elseif ONFOOT then
                since, last = {}, {}
            end
            local middle = truck:GetPivot() * Vector3.new(0, 0, 8)
            for _, folder in ipairs({ shelves[1], shelves[2], models }) do
                for _, box in ipairs(folder:GetChildren()) do
                    local part = box ~= truck and box:FindFirstChild("Main")
                    if part then
                        local away = part.Position - middle
                        if (away * Vector3.new(1, 0, 1)).Magnitude < 12 and math.abs(away.Y) < 10 then
                            since[box] = since[box] or os.clock()
                            last[box] = os.clock()
                        elseif last[box] and os.clock() - last[box] > 1.7 then
                            since[box] = nil
                        end
                    end
                end
            end
        end)
        isnetworkowner = function(part)
            return part == main and (not ONFOOT or recOf(human).p.SeatPart == seat) or since[part.Parent] ~= nil and os.clock() - since[part.Parent] > 0.28
        end
        getgenv().isnetworkowner = isnetworkowner
        for _, folder in ipairs(shelves) do -- the cashier does not ask who put it there
            for _, box in ipairs(folder:GetChildren()) do
                touched[box] = 0
            end
        end
        TRUCKING = true
        for _, box in ipairs(shelves[1]:GetChildren()) do -- another shelf, too far for the same grab
            if goodOf[box][1] == "Conveyor" then
                box.Main.CFrame += Vector3.new(0, 0, 45)
            end
        end
        local lost, off = 0, {}
        game:GetService("RunService").Heartbeat:Connect(function() -- goods that nobody dragged are taken back
            for _, shelf in ipairs(shelves) do
                for _, box in ipairs(shelf:GetChildren()) do
                    local on = math.min((box.Main.Position - wood.counter.Position).Magnitude, (box.Main.Position - cars.counter.Position).Magnitude) < 7
                    off[box] = on and (off[box] or os.clock()) or nil
                    if on and box.Owner.Value == nil and os.clock() - off[box] > 1 then
                        local good, spot = goodOf[box], spotOf[box]
                        box:Destroy()
                        lost += 1
                        local new = stock(good, spot)
                        goodOf[new], spotOf[new] = good, spot
                    end
                end
            end
        end)
        if HOLES then
            count.holes(function()
                ONFOOT = true
                truck:PivotTo(CFrame.new(0, 2, 0))
                root.CFrame = CFrame.new(40, 3, 40)
                recOf(human).p.SeatPart, recOf(seat).p.Occupant = nil, nil
            end, function()
                return recOf(human).p.SeatPart == seat
            end, function(part)
                return part == main and recOf(human).p.SeatPart == seat or since[part.Parent] ~= nil and os.clock() - since[part.Parent] > 0.28 or holder ~= nil and part.Parent == holder and os.clock() < heldTill
            end, since, set, button)
            SIM.check("the truck is back where it stood", (truck:GetPivot().Position - Vector3.new(0, 2, 0)).Magnitude < 0.01 and recOf(human).p.SeatPart == nil)
            SIM.report()
            return
        end
        local before, began = money.Value, os.clock()
        SIM.press(button("Purchase"), TOUCH)
        SIM.run(0.3)
        local phantom = workspace:FindFirstChild("ToTPhantom")
        SIM.check("the phantom stands beside the truck", phantom ~= nil and math.abs(phantom.HumanoidRootPart.Position.X) + math.abs(phantom.HumanoidRootPart.Position.Z) > 5)
        SIM.runUntil(function()
            return not hub.AutoBuy.running()
        end, 40)
        local state, here, under = hub.AutoBuy.state, 0, 0
        for _, box in ipairs(models:GetChildren()) do
            if box ~= truck and box.Name ~= "Load" then
                local at = box.Main.Position
                here += (at * Vector3.new(1, 0, 1)).Magnitude < 60 and 1 or 0
                under += math.abs(at.X) < 11 and at.Z > -3 and at.Z < 20 and 1 or 0
            end
        end
        SIM.print(("RESULT truck: %d of %d in %.1f s, %d payments, spent %d: %s"):format(state.done, state.total, os.clock() - began, count.rounds, before - money.Value, state.text))
        SIM.check("nothing was taken back from the counter (" .. lost .. ")", lost == 0)
        SIM.check("out of money for the second car, the rest is paid", state.done == 5 and before - money.Value == 24 + 160 + 90000 and count.rounds == 2)
        SIM.check(("all near the truck (%d here), none under it or on the loads beside it (%d)"):format(here, under), here == 5 and under == 0)
        SIM.run(0.5)
        SIM.check("the truck is back where it stood", (main.Position - Vector3.new(0, 2, 0)).Magnitude < 1 and main.CFrame.UpVector.Y > 0.99 and workspace.CurrentCamera.CameraSubject == human)
        if UNBOX then
            recOf(human).p.SeatPart = seat
            money.Value = 10000
            set("buy.items", { ["Pentagonal Present  $55"] = true })
            set("buy.amount", 20)
            local watch2 = game:GetService("RunService").Heartbeat:Connect(function()
                for _, box in ipairs(shelves[1]:GetChildren()) do
                    touched[box] = touched[box] or 0
                end
            end)
            SIM.run(6)
            local sold, start = count.sold, os.clock()
            local had = #models:GetChildren()
            SIM.press(button("Purchase"), TOUCH)
            SIM.runUntil(function()
                return not hub.AutoBuy.running()
            end, 90)
            watch2:Disconnect()
            local state4, near = hub.AutoBuy.state, 0
            for _, gift in ipairs(models:GetChildren()) do
                near += gift:FindFirstChild("ItemName") and gift.ItemName.Value == "2026CGift_Dice" and (gift.Main.Position * Vector3.new(1, 0, 1)).Magnitude < 70 and 1 or 0
            end
            SIM.print(("RESULT gifts by truck: %d of %d in %.1f s, paid %d, %d here (%d things before): %s"):format(state4.done, state4.total, os.clock() - start, 10000 - money.Value, near, had, state4.text))
            SIM.check("as many as asked for, all here", state4.done == 20 and count.sold - sold == 20 and 10000 - money.Value == 1100 and near == 20)
            SIM.report()
            return
        end
        -- somebody's truck stands over the shelf: it gets out and goes on by hand
        do
            money.Value = 1000
            local strange = mk("Model", { Name = "Theirs" }, models)
            mk("Part", { Name = "Main", Position = Vector3.new(315, 6, 6), Size = Vector3.new(30, 1, 8) }, strange)
            mk("VehicleSeat", { Name = "DriveSeat", Position = Vector3.new(315, 8, 6), Size = Vector3.new(2, 1, 2) }, strange)
            local owned = isnetworkowner
            isnetworkowner = function(part)
                return owned(part) or holder ~= nil and part.Parent == holder and os.clock() < heldTill
            end
            getgenv().isnetworkowner = isnetworkowner
            set("buy.items", { ["Basic Hatchet  $12"] = true })
            set("buy.amount", 2)
            SIM.run(6)
            local paidBefore = money.Value
            local moved = strange.Main.CFrame
            SIM.press(button("Purchase"), TOUCH)
            SIM.runUntil(function()
                return not hub.AutoBuy.running()
            end, 40)
            local state3 = hub.AutoBuy.state
            SIM.check(("a strange truck in the way: %d of %d by hand, %s"):format(state3.done, state3.total, state3.text), state3.done == 2 and paidBefore - money.Value == 24 and recOf(human).p.SeatPart == nil)
            SIM.check("their truck was not touched, ours is back", strange.Main.CFrame == moved and (main.Position - Vector3.new(0, 2, 0)).Magnitude < 0.01)
            strange:Destroy()
            isnetworkowner = owned
            getgenv().isnetworkowner = owned
            for _, box in ipairs(models:GetChildren()) do
                if box.Name:find("^Box") then
                    box:Destroy()
                end
            end
            recOf(human).p.SeatPart = seat
            SIM.run(0.5)
        end
        -- the player gets thrown out in the middle of it
        money.Value = 1000
        set("buy.items", { ["Basic Hatchet  $12"] = true })
        SIM.run(6)
        for _, box in ipairs(shelves[1]:GetChildren()) do
            touched[box] = 0
        end
        SIM.press(button("Purchase"), TOUCH)
        SIM.run(0.4)
        recOf(human).p.SeatPart = nil
        SIM.runUntil(function()
            return not hub.AutoBuy.running()
        end, 20)
        SIM.check("out of the truck: " .. hub.AutoBuy.state.text, hub.AutoBuy.state.text == "You are not in the truck any more" and workspace:FindFirstChild("ToTPhantom") == nil)
        -- on foot: it gets in by itself
        ONFOOT = true
        truck:PivotTo(CFrame.new(0, 2, 0))
        root.CFrame = CFrame.new(40, 3, 40)
        recOf(human).p.SeatPart, recOf(seat).p.Occupant = nil, nil
        SIM.run(7)
        for _, box in ipairs(shelves[1]:GetChildren()) do
            touched[box] = 0
        end
        set("buy.amount", 4)
        money.Value, before = 1000, 1000
        local sat = false
        local watch = game:GetService("RunService").Heartbeat:Connect(function()
            for _, box in ipairs(shelves[1]:GetChildren()) do -- also what comes new
                touched[box] = touched[box] or 0
            end
            sat = sat or recOf(human).p.SeatPart == seat
        end)
        began = os.clock()
        SIM.press(button("Purchase"), TOUCH)
        SIM.run(0.3)
        SIM.runUntil(function()
            return not hub.AutoBuy.running()
        end, 40)
        state = hub.AutoBuy.state
        SIM.print(("RESULT by itself: %d of %d in %.1f s, truck used %s: %s"):format(state.done, state.total, os.clock() - began, tostring(sat), state.text))
        SIM.check("on foot it takes the truck by itself", sat and state.done == 4 and before - money.Value == 48)
        SIM.check("truck back, got out, the character where the player is", (truck:GetPivot().Position - Vector3.new(0, 2, 0)).Magnitude < 0.01 and recOf(human).p.SeatPart == nil and (root.Position - Vector3.new(40, 3, 40)).Magnitude < 6)
        local close = 0
        for _, box in ipairs(models:GetChildren()) do
            close += box ~= truck and box.Name ~= "Load" and box:FindFirstChild("Main") and (box.Main.Position - Vector3.new(40, 0, 40)).Magnitude < 30 and 1 or 0
        end
        SIM.check("the boxes lie by the player, not by the truck: " .. close, close == 4)
        watch:Disconnect()
        SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
    end
    trucking()
    if #ERRORS > 0 or SIM.logged("[Error]") then
        SIM.printLogs(1, 40)
    end
    SIM.report()
    return
end
SIM.press(button("Purchase"), TOUCH)
SIM.run(1)
SIM.check("nothing chosen: nothing happens", not hub.AutoBuy.running())
set("buy.items", { ["Basic Hatchet  $12"] = true, ["Straight Conveyor [Conveyor]  $80"] = true, ["Hauler  $90,000"] = true })
set("buy.amount", 3)
SIM.run(0.5)
SIM.check("the sum: " .. (text(" in all") and text(" in all").Text or "?"), text("3 kinds, 9 in all, $270,276") ~= nil)
SIM.check("the row says how many", text("3 chosen") ~= nil)

count.lies = function(kind) -- that good on the counter, and on the shelf
    local counter, shelf = 0, 0
    for _, box in ipairs(shelves[1]:GetChildren()) do
        if goodOf[box][1] == kind then
            local on = (box.Main.Position - wood.counter.Position) * Vector3.new(1, 0, 1)
            counter += on.Magnitude < 5 and 1 or 0
            shelf += on.Magnitude >= 5 and 1 or 0
        end
    end
    return counter, shelf
end
if UNBOX and not TRUCK then
    for number = 1, 12 do -- left behind round the counter
        local gift = mk("Model", { Name = "Model" }, models)
        mk("Part", { Name = "Main", Position = wood.counter.Position + Vector3.new(number % 4 * 3 - 14, -1.2, 6 + number // 4 * 3), Size = Vector3.new(1.9, 1.6, 1.9) }, gift)
        mk("StringValue", { Name = "ItemName", Value = "2026CGift_Dice" }, gift)
        mk("ObjectValue", { Name = "Owner", Value = SIM.player }, gift)
    end
    set("buy.items", { ["Pentagonal Present  $55"] = true })
    set("buy.amount", 20)
    SIM.run(0.4)
    local before, began = money.Value, os.clock()
    SIM.press(button("Purchase"), TOUCH)
    SIM.runUntil(function()
        return not hub.AutoBuy.running()
    end, 120)
    local state, here, all = hub.AutoBuy.state, 0, 0
    for _, gift in ipairs(models:GetChildren()) do
        all += 1
        here += (gift.Main.Position * Vector3.new(1, 0, 1)).Magnitude < 40 and 1 or 0
    end
    SIM.print(("RESULT gifts: %d of %d in %.1f s, paid %d, %d of %d here, sold %d: %s"):format(state.done, state.total, os.clock() - began, before - money.Value, here, all, count.sold, state.text))
    SIM.check("as many as asked for and no more", state.done == 20 and count.sold == 20 and before - money.Value == 20 * 55 and state.spent == 20 * 55)
    SIM.check("all here, those left behind too", here == 32 and all == 32)
    SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
    SIM.report()
    return
end
if MENDS then
    local function wait(most)
        SIM.runUntil(function()
            return not hub.AutoBuy.running()
        end, most)
    end
    -- an earlier run died: a conveyor nobody paid and three gifts of the player's lie on the counter
    local left
    for _, box in ipairs(shelves[1]:GetChildren()) do
        if goodOf[box][1] == "Conveyor" then
            left = box
        end
    end
    left.Main.CFrame = CFrame.new(wood.counter.Position + Vector3.new(1, 1.3, 0))
    touched[left] = 0
    local gifts = {}
    for number = 1, 3 do
        local gift = mk("Model", { Name = "Gift" .. number }, models)
        mk("Part", { Name = "Main", Position = wood.counter.Position + Vector3.new(number - 3.5, 1, 0), Size = Vector3.new(1, 1, 1) }, gift)
        mk("StringValue", { Name = "ItemName", Value = "2026CGift_Dice" }, gift)
        mk("StringValue", { Name = "Type", Value = "Gift" }, gift)
        mk("ObjectValue", { Name = "Owner", Value = SIM.player }, gift)
        gifts[number] = gift
    end
    local alien = mk("Model", { Name = "Alien" }, models) -- somebody else's beside them
    mk("Part", { Name = "Main", Position = wood.counter.Position + Vector3.new(3, 1, 1), Size = Vector3.new(1, 1, 1) }, alien)
    mk("ObjectValue", { Name = "Owner" }, alien)
    set("buy.items", { ["Basic Hatchet  $12"] = true })
    set("buy.amount", 3)
    SIM.run(0.4)
    local before, began = money.Value, os.clock()
    SIM.press(button("Purchase"), TOUCH)
    wait(60)
    local state, here = hub.AutoBuy.state, 0
    for _, gift in ipairs(gifts) do
        here += (gift.Main.Position * Vector3.new(1, 0, 1)).Magnitude < 30 and 1 or 0
    end
    SIM.print(("RESULT leftovers: %d of %d in %.1f s: %s"):format(state.done, state.total, os.clock() - began, state.text))
    SIM.check("bought all the same, nothing else paid", state.done == 3 and before - money.Value == 36)
    SIM.check("the forgotten gifts came along: " .. here, here == 3)
    SIM.check("the unpaid one is off the counter", (count.lies("Conveyor")) == 0 and left.Parent == shelves[1])
    SIM.check("somebody else's stays", (alien.Main.Position - wood.counter.Position).Magnitude < 5)
    -- the shop hands over nothing for a while
    SIM.run(5)
    count.deaf = os.clock() + 18
    before = money.Value
    SIM.press(button("Purchase"), TOUCH)
    wait(90)
    state = hub.AutoBuy.state
    SIM.check(("stuck, then on by itself: %d of %d, %s"):format(state.done, state.total, state.text), state.done == 3 and before - money.Value == 36 and SIM.logged("Trying again"))
    -- for good: it gives up after a few tries, and Stop ends the waiting
    count.deaf = math.huge
    SIM.run(5)
    SIM.press(button("Purchase"), TOUCH)
    SIM.runUntil(function()
        return hub.AutoBuy.state.text:find("Fixing it", 1, true) ~= nil
    end, 40)
    SIM.press(button("Stop Purchasing"), TOUCH)
    wait(12)
    SIM.check("Stop ends it, also while it waits: " .. hub.AutoBuy.state.text, not hub.AutoBuy.running() and workspace:FindFirstChild("ToTPhantom") == nil)
    SIM.press(button("Purchase"), TOUCH)
    wait(150)
    SIM.check("it does not try for ever: " .. hub.AutoBuy.state.text, not hub.AutoBuy.running() and hub.AutoBuy.state.done == 0)
    SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
    SIM.report()
    return
end
if PLACE then
    SIM.lens = true
    local view = hub.ArrangeView
    local camera = workspace.CurrentCamera
    set("buy.bybudget", true)
    SIM.run(0.4)
    SIM.press(button("Use All My Money"), TOUCH)
    SIM.run(0.4)
    if PICTURE then
        SIM.snap("allmoney")
    end
    SIM.check("Use All My Money: " .. hub.Config.get("buy.budget"), hub.Config.get("buy.budget") == money.Value)
    set("buy.bybudget", false)
    set("buy.items", {})
    SIM.run(0.4)
    SIM.press(button("Purchase And Place"), TOUCH)
    SIM.run(0.4)
    SIM.check("nothing chosen: no ghosts", view.mode == nil and hub.Window.Visible)
    set("buy.items", { ["Basic Hatchet  $12"] = true, ["Straight Conveyor [Conveyor]  $80"] = true })
    set("buy.amount", 4)
    SIM.run(0.4)
    SIM.press(button("Purchase And Place"), TOUCH)
    SIM.run(0.5)
    local panel = hub.Window.Hud:FindFirstChild("ItemsPanel", true)
    local function ghosts()
        local folder = workspace:FindFirstChild("ToTGhosts")
        return folder and folder:GetChildren() or {}
    end
    SIM.check(("ghosts of all %d, nothing bought yet: %s"):format(#ghosts(), panel.Title.Text), #ghosts() == 8 and view.mode == "buy" and not hub.Window.Visible and panel.Visible and panel.Grid.Visible and not hub.AutoBuy.running())
    SIM.check("the last button says Buy: " .. panel.Grid.Done.Label.Text, panel.Grid.Done.Label.Text:find("Buy", 1, true) == 1)
    SIM.press(panel.Grid.Cancel, TOUCH)
    SIM.run(0.4)
    SIM.check("Cancel: all gone, the window is back, nothing paid", #ghosts() == 0 and hub.Window.Visible and not hub.Config.get("items.select") and money.Value == 100000)
    SIM.press(button("Purchase And Place"), TOUCH)
    SIM.run(0.5)
    camera.CameraType = Enum.CameraType.Scriptable
    camera.CFrame = CFrame.lookAt(Vector3.new(0, 45, 40), Vector3.new(0, 0, -10))
    SIM.run(0.2)
    local spot = Vector3.new(-6, 0, -20)
    local at = camera:WorldToScreenPoint(spot)
    SIM.click(at.X, at.Y, TOUCH)
    SIM.run(0.4)
    local least, most = Vector3.one * math.huge, Vector3.one * -math.huge
    for _, part in ipairs(ghosts()) do
        least, most = least:Min(part.Position - part.Size / 2), most:Max(part.Position + part.Size / 2)
    end
    local off = (((least + most) / 2 - spot) * Vector3.new(1, 0, 1)).Magnitude
    SIM.check(("a press moves them there (%.1f studs off)"):format(off), off < 1 and view.info.free)
    local wide = view.info.wide
    SIM.press(panel.Grid.WideMore, TOUCH)
    SIM.run(0.3)
    do
        local high = view.info.high
        SIM.press(panel.Grid.HighMore, TOUCH)
        SIM.run(0.3)
        SIM.check(("Y: %d to %d, all %d boxes still in it"):format(high, view.info.high, view.info.count), view.info.high > high and view.info.count == 8 and #ghosts() == 8)
        SIM.press(panel.Grid.HighLess, TOUCH)
        SIM.run(0.3)
    end
    SIM.check(("one wider: %d to %d, the setting of Organise stays"):format(wide, view.info.wide), view.info.wide == wide + 1 and hub.Config.get("items.wide") == 5)
    SIM.press(panel.Grid.Turn, TOUCH)
    SIM.run(0.3)
    SIM.check("the stick is there", hub.Window.Hud:FindFirstChild("MoveStick", true).Visible)
    if PICTURE then
        SIM.snap("placebuy")
    end
    local wanted = {}
    for _, part in ipairs(ghosts()) do
        table.insert(wanted, part.Position)
    end
    SIM.press(panel.Grid.Done, TOUCH)
    SIM.run(0.5)
    SIM.check("now it buys, no ghosts any more", hub.AutoBuy.running() and #ghosts() == 0 and not hub.Config.get("items.select"))
    SIM.runUntil(function()
        return not hub.AutoBuy.running()
    end, 120)
    SIM.run(0.5)
    local state, right, boxes = hub.AutoBuy.state, 0, 0
    for _, box in ipairs(models:GetChildren()) do
        boxes += 1
        for _, position in ipairs(wanted) do
            if (box.Main.Position - position).Magnitude < 0.4 then
                right += 1
                break
            end
        end
    end
    SIM.print(("RESULT place: %d of %d, %d of %d boxes where their ghosts were: %s"):format(state.done, state.total, right, boxes, state.text))
    if OPEN then
        SIM.check("the hatchets are open, the rest lies where the ghosts were", count.opened == 4 and boxes == 4 and right == 4)
    else
        SIM.check("every box where its ghost was", state.done == 8 and boxes == 8 and right == 8)
    end
    -- hundreds: sized by itself, too high is refused
    set("buy.amount", 300)
    hub.Window:SetVisible(true)
    SIM.run(0.4)
    SIM.press(button("Purchase And Place"), TOUCH)
    SIM.run(0.6)
    SIM.check(("300 of each: %s"):format(panel.Title.Text), view.info.count == 600 and view.info.high <= 4 and view.info.wide * view.info.long * view.info.high >= 300)
    for _ = 1, view.info.wide - 1 do
        view.wider(-1)
    end
    SIM.run(0.4)
    view.nudge(Vector3.new(90, 0, 90)) -- away from what lies there already
    SIM.run(0.3)
    view.settle()
    SIM.press(panel.Grid.Done, TOUCH)
    SIM.run(0.4)
    hub.Window:SetVisible(true)
    SIM.run(0.3)
    SIM.check("a tower is no reason to refuse it", view.mode == nil and hub.AutoBuy.running())
    SIM.press(button("Stop Purchasing"), TOUCH)
    SIM.run(4)
    SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
    SIM.report()
    return
end
if HUNDREDS then -- a big order: HUNDREDS of the cheapest, the shelves full again at once
    money.Value = 1000000
    set("buy.items", { ["Basic Hatchet  $12"] = true })
    set("buy.amount", 1000)
    SIM.check("1000 can be chosen: " .. (text(" in all") and text(" in all").Text or "?"), hub.Config.get("buy.amount") == 1000)
    set("buy.items", { ["Basic Hatchet  $12"] = true, ["Straight Conveyor [Conveyor]  $80"] = true })
    set("buy.bybudget", true)
    set("buy.budget", 1000 * 92 + 30)
    SIM.run(0.4)
    SIM.check("a budget, two kinds: " .. (text(" for $") and text(" for $").Text or "?"), text("2,001 items for $92,012") ~= nil)
    set("buy.budget", 5e7)
    SIM.run(0.4)
    SIM.check("never more than the money there is: " .. (text(" for $") and text(" for $").Text or "?"), text("21,739 items for $999,960") ~= nil)
    set("buy.budget", 5)
    SIM.press(button("Purchase"), TOUCH)
    SIM.run(0.5)
    SIM.check("too small: nothing happens", not hub.AutoBuy.running() and count.sold == 0)
    if PICTURE then
        SIM.snap("budget")
    end
    set("buy.items", { ["Basic Hatchet  $12"] = true })
    set("buy.budget", HUNDREDS * 12 + 11)
    SIM.run(0.4)
    SIM.press(button("Purchase"), TOUCH)
    local before = os.clock()
    SIM.runUntil(function()
        return not hub.AutoBuy.running()
    end, 900, 1 / 30)
    local boxes, high, far = 0, 0, 0
    for _, box in ipairs(models:GetChildren()) do
        boxes += 1
        high = math.max(high, box.Main.Position.Y)
        far = math.max(far, (box.Main.Position * Vector3.new(1, 0, 1)).Magnitude)
    end
    local state = hub.AutoBuy.state
    SIM.print(("RESULT %d of %d in %.0f s, %d boxes here, highest %.1f, farthest %.0f studs, %d jumped back: %s"):format(state.done, state.total, os.clock() - before, boxes, high, far, count.jumped, state.text))
    SIM.check("all bought and here", state.done == HUNDREDS and boxes == HUNDREDS and state.spent == HUNDREDS * 12 and money.Value == 1000000 - HUNDREDS * 12)
    SIM.check("in heaps, not in one tower", high < 17 and far < 160)
    if BIG then
        local heaps = {}
        for _, box in ipairs(models:GetChildren()) do
            local at, found = box.Main.Position, false
            for _, heap in ipairs(heaps) do
                found = found or ((heap - at) * Vector3.new(1, 0, 1)).Magnitude < 17
            end
            if not found then
                table.insert(heaps, at)
            end
        end
        SIM.check("several heaps: " .. #heaps, #heaps >= 2)
    end
    SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
    SIM.report()
    return
end

-- a round: 5 hatchets (3 on the shelf), 5 conveyors (2), a blueprint
set("buy.items", { ["Basic Hatchet  $12"] = true, ["Straight Conveyor [Conveyor]  $80"] = true })
set("buy.amount", 5)
SIM.run(0.4)
local camera = workspace.CurrentCamera
local human = SIM.player.Character:FindFirstChildOfClass("Humanoid")
local began = os.clock()
SIM.press(button("Purchase"), TOUCH)
SIM.run(1)
local phantom = workspace:FindFirstChild("ToTPhantom")
SIM.check("a phantom stands where the player was, the camera on it", phantom ~= nil and (phantom.HumanoidRootPart.Position - Vector3.new(0, 3, 0)).Magnitude < 6 and camera.CameraSubject == phantom:FindFirstChildOfClass("Humanoid"))
SIM.check("the real character is at the shop", (root.Position - wood.counter.Position).Magnitude < 60)
SIM.check("the button stops now", button("Stop Purchasing") ~= nil)
do -- what one sees of it
    local bar, bubble = hub.Window.Hud:FindFirstChild("BuyProgress", true), hub.Window.Hud:FindFirstChild("BuyThought", true)
    SIM.check(("the bar at the top: %s, %s"):format(bar and bar.Now.Text or "none", bar and bar.Count.Text or ""), bar ~= nil and bar.Visible == not TOUCH and bar.AbsolutePosition.Y < 40 and bar.Count.Text:find("/ 10", 1, true) ~= nil)
    hub.Window:SetVisible(false)
    SIM.run(0.6)
    SIM.check(("the bubble: %s"):format(bubble and bubble.Thought.Text or "none"), bubble ~= nil and bubble.Visible and #bubble.Thought.Text > 5 and bubble.AbsolutePosition.X >= 0 and bubble.AbsolutePosition.Y >= 0
        and not hub.Window.Pill.Frame.Visible and bar.Visible)
    if PICTURE then
        SIM.snap("thinking")
    end
    hub.Window:SetVisible(true)
end
if PICTURE then
    SIM.run(1.5)
    SIM.snap("buying")
end
phantom.HumanoidRootPart.CFrame = CFrame.new(20, 3, 20) -- the player walks about
local most = 0
SIM.runUntil(function()
    local there = 0
    for _, box in ipairs(shelves[1]:GetChildren()) do
        there += (box.Main.Position - wood.counter.Position).Magnitude < 5 and 1 or 0
    end
    most = math.max(most, there)
    return not hub.AutoBuy.running()
end, 120)
local took = os.clock() - began
local mine, close, apart = 0, 0, true
local lying = {}
for _, box in ipairs(models:GetChildren()) do
    mine += 1
    local at = box.Main.Position
    close += (at * Vector3.new(1, 0, 1)).Magnitude < 28 and 1 or 0
    for _, other in ipairs(lying) do
        local gap = at - other.Main.Position
        local a, b = box.Main.Size, other.Main.Size
        if math.abs(gap.X) < (a.X + b.X) / 2 - 0.05 and math.abs(gap.Y) < (a.Y + b.Y) / 2 - 0.05 and math.abs(gap.Z) < (a.Z + b.Z) / 2 - 0.05 then
            apart = false
        end
    end
    table.insert(lying, box)
end
local state = hub.AutoBuy.state
SIM.print(("RESULT%s: %d of %d in %.1f s (%.2f s each), too fast %d, refused %d: %s"):format(MANY and ", full shelves" or "", state.done, state.total, took, took / math.max(state.done, 1), count.tooFast, count.refused, state.text))
SIM.check("everything bought, for the right price", state.done == 10 and state.total == 10 and count.sold == 10 and money.Value == 100000 - 5 * 12 - 5 * 80 and state.spent == 460)
SIM.check(("several boxes were on the counter at once (%d)"):format(most), most >= 2)
if OPEN then
    SIM.check("the five hatchets are open, nothing else", count.opened == 5 and count.foreign == 0 and mine == 5 and close == 5)
else
    SIM.check(("all of it lies before the player (%d of %d)"):format(close, mine), mine == 10 and close == 10 and apart and count.opened == 0)
end
SIM.check(("boxes that jumped back were fetched again (%d)"):format(count.jumped), count.jumped > 0)
SIM.check("the shop was never called without its number", not broken)
SIM.run(0.5)
SIM.check("the player is where the phantom went, the camera is back, the body solid", (root.Position - Vector3.new(20, 3, 20)).Magnitude < 5 and camera.CameraSubject == human and workspace:FindFirstChild("ToTPhantom") == nil
    and SIM.player.Character.Torso.CanCollide)
SIM.check("the button buys again", button("Stop Purchasing") == nil)

-- stopping: what is paid still comes
models:ClearAllChildren()
count.sold = 0
set("buy.items", { ["Basic Hatchet  $12"] = true })
set("buy.amount", 50)
SIM.run(6)
SIM.press(button("Purchase"), TOUCH)
SIM.runUntil(function()
    return count.sold >= 2
end, 30)
SIM.press(button("Stop Purchasing"), TOUCH)
SIM.runUntil(function()
    return not hub.AutoBuy.running()
end, 15)
local home = 0
for _, box in ipairs(models:GetChildren()) do
    home += (box.Main.Position - Vector3.new(20, 0, 20)).Magnitude < 30 and 1 or 0
end
SIM.check(("stopped: %d paid, %d here"):format(count.sold, home + (OPEN and count.opened - 5 or 0)), not hub.AutoBuy.running() and count.sold < 14 and home + (OPEN and count.opened - 5 or 0) == count.sold)

-- the money runs out
money.Value = 30
SIM.run(6)
set("buy.amount", 4)
SIM.press(button("Purchase"), TOUCH)
SIM.runUntil(function()
    return not hub.AutoBuy.running()
end, 40)
SIM.check(("out of money after %d: %s"):format(hub.AutoBuy.state.done, hub.AutoBuy.state.text), hub.AutoBuy.state.done == 2 and money.Value == 6 and hub.AutoBuy.state.text == "Out of money")

-- another store, and closing in the middle of it
money.Value = 200000
set("buy.items", { ["Hauler  $90,000"] = true })
set("buy.amount", 1)
SIM.run(1)
SIM.press(button("Purchase"), TOUCH)
SIM.runUntil(function()
    return not hub.AutoBuy.running()
end, 40)
SIM.check("a car from the other store", hub.AutoBuy.state.done == 1 and money.Value == 110000)
-- the blueprints
SIM.run(3)
SIM.check("one blueprint is missing", text("1 of 2 missing, $100") ~= nil)
SIM.press(button("Buy All Blueprints"), TOUCH)
SIM.runUntil(function()
    return not hub.AutoBuy.running()
end, 30)
SIM.run(3)
SIM.check("all blueprints: " .. hub.AutoBuy.state.text, hub.AutoBuy.state.done == 1 and hub.AutoBuy.state.total == 1 and blueprints:FindFirstChild("Door") ~= nil and text("You have all 2") ~= nil and money.Value == 109900)
SIM.press(button("Buy All Blueprints"), TOUCH)
SIM.run(0.5)
SIM.check("nothing more to buy there", not hub.AutoBuy.running())

-- that store closes: the other one still sells, then it says so
mk("IntValue", { Name = "Open", Value = 420 }, (mk("Folder", { Name = "Hours" }, stores.Cars)))
mk("IntValue", { Name = "Close", Value = 600 }, stores.Cars.Hours)
SIM.run(31)
set("buy.items", { ["Basic Hatchet  $12"] = true, ["Hauler  $90,000"] = true })
SIM.run(0.5)
SIM.press(button("Purchase"), TOUCH)
SIM.runUntil(function()
    return not hub.AutoBuy.running()
end, 20)
SIM.check("a closed store: " .. hub.AutoBuy.state.text, hub.AutoBuy.state.done == 1 and hub.AutoBuy.state.text == "Cars is closed, it is open from 07:00 to 10:00")
set("buy.items", { ["Basic Hatchet  $12"] = true })
set("buy.amount", 5)
SIM.run(0.5)
SIM.press(button("Purchase"), TOUCH)
SIM.run(1.2)
hub.Stop()
SIM.run(2)
SIM.check("closing: no phantom, the character back, solid", workspace:FindFirstChild("ToTPhantom") == nil and (root.Position - Vector3.new(20, 3, 20)).Magnitude < 40 and SIM.player.Character.Torso.CanCollide and camera.CameraSubject == human)
if #ERRORS > 0 or SIM.logged("[Error]") then
    SIM.printLogs(1, 40)
end
SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
SIM.report()
