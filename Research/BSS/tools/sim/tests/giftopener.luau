-- The Lumber Tycoon 2 script (Games/LT2/Main.lua): the Gift Opener against a stand-in server, on a plot with a pile of teal gifts.
-- The real server's code cannot be seen, so the stand-in can be told how it takes the presses:
--   MODEL = "parallel"   every press is taken at once
--         = "cooldown"   one open per GAP seconds, presses in between are dropped
--         = "reset"      the same, but every dropped press starts the wait again (spam keeps it locked)
--         = "queue"      every press waits in a line, an open takes GAP seconds, a press for a gift already gone DUP seconds
--   The real one is "cooldown" with GAP = 0.5, gifts and boxes apart (live, 2026-12-26); reset and queue are kept for comparison only.
--   GAP = 0.4            SHARED = true: gifts and boxes wait for each other (one limit for both)
--   REACH = 9            the server takes presses only within that many studs of the head (nil: no check); CONSUME = true:
--                        a press turned down for distance still uses up the turn
--   GIFTS = 24 within the game's reach, FAR = 0 more 10 to 14 studs away, RANGE = the circle (opener.range)
--   WHITE = 3            the gifts have no button at first; it comes after that many seconds (the 2026 white gifts)
--   BUILD = "main"       or a commit of an older build, for comparison (run.py adds the older builds it knows)
--   FEED = 0.7           gifts keep coming into reach, one every that many seconds, as when the player walks along a pile (the live
--                        case of 2026-12-26: 2.0.109 took "one taken after another" for a line and stopped pressing what was dropped)
--   SMART = false        Smart Pacing off (everything pressed again every 0.15 s, as before 1.0.5)
-- Says nothing about the real server: only how the opener behaves against each kind of server.
MODEL = MODEL or "parallel"
GAP = GAP or 0.4
DUP = DUP or 0.02
GIFTS = GIFTS or 24
FAR = FAR or 0
RANGE = RANGE or 9
BUILD = BUILD or "main"
LIMIT = LIMIT or 150
local UP, DOWN, WORK = 0.05, 0.05, 0.05 -- s: to the server, back, and the server's own work on an open

local mk = SIM.w.mk
recOf(game).p.PlaceId = 13822889
recOf(game:GetService("Players")).p.MaxPlayers = 6
recOf(game:GetService("Lighting")).p.ClockTime = 14.5
for _, name in ipairs({ "Map", "FlowerZones", "Flowers", "Honeycombs", "HivePlatforms", "Toys", "NPCs", "Gates", "MonsterSpawners", "Territories" }) do
    local object = workspace:FindFirstChild(name)
    if object then
        object:Destroy()
    end
end

-- the plot and the game's folders
local properties = mk("Folder", { Name = "Properties" }, workspace)
local property = mk("Model", { Name = "Property" }, properties)
mk("ObjectValue", { Name = "Owner", Value = SIM.player }, property)
mk("Part", { Name = "Square", Position = Vector3.new(0, -0.1, 0), Size = Vector3.new(200, 0.2, 200), Anchored = true }, property)
local models = mk("Folder", { Name = "PlayerModels" }, workspace)
local interaction = mk("Folder", { Name = "Interaction" }, game:GetService("ReplicatedStorage"))
for _, name in ipairs({ "RemoteProxy", "ClientInteracted", "ClientIsDragging" }) do
    mk("RemoteEvent", { Name = name }, interaction)
end

local function item(name, position, fields)
    local model = mk("Model", { Name = name })
    mk("Part", { Name = "Main", Position = position, Size = Vector3.new(1.5, 1.5, 1.5), Anchored = true }, model)
    for key, value in pairs(fields) do
        mk("StringValue", { Name = key, Value = value }, model)
    end
    local owner = mk("ObjectValue", { Name = "Owner", Value = SIM.player }, model)
    mk("IntValue", { Name = "LastInteraction", Value = 0 }, owner)
    return model
end
local function giveButton(gift)
    local button = mk("BindableEvent", { Name = "ButtonRemote_Main" })
    mk("StringValue", { Name = "ButtonPrompt", Value = "Open Gift" }, button)
    button.Parent = gift
end

-- the pile: GIFTS on a 2.5-stud grid round the character within the game's reach, FAR more outside it
local gifts, byModel = {}, {}
local function addGift(position, near)
    local model = item("2020CGift_Teal", position, { ItemName = "2020CGift_Teal", Type = "Gift" })
    if not WHITE then
        giveButton(model)
    end
    model.Parent = models
    local entry = { model = model, near = near, presses = 0 }
    table.insert(gifts, entry)
    byModel[model] = entry
end
do
    local spots = {}
    for x = -7.5, 7.5, 2.5 do
        for z = -7.5, 7.5, 2.5 do
            local flat = Vector3.new(x, 0, z).Magnitude
            if flat >= 2.5 and flat <= 7.6 then
                table.insert(spots, Vector3.new(x, 0.75, z))
            end
        end
    end
    table.sort(spots, function(a, b)
        return a.Magnitude < b.Magnitude
    end)
    assert(#spots >= GIFTS, "the grid holds " .. #spots .. " gifts")
    for index = 1, GIFTS do
        addGift(spots[index], true)
    end
    for index = 1, FAR do
        local angle = index / math.max(FAR, 1) * math.pi * 2
        local away = 10 + (index % 5)
        addGift(Vector3.new(math.cos(angle) * away, 0.75, math.sin(angle) * away), false)
    end
end
local another = item("2020CGift_Teal", Vector3.new(3, 0.75, -3), { ItemName = "2020CGift_Teal", Type = "Gift" }) -- someone else's
giveButton(another)
another.Owner.Value = nil
another.Parent = models
local shopBox = item("Box", Vector3.new(-3, 0.75, 3), { PurchasedBoxItemName = "BasicHatchet", Type = "Loose Item" }) -- bought in a shop
shopBox.Parent = models

-- the stand-in server
local count = { presses = 0, boxPresses = 0, taken = 0, boxesTaken = 0, dropped = 0, far = 0, farPresses = 0, wrong = 0 }
local limits = { gift = { last = -1e9, line = {}, busy = false }, box = { last = -1e9, line = {}, busy = false } }
local opening = {}
local function limitOf(kind)
    return SHARED and limits.gift or limits[kind]
end
local function head()
    local character = SIM.player.Character
    return character and character:FindFirstChild("Head")
end
local function reachOf(part)
    local at = head()
    if not at then
        return math.huge
    end
    local inside = part.CFrame:PointToObjectSpace(at.Position)
    local half = part.Size / 2
    local nearest = Vector3.new(math.clamp(inside.X, -half.X, half.X), math.clamp(inside.Y, -half.Y, half.Y), math.clamp(inside.Z, -half.Z, half.Z))
    return (inside - nearest).Magnitude
end
local function open(kind, model)
    opening[model] = true
    task.delay(WORK + DOWN, function()
        if not model.Parent then
            return
        end
        local at = model.Main.Position
        model:Destroy()
        if kind == "gift" then
            count.taken += 1
            local entry = byModel[model]
            local box = item("Box", at, { PurchasedBoxItemName = "TealBall", Type = "Loose Item" })
            box.Parent = models
            byModel[box] = entry
            if entry then
                entry.giftAt = os.clock()
            end
        else
            count.boxesTaken += 1
            local ball = item("TealBall", at, { ItemName = "TealBall", Type = "Loose Item" })
            ball.Parent = models
            local entry = byModel[model]
            if entry then
                entry.ballAt = os.clock()
            end
        end
    end)
end
local function work(limit)
    if limit.busy then
        return
    end
    limit.busy = true
    task.spawn(function()
        while #limit.line > 0 do
            local press = table.remove(limit.line, 1)
            if press.model.Parent and not opening[press.model] then
                open(press.kind, press.model)
                task.wait(GAP)
            else
                task.wait(DUP)
            end
        end
        limit.busy = false
    end)
end
local function serve(kind, model)
    if not model or not model.Parent or opening[model] then
        return
    end
    local owner = model:FindFirstChild("Owner")
    if not owner or owner.Value ~= SIM.player then
        count.wrong += 1
        return
    end
    local limit = limitOf(kind)
    local now = os.clock()
    if REACH and reachOf(model.Main) > REACH then
        count.far += 1
        if CONSUME then
            limit.last = now
        end
        return
    end
    if MODEL == "parallel" then
        open(kind, model)
    elseif MODEL == "cooldown" or MODEL == "reset" then
        if now - limit.last < GAP then
            count.dropped += 1
            if MODEL == "reset" then
                limit.last = now
            end
            return
        end
        limit.last = now
        open(kind, model)
    else
        table.insert(limit.line, { kind = kind, model = model })
        work(limit)
    end
end
SIM.invoke.RemoteProxy = function(button)
    local gift = typeof(button) == "Instance" and button:IsA("BindableEvent") and button.Name:sub(1, 13) == "ButtonRemote_" and button.Parent
    count.presses += 1
    local entry = gift and byModel[gift]
    if entry then
        entry.presses += 1
        entry.firstPress = entry.firstPress or os.clock()
        if not entry.near then
            count.farPresses += 1
        end
    elseif gift == another then
        count.wrong += 1
    end
    task.delay(UP, serve, "gift", gift)
end
SIM.invoke.ClientInteracted = function(box, action)
    count.boxPresses += 1
    if box == shopBox then
        count.wrong += 1
        return
    end
    if action == "Open box" then
        task.delay(UP, serve, "box", box)
    end
end

-- the settings it starts with, and the script
local http = game:GetService("HttpService")
FILESYS["ToTHub/lumber-tycoon.json"] = http:JSONEncode({
    ["opener.gifts"] = "Teal Gifts", ["opener.range"] = RANGE, ["opener.showrange"] = true, ["ui.autoupdate"] = false,
    ["opener.smart"] = SMART ~= false,
})
SIM.run(1)
local root = SIM.player.Character.HumanoidRootPart
root.CFrame = CFrame.new(0, 3, 0)
SIM.run(1)
local source = SIM.http["https://raw.githubusercontent.com/totemoflol/ToT-Nexus/" .. BUILD .. "/Games/LT2/Main.lua"]
assert(source, "no build " .. BUILD)
local chunk = assert(loadstring(source, "=LT2"))
task.spawn(chunk)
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
local name = ("%s %s gap %.2f%s%s%s"):format(BUILD == "main" and hub.Version or BUILD, MODEL, GAP, SHARED and " shared" or "",
    REACH and (" reach " .. REACH .. (CONSUME and " (counts)" or "")) or "", WHITE and " white" or "")
SIM.run(2)
SIM.check("nothing is pressed while it is off", count.presses == 0 and count.boxPresses == 0)

local function rings()
    local folder = (gethui()):FindFirstChild("ToTLumberRange")
    local found, marks = 0, 0
    for _, child in ipairs(folder and folder:GetChildren() or {}) do
        if child.ClassName == "CylinderHandleAdornment" then
            found += 1
        elseif child.ClassName == "BillboardGui" and child.Enabled then
            marks += 1
        end
    end
    return found, marks
end
if BUILD == "main" then
    local circle, marks = rings()
    SIM.check("the circle is drawn (6 parts)", circle == 6)
    SIM.check("every gift in the circle has a marker", marks == GIFTS + (RANGE >= 14 and FAR or 0))
end

-- go
local near = 0
for _, entry in ipairs(gifts) do
    near += entry.near and 1 or 0
end
local started = os.clock()
hub.Config.set("opener.enabled", true)
if WHITE then
    SIM.run(WHITE, 1 / 60)
    SIM.check("nothing is pressed before the button is there", count.presses == 0)
    local came = os.clock()
    for _, entry in ipairs(gifts) do
        giveButton(entry.model)
    end
    started = came
    SIM.run(0.05, 1 / 60)
    local quick = 0
    for _, entry in ipairs(gifts) do
        if entry.near and entry.firstPress and entry.firstPress - came < 0.04 then
            quick += 1
        end
    end
    SIM.print(("%d of %d gifts pressed within the frame their button came"):format(quick, near))
    if BUILD == "main" then
        SIM.check("the gifts are pressed the moment the button comes", quick >= math.min(near, 100))
    end
end
local function done()
    local balls = 0
    for _, entry in ipairs(gifts) do
        if entry.near and entry.ballAt then
            balls += 1
        end
    end
    return balls
end
if FEED then
    local feeding = #gifts
    task.spawn(function()
        for index = 1, 30 do
            task.wait(FEED)
            local angle = index * 2.4
            addGift(Vector3.new(math.cos(angle) * (3 + index % 4), 0.75 + index % 3, math.sin(angle) * (3 + index % 4)), true)
        end
        feeding = nil
    end)
    near += 30
    SIM.runUntil(function()
        return feeding == nil
    end, LIMIT, 1 / 60)
end
SIM.runUntil(function()
    return done() >= near
end, LIMIT, 1 / 60)
local took = os.clock() - started
local balls = done()
local firstGift, lastBall = math.huge, 0
for _, entry in ipairs(gifts) do
    if entry.near and entry.giftAt then
        firstGift = math.min(firstGift, entry.giftAt - started)
    end
    if entry.near and entry.ballAt then
        lastBall = math.max(lastBall, entry.ballAt - started)
    end
end
SIM.print(("RESULT %s: %d of %d balls in %.1f s (%.2f s a gift), presses %d gifts + %d boxes, the server took %d gifts and %d boxes, dropped %d, too far %d (presses on far gifts %d), wrong %d"):format(
    name, balls, near, balls >= near and lastBall or took, (balls >= near and lastBall or took) / math.max(balls, 1), count.presses, count.boxPresses,
    count.taken, count.boxesTaken, count.dropped, count.far, count.farPresses, count.wrong))
for _, entry in ipairs(LOGS) do
    if entry.text:find("Gift Opener", 1, true) and entry.t >= started then
        SIM.print(("  %6.1f %s"):format(entry.t - started, entry.text:sub(1, 220)))
    end
end
if BUILD == "main" then
    SIM.check("every gift in reach became a ball", balls >= near)
    SIM.check("no other player's gift and no shop box was pressed", count.wrong == 0)
    if MODEL == "parallel" and not REACH then
        SIM.check("all at once when the server takes all at once (under 2 s)", lastBall < 2)
    end
    if MODEL ~= "parallel" and SMART ~= false then
        local each = GAP * (SHARED and 2 or 1)
        SIM.check(("close to the server's pace (%.2f s a gift at most for %.2f)"):format(each * 1.8 + 0.3, each), lastBall / near <= each * 1.8 + 0.3)
    end
    if REACH and FAR > 0 and not CONSUME then
        SIM.check("gifts out of reach do not hold up those in reach", lastBall / near <= GAP * (SHARED and 2 or 1) * 1.8 + 0.3)
    end
    local stats = hub.Opener.stats
    SIM.check("the counts are right", stats.giftsOpened >= near and stats.boxesOpened >= near)
    hub.Config.set("opener.enabled", false)
    SIM.run(1)
    local before = count.presses + count.boxPresses
    SIM.run(3)
    SIM.check("switching off stops the presses", count.presses + count.boxPresses == before)
    -- a friend's gift: only with the switch, and only when the game says yes
    local friend, record = SIM.newInst("Player")
    record.p.Name = "Friend"
    friend.Parent = game:GetService("Players")
    another.Owner.Value = friend
    byModel[another] = { model = another, near = true, presses = 0 }
    local reply = false
    SIM.module(interaction, "InteractionPermission", { UserCanInteract = function(_, player, model, kind)
        task.wait(0.05)
        return player == SIM.player and model.Owner.Value == friend and (kind == "Interact" or kind == "Grab" or kind == "Destroy") and reply
    end })
    local oldInvoke = SIM.invoke.RemoteProxy
    local pressed = 0
    SIM.invoke.RemoteProxy = function(button)
        pressed += 1
        if button.Parent == another then
            another:Destroy()
        else
            oldInvoke(button)
        end
    end
    hub.Config.set("opener.gifts", "Dice Gifts")
    another.ItemName.Value = "2026CGift_Dice"
    local teal = item("2020CGift_Teal", Vector3.new(4, 0.75, 4), { ItemName = "2020CGift_Teal", Type = "Gift" }) -- not chosen: stays
    giveButton(teal)
    teal.Parent = models
    hub.Config.set("opener.enabled", true)
    SIM.run(4)
    local switchedOff = pressed
    hub.Config.set("opener.shared", true)
    SIM.run(4)
    local refused = pressed
    reply = true
    SIM.run(5)
    SIM.check(("a friend's gift: %d presses without the switch, %d without the permission, then opened"):format(switchedOff, refused), switchedOff == 0 and refused == 0 and another.Parent == nil)
    SIM.check("Dice Gifts leaves an own teal gift alone", teal.Parent == models)
    hub.Config.set("opener.enabled", false)

    -- Delete Plain Dice
    models:ClearAllChildren()
    workspace.FallenPartsDestroyHeight = -400
    local function die(owner, position, state, kind)
        local model = item(kind or "D12", position, { ItemName = kind or "D12", Type = "Loose Item" })
        local settings = mk("Configuration", { Name = "Settings" }, model)
        if state then
            mk("StringValue", { Name = "State", Value = state }, settings)
        end
        model.Main.Anchored = false
        model.Owner.Value = owner
        model.Parent = models
        return model
    end
    local PLAIN, GOLD = '{"hue":"Teal","gold":false}', '{"hue":"Gold","gold":true}'
    local stranger = SIM.newInst("Player")
    stranger.Parent = game:GetService("Players")
    local here = SIM.player.Character.HumanoidRootPart.Position
    local function at(x, z)
        return Vector3.new(here.X + x, 0.75, here.Z + z)
    end
    local plain, theirs = die(SIM.player, at(4, 0), PLAIN), die(friend, at(-4, 0), PLAIN)
    local keep = {
        golden = die(SIM.player, at(0, 4), GOLD), ["a friend's golden"] = die(friend, at(0, -4), GOLD), silent = die(SIM.player, at(4, 4), nil),
        broken = die(SIM.player, at(-4, 4), "{gold"), ["a stranger's"] = die(stranger, at(4, -4), PLAIN), ["far away"] = die(SIM.player, at(60, 0), PLAIN),
        ["another item"] = die(SIM.player, at(-4, -4), PLAIN, "TealBall"),
    }
    local late = die(SIM.player, at(6, 0), PLAIN) -- says golden a moment later
    local granted = {}
    SIM.invoke.ClientIsDragging = function(model)
        granted[model] = true
    end
    isnetworkowner = function(part)
        return granted[part.Parent] == true
    end
    getgenv().isnetworkowner = isnetworkowner
    SIM.run(2)
    SIM.check("dice stay while it is off", plain.Parent == models and next(granted) == nil)
    hub.Config.set("dice.deleteplain", true)
    task.delay(1, function()
        late.Settings.State.Value = GOLD
    end)
    SIM.run(9)
    local function thrown(model)
        return model.Parent == nil or model.Main.Position.Y < -100
    end
    SIM.check("plain dice go, a friend's too", thrown(plain) and thrown(theirs))
    for what, model in pairs(keep) do
        SIM.check("stays: " .. what, not thrown(model) and not granted[model])
    end
    SIM.check("stays: golden a moment after it came", not thrown(late) and not granted[late])
    SIM.check("golden ones counted: " .. hub.DiceCleaner.stats.golden, hub.DiceCleaner.stats.golden == 3)
    hub.Config.set("dice.deleteplain", false)
    local after = die(SIM.player, at(5, 1), PLAIN)
    SIM.run(4)
    SIM.check("off again: dice stay", not thrown(after))

    -- Ignore Range: two piles far away; with REACH the server takes nothing from afar and its delete button does nothing for dice
    models:ClearAllChildren()
    table.clear(granted)
    local human = SIM.player.Character.HumanoidRootPart
    local start = human.Position
    local old = die(SIM.player, Vector3.new(90, 0.75, 0), PLAIN) -- lay there before
    local other = item("2020CGift_Teal", Vector3.new(66, 0.75, 0), { ItemName = "2020CGift_Teal", Type = "Gift" })
    giveButton(other)
    other.Parent = models
    local pile, made, goldens, far = {}, {}, 0, 0
    for number = 1, 40 do
        local base = number <= 20 and Vector3.new(60, 0.75, 0) or Vector3.new(-80, 0.75, 70)
        local gift = item("2026CGift_Dice", base + Vector3.new(number % 5 * 2, 0, (number % 20) // 5 * 2), { ItemName = "2026CGift_Dice", Type = "Gift" })
        giveButton(gift)
        gift.Owner.Value = number % 2 == 0 and friend or SIM.player
        gift.Parent = models
        pile[number] = gift
    end
    local function takes(model)
        if REACH and reachOf(model.Main) > REACH then
            far += 1
            return false
        end
        return true
    end
    SIM.invoke.RemoteProxy = function(press)
        local gift = press.Parent
        task.delay(0.1, function()
            if gift.Parent and takes(gift) then
                local box = item("Box", gift.Main.Position, { PurchasedBoxItemName = "D12", Type = "Loose Item" })
                box.Owner.Value = gift.Owner.Value
                gift:Destroy()
                box.Parent = models
            end
        end)
    end
    SIM.invoke.ClientInteracted = function(box)
        task.delay(0.1, function()
            if box.Parent and takes(box) then
                local place, who = box.Main.Position, box.Owner.Value
                table.insert(made, die(who, place, #made % 10 == 0 and GOLD or PLAIN))
                goldens += #made % 10 == 1 and 1 or 0
                box:Destroy() -- after the die is there
            end
        end)
    end
    local buttons = 0
    mk("RemoteEvent", { Name = "DestroyStructure" }, interaction)
    SIM.invoke.DestroyStructure = function(model)
        buttons += 1
        if not REACH or (BUTTON == "near" and reachOf(model.Main) <= 15) then
            task.delay(0.1, model.Destroy, model)
        end
    end
    hub.Config.set("opener.gifts", "Dice Gifts")
    hub.Config.set("dice.deleteplain", true)
    hub.Config.set("opener.enabled", true)
    SIM.run(3)
    SIM.check("far piles are left alone without Ignore Range", #made == 0)
    hub.Config.set("opener.everywhere", true)
    local began = os.clock()
    local function finished()
        local left = 0
        for _, model in ipairs(made) do
            left += model.Parent and model.Main.Position.Y > -100 and 1 or 0
        end
        return #made == 40 and left == goldens
    end
    local lowest = math.huge
    SIM.runUntil(function()
        lowest = math.min(lowest, human.Position.Y)
        return finished()
    end, 90)
    SIM.print(("Ignore Range: %d dice, %d golden, %.0f s, %d presses too far, %d delete buttons"):format(#made, goldens, os.clock() - began, far, buttons))
    SIM.check("every dice gift is opened and every plain die is gone, the golden ones stay", finished())
    SIM.check("the die that lay there and the teal gift stay", old.Parent == models and old.Main.Position.Y > -10 and other.Parent == models)
    SIM.run(5)
    for _ = 1, 40 do
        SIM.run(0.1)
        lowest = math.min(lowest, human.Position.Y)
    end
    SIM.check(("the character never follows a die under the map (lowest %.0f)"):format(lowest), lowest > -5)
    SIM.check(("back where it started (%.0f studs off)"):format((human.Position - start).Magnitude), (human.Position - start).Magnitude < 8)
    hub.Config.set("opener.everywhere", false)
    -- the circle only: a die that came out of a gift and rolled off is fetched all the same, one that lay there is not
    models:ClearAllChildren()
    table.clear(made)
    local close = item("2026CGift_Dice", human.Position + Vector3.new(4, -2, 0), { ItemName = "2026CGift_Dice", Type = "Gift" })
    giveButton(close)
    close.Parent = models
    table.insert(made, false) -- (the next one is plain)
    SIM.runUntil(function()
        return #made == 2
    end, 10)
    local rolled = made[2]
    SIM.run(0.5)
    rolled.Main.CFrame = CFrame.new(human.Position + Vector3.new(70, -2, 0))
    local lying = die(SIM.player, human.Position + Vector3.new(75, -2, 0), PLAIN)
    start = human.Position
    SIM.run(9)
    SIM.check("out of the circle: the one from the gift is fetched, the other stays", thrown(rolled) and not thrown(lying))
    SIM.check("the character is back", (human.Position - start).Magnitude < 8)
    hub.Config.set("opener.enabled", false)
    hub.Stop()
    SIM.run(1)
    SIM.check("closing leaves no window and no circle", not SIM.guis():find("ToTLumber") and select(1, rings()) == 0)
end
if #ERRORS > 0 or SIM.logged("[Error]") then
    SIM.printLogs(1, 40)
end
SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
SIM.report()
