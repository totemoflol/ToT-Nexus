--[[
    Features/Opener.lua
    Gift Opener: opens the local player's gifts inside the domain (a circle of `opener.range` studs round the character, see
    Game/Gifts.lua near), as fast as the game takes it, and then the box each one turns into, so the ball (the gift's contents)
    comes out. How the game opens them: Game/Gifts.lua.

    Speed:
    - The gifts and boxes of workspace.PlayerModels are kept in an index (ChildAdded / ChildRemoved), so a look round the
      character every SCAN_EVERY seconds only goes over those, not over every item of the server.
    - A gift can only be pressed once the game has given it its button (ButtonRemote_*): the 2026 white gifts had none on
      2026-12-24. Every gift in the domain is watched for that button and pressed in the moment it arrives on this client.
    - The box a gift turns into is opened in the moment it arrives (PlayerModels.ChildAdded), not at the next look.
    - First presses go before repeats: a gift or box that was never pressed is sent first, then the ones still there after
      REPEAT_AFTER seconds are sent again.
    - The game's own reach goes first (Gifts.inReach: 9 studs from the head, as its interaction script allows): only the gifts and
      boxes within it are pressed while any of them is left, nearest first; the rest of the circle after. A press the server
      turns down for distance may still use up its turn.
    - The server opens one gift and one box every 0.5 s, each on a timer of its own, and drops every press that comes in between
      (live, 2026-12-26: 0.50 s was the shortest of 34 gaps). Smart Pacing (`opener.smart`) keeps a press always on the way: one
      gift and one box every STREAM seconds, the one pressed longest ago first. Off = everything again every REPEAT_AFTER
      seconds, all in the same frame, so the timer runs out up to that long before the next press.
      Do not guess at the server's ways again: until 2.0.109 it took "one opened after another" for a line that keeps every
      press, pressed each gift once and waited for presses that were long lost (3 to 14 gifts in 10 s instead of 17).
    What the server takes is written to the log every REPORT_EVERY seconds while it runs.
    All sends share one budget of `opener.persecond` a second, spent frame by frame, so a pile of hundreds never floods the
    connection.

    Ignore Range (`opener.everywhere`): every chosen gift on the map, nearest first. Only the FOCUS_MAX nearest are looked at each time, so thousands
    of gifts cost no more than a pile. Whether the server takes presses from afar is not known: when none is taken for FAR_TRY seconds the
    character is put onto the pile instead, from spot to spot, and back at the end (never out of a vehicle).

        Opener.setEnabled(on)    Opener.unload()    Opener.preview()
        Opener.stats    Opener.inRange -> { gifts, boxes }    Opener.pressedAt[model] -> os.clock() of the last send
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Gifts = require("Game/Gifts")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SCAN_EVERY = 0.1 -- s between looks round the character
local STREAM = 0.02 -- s between two single presses of a kind (Smart Pacing)
local REPEAT_AFTER = 0.15 -- s before a gift or box that is still there is pressed again
local BOX_NEAR = 3 -- studs: a box this near a gift that was opened came out of it
local REMEMBER = 60 -- s an opened gift's spot is kept for its box
local BURST = 0.5 -- s of the budget that may go out at once (when many gifts open together)
local LATE = { 0.03, 0.1, 0.3, 1 } -- s: looks again at a new model whose values or parts had not arrived yet
local FOCUS_EVERY = 0.5 -- s between looks through all gifts of the map
local FOCUS_MAX = 150 -- Ignore Range: gifts looked at together
local MARGIN = 15 -- studs beyond the circle that are looked at as well (the character walks)
local FAR_TRY = 4 -- s without a gift taken from afar: go there
local REST = 0.8 -- s after the last thing opened before going on: its box, and what comes out
local STUCK = 8 -- s at one spot with nothing taken: its gifts are left for SKIP seconds
local SKIP = 90
local HOLD_MAX = 15 -- s to wait at most for Opener.Hold
local REPORT_EVERY = 10 -- s between log lines while it runs

local Opener = {
    FOCUS_MAX = FOCUS_MAX,
    stats = {
        sent = 0, giftsOpened = 0, boxesOpened = 0, ready = 0, waiting = 0, boxes = 0, perSecond = 0,
        left = 0, -- Ignore Range: gifts and boxes still to open, FOCUS_MAX at most
        reachable = 0, -- openable gifts within the game's own reach
    },
    inRange = { gifts = {}, boxes = {} },
    pressedAt = setmetatable({}, { __mode = "k" }),
    Hold = nil, -- function() -> true while the character is needed where it stands (Features/DiceCleaner.lua)
}

local running = false
local sender = nil
local index = {} -- model -> part: every gift and loose box in PlayerModels (any owner)
local arrived = setmetatable({}, { __mode = "k" }) -- model -> os.clock() it came into PlayerModels (0: it was there before)
local indexConnections = nil
local watched = {} -- gift -> { connection, gone, lastTry, pressed }
local boxTries = {} -- box -> last open time
local openedSpots = {} -- { position, at }
local tokens = 0
local sentWindow = {} -- send times of the last second
local lookedAt = setmetatable({}, { __mode = "k" }) -- gift -> { button, at } for gifts not watched (opener off)
local nextPress = { gift = 0, box = 0 } -- os.clock() of the stream's next press
local focus, focusAt, focusWas = {}, -math.huge, nil -- the gifts and boxes looked at now
local far = nil -- nil: not known, true: the server takes presses from afar, false: it does not
local farSince = nil -- first press from afar
local lastOpened, arrivedAt, home = 0, 0, nil -- going from spot to spot
local skipped = setmetatable({}, { __mode = "k" }) -- model -> until
local boxSpots = {} -- where a box was opened: { position, at }
local report = { at = 0, sent = 0, gifts = 0, boxes = 0 }

local function wantedNames()
    local names = Gifts.CHOICES[Config.get("opener.gifts")]
    if names == false then
        return nil -- All Gifts
    end
    return names or Gifts.CHOICES["White Gifts"]
end

local function root()
    local character = Players.LocalPlayer.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function head()
    local character = Players.LocalPlayer.Character
    return character and character:FindFirstChild("Head")
end

-- Within the game's reach first, then nearest first.
local function byReach(a, b)
    if a.reach ~= b.reach then
        return a.reach
    end
    return a.distance < b.distance
end

local function send(remote, model, ...)
    local ok = pcall(remote.FireServer, remote, ...)
    if ok then
        tokens -= 1
        Opener.stats.sent += 1
        Opener.pressedAt[model] = os.clock()
        table.insert(sentWindow, os.clock())
    end
    return ok
end

local function everywhere()
    return running and Config.get("opener.everywhere")
end

local function inDomain(part)
    if everywhere() then
        return true
    end
    local here = root()
    if not here then
        return false
    end
    local distance = Gifts.flatDistance(here.Position, part.Position)
    return distance ~= nil and distance <= Config.get("opener.range")
end

-- Boxes ------------------------------------------------------------------------------------------------------------------

-- A box that came after a gift right beside it was pressed: what that gift turned into. A box that lay there before (bought in a
-- shop, say) never counts, however near.
local function nearOpened(box, part)
    local came = arrived[box] or 0
    for _, spot in ipairs(openedSpots) do
        if came >= spot.pressed - 0.05 and (spot.position - part.Position).Magnitude <= BOX_NEAR then
            return true
        end
    end
    return false
end

-- Only boxes from gifts are opened, never a box bought in a shop: its contents are a ball, or it came where a gift was opened.
local function fromOpenedGift(box, part)
    local name = box:FindFirstChild("PurchasedBoxItemName")
    if name and tostring(name.Value):find("Ball$") then
        return true
    end
    return nearOpened(box, part)
end

local function openBox(interacted, box, now)
    if boxTries[box] == nil then
        local part = index[box]
        box.AncestryChanged:Connect(function(_, parent)
            if parent == nil and boxTries[box] then
                Opener.stats.boxesOpened += 1
                lastOpened = os.clock()
                if part then
                    table.insert(boxSpots, { position = part.Position, at = lastOpened })
                    if #boxSpots > 200 then
                        table.remove(boxSpots, 1)
                    end
                end
                boxTries[box] = nil
            end
        end)
    end
    boxTries[box] = now
    send(interacted, box, box, "Open box")
end

-- A box that just came into PlayerModels: opened at once when it is one of ours from a gift and inside the domain (or where a
-- gift was opened). Owner can come a moment after the model: looked at again for a few frames.
local function boxArrived(box, part)
    if not running or not Config.get("opener.boxes") then
        return
    end
    task.spawn(function()
        for _ = 1, 10 do
            if not running or not box.Parent then
                return
            end
            if Gifts.allowed(box) then
                break
            end
            task.wait()
        end
        if not running or not box.Parent or boxTries[box] or not Gifts.allowed(box) then
            return
        end
        if not fromOpenedGift(box, part) or not (inDomain(part) or nearOpened(box, part)) then
            return
        end
        local interacted = Gifts.remote("ClientInteracted")
        if interacted and tokens >= 1 then
            openBox(interacted, box, os.clock())
        end
    end)
end

-- The index ----------------------------------------------------------------------------------------------------------------

local function classify(model)
    if index[model] or not model.Parent or not model:IsA("Model") then
        return false
    end
    local gift, box = Gifts.isGift(model), Gifts.isLooseBox(model)
    if not gift and not box then
        return false
    end
    local part = Gifts.partOf(model)
    if not part then
        return false
    end
    index[model] = part
    table.insert(focus, model)
    if box then
        boxArrived(model, part)
    end
    return true
end

local function added(model)
    arrived[model] = os.clock()
    if classify(model) then
        return
    end
    task.spawn(function()
        for _, delay in ipairs(LATE) do
            task.wait(delay)
            if not indexConnections or not model.Parent or index[model] then
                return
            end
            if classify(model) then
                return
            end
        end
    end)
end

local function startIndex()
    if indexConnections then
        return true
    end
    local folder = Gifts.models()
    if not folder then
        return false
    end
    table.clear(index)
    indexConnections = {
        folder.ChildAdded:Connect(added),
        folder.ChildRemoved:Connect(function(model)
            index[model] = nil
        end),
    }
    for _, model in ipairs(folder:GetChildren()) do
        classify(model)
    end
    return true
end

local function stopIndex()
    if indexConnections then
        for _, connection in ipairs(indexConnections) do
            connection:Disconnect()
        end
        indexConnections = nil
    end
    table.clear(index)
    table.clear(focus)
    focusAt = -math.huge
end

-- Gifts ------------------------------------------------------------------------------------------------------------------

local function forget(gift)
    local entry = watched[gift]
    if entry then
        entry.connection:Disconnect()
        entry.gone:Disconnect()
        watched[gift] = nil
    end
end

local function watch(gift, part)
    if watched[gift] then
        return
    end
    local entry = { lastTry = 0, pressed = false, part = part, button = Gifts.button(gift) }
    -- the button arriving: pressed in the same moment, before the next frame (with budget left), else by the sender
    entry.connection = gift.ChildAdded:Connect(function(child)
        if child.Name:sub(1, 13) ~= "ButtonRemote_" or not child:IsA("BindableEvent") then
            return
        end
        entry.button = child
        entry.lastTry = 0
        entry.pressed = false
        local proxy = running and tokens >= 1 and Gifts.remote("RemoteProxy")
        if proxy then
            entry.lastTry = os.clock()
            entry.firstPress = entry.firstPress or entry.lastTry
            entry.pressed = true
            send(proxy, gift, child)
        end
    end)
    entry.gone = gift.AncestryChanged:Connect(function(_, parent)
        if parent == nil then
            if entry.pressed then
                Opener.stats.giftsOpened += 1
                lastOpened = os.clock()
                if entry.reach == false then
                    far = true
                end
                table.insert(openedSpots, { position = part.Position, at = os.clock(), pressed = entry.firstPress or os.clock() })
            end
            forget(gift)
        end
    end)
    watched[gift] = entry
end

-- A gift's button: kept up to date by its watch while the opener runs, else looked for at most every half second.
local function buttonOf(gift, now)
    local entry = watched[gift]
    if entry then
        if entry.button and entry.button.Parent ~= gift then
            entry.button = Gifts.button(gift)
        end
        return entry.button
    end
    local seen = lookedAt[gift]
    if not seen or now - seen.at > 0.5 or (seen.button and seen.button.Parent ~= gift) then
        seen = { button = Gifts.button(gift), at = now }
        lookedAt[gift] = seen
    end
    return seen.button
end

-- What is looked at now: the circle and a little more, or (Ignore Range) the nearest FOCUS_MAX that can be opened. Going through all of
-- the map's gifts takes a few ms, so not at every look.
local function refocus(position, now, wanted)
    local all = everywhere()
    if now - focusAt < (all and 2 * FOCUS_EVERY or FOCUS_EVERY) and focusWas == all then
        return
    end
    focusAt, focusWas = now, all
    local limit = Config.get("opener.range") + MARGIN
    local found = {}
    for model, part in pairs(index) do
        if not model.Parent or not part.Parent then
            index[model] = nil
        else
            local distance = (part.Position - position).Magnitude
            if all or distance <= limit then
                table.insert(found, { model = model, part = part, distance = distance })
            end
        end
    end
    table.clear(focus)
    if all then
        table.sort(found, function(a, b)
            return a.distance < b.distance
        end)
    end
    for _, item in ipairs(found) do
        if not all then
            table.insert(focus, item.model)
        elseif #focus >= FOCUS_MAX then
            break
        elseif (skipped[item.model] or 0) <= now and Gifts.allowed(item.model) then
            local name = item.model:FindFirstChild("ItemName")
            local gift = Gifts.isGift(item.model)
            if gift and (not wanted or (name and wanted[name.Value])) and Gifts.button(item.model) or not gift and nearOpened(item.model, item.part) then
                table.insert(focus, item.model)
            end
        end
    end
    Opener.stats.left = #focus
end

-- The look round the character ------------------------------------------------------------------------------------------

local function scan()
    local here = root()
    if not here or not startIndex() then
        Opener.inRange = { gifts = {}, boxes = {} }
        Opener.stats.ready, Opener.stats.waiting, Opener.stats.boxes = 0, 0, 0
        return
    end
    local position, range, wanted = here.Position, Config.get("opener.range"), wantedNames()
    local headPart = head()
    local headAt = headPart and headPart.Position or position + Vector3.new(0, 1.5, 0)
    local now = os.clock()
    for at = #openedSpots, 1, -1 do
        if now - openedSpots[at].at > REMEMBER then
            table.remove(openedSpots, at)
        end
    end
    local gifts, boxes, keep, ready = {}, {}, {}, 0
    refocus(position, now, wanted)
    local all, once = everywhere(), {}
    if all then
        range = math.huge
    end
    for _, model in ipairs(focus) do
        local part = index[model]
        if part and model.Parent and part.Parent and not once[model] then
            once[model] = true
            local distance = all and (part.Position - position).Magnitude or Gifts.flatDistance(position, part.Position)
            if distance and distance <= range and Gifts.allowed(model) then
                if Gifts.isGift(model) then
                    local item = model:FindFirstChild("ItemName")
                    if not wanted or (item and wanted[item.Value]) then
                        keep[model] = true
                        if running then
                            watch(model, part)
                        end
                        local entry = {
                            model = model, part = part, distance = distance, ready = buttonOf(model, now) ~= nil,
                            reach = Gifts.inReach(headAt, model, part),
                        }
                        table.insert(gifts, entry)
                        if watched[model] and not watched[model].pressed then
                            watched[model].reach = entry.reach
                        end
                        if entry.ready then
                            ready += 1
                        end
                    end
                elseif Gifts.isLooseBox(model) and fromOpenedGift(model, part) then
                    table.insert(boxes, { model = model, part = part, distance = distance, reach = Gifts.inReach(headAt, model, part) })
                end
            end
        end
    end
    for gift, entry in pairs(watched) do
        if not keep[gift] and not (all and entry.pressed and (skipped[gift] or 0) <= now) then
            forget(gift) -- out of the domain
        end
    end
    table.sort(gifts, byReach)
    table.sort(boxes, byReach)
    Opener.inRange = { gifts = gifts, boxes = boxes }
    local stats = Opener.stats
    stats.ready, stats.waiting, stats.boxes = ready, #gifts - ready, #boxes
    stats.reachable = 0
    for _, item in ipairs(gifts) do
        if item.reach and item.ready then
            stats.reachable += 1
        end
    end
    if running and now - report.at >= REPORT_EVERY then
        local sent = stats.sent - report.sent
        if sent > 0 then
            Logger.info(("Gift Opener: %d presses in %d s, the game took %d gifts and %d boxes (Smart Pacing %s)"):format(
                sent, math.floor(now - report.at + 0.5), stats.giftsOpened - report.gifts, stats.boxesOpened - report.boxes, Config.get("opener.smart") and "on" or "off"))
        end
        report.at, report.sent, report.gifts, report.boxes = now, stats.sent, stats.giftsOpened, stats.boxesOpened
    end
end

-- Ignore Range without presses from afar: from spot to spot ---------------------------------------------------------------

local function moveTo(frame)
    local character = Players.LocalPlayer.Character
    local here, human = root(), character and character:FindFirstChildOfClass("Humanoid")
    if not here or not human or human.Health <= 0 or human.SeatPart then
        return false
    end
    home = home or here.CFrame
    here.CFrame = frame
    here.AssemblyLinearVelocity = Vector3.zero
    arrivedAt, focusAt = os.clock(), -math.huge
    return true
end

local function goHome()
    local back = home
    if back and moveTo(back) then
        home = nil
    end
end

local function travel(now)
    if not everywhere() then
        goHome()
        return
    end
    if far ~= false and farSince and now - math.max(farSince, lastOpened) > FAR_TRY then
        far = false
        Logger.info("Gift Opener: nothing is opened from afar, going to the gifts")
        for gift in pairs(watched) do
            forget(gift)
        end
    end
    if far ~= false or now - math.max(lastOpened, arrivedAt) < REST then
        return
    end
    local target = nil
    for _, list in ipairs({ Opener.inRange.boxes, Opener.inRange.gifts }) do
        for _, item in ipairs(list) do
            if item.model.Parent and item.ready ~= false and (skipped[item.model] or 0) <= now then
                if item.reach then
                    if now - math.max(lastOpened, arrivedAt) < STUCK then
                        return -- still at work here
                    end
                    skipped[item.model] = now + SKIP
                elseif not target or item.distance < target.distance then
                    target = item
                end
            end
        end
    end
    if Opener.Hold and now - math.max(lastOpened, arrivedAt) < HOLD_MAX and Opener.Hold() then
        return
    end
    if target then
        moveTo(CFrame.new(target.part.Position + Vector3.new(0, target.part.Size.Y / 2 + 3, 0)))
    elseif Opener.stats.left == 0 then
        goHome()
    end
end

-- A thing that lies where a box was opened a moment ago came out of it.
function Opener.cameOut(position)
    for number = #boxSpots, 1, -1 do
        local spot = boxSpots[number]
        if os.clock() - spot.at > 4 then
            return false
        elseif (spot.position - position).Magnitude < 6 then
            return true
        end
    end
    return false
end

-- The sender ---------------------------------------------------------------------------------------------------------

-- When the item was pressed last (0: never), or nil when it cannot be pressed (a gift without its button).
local function lastTryOf(kind, model)
    if kind == "gift" then
        local entry = watched[model]
        local button = entry and entry.button
        if button and button.Parent == model then
            return entry.lastTry, not entry.pressed
        end
        return nil
    end
    local last = boxTries[model]
    return last or 0, last == nil
end

local function press(kind, model, now, remote)
    if kind == "gift" then
        local entry = watched[model]
        entry.lastTry = now
        entry.firstPress = entry.firstPress or now
        entry.pressed = true
        send(remote, model, entry.button)
    else
        openBox(remote, model, now)
    end
end

-- The presses of one kind this frame. The list has the items within the game's reach first; the rest of the circle is only pressed
-- when none within it is left.
local function sendKind(kind, list, now, remote)
    if not remote or not list[1] then
        return
    end
    local near = list[1].reach
    if not near and everywhere() then
        if far == false then
            return -- not from here: travel goes there
        end
        farSince = farSince or now
    end
    local smart = Config.get("opener.smart")
    if smart and now < nextPress[kind] then
        return
    end
    local best, bestTry = nil, math.huge
    for pass = 1, smart and 1 or 2 do -- all at once: those never pressed go first
        for _, item in ipairs(list) do
            if tokens < 1 then
                return
            end
            if near and not item.reach then
                break
            end
            local model = item.model
            local try, fresh = nil, false
            if model.Parent then
                try, fresh = lastTryOf(kind, model)
            end
            if try and smart then
                if try < bestTry then
                    best, bestTry = model, try
                end
            elseif try and ((pass == 1 and fresh) or (pass == 2 and not fresh and now - try >= REPEAT_AFTER)) then
                press(kind, model, now, remote)
            end
        end
    end
    if best then
        press(kind, best, now, remote)
        nextPress[kind] = math.max(nextPress[kind], now - STREAM) + STREAM -- a late frame does not push the turns back
    end
end

local function step(dt)
    local rate = math.max(Config.get("opener.persecond"), 1)
    tokens = math.min(tokens + rate * dt, math.max(rate * BURST, 1))
    local now = os.clock()
    while sentWindow[1] and now - sentWindow[1] > 1 do
        table.remove(sentWindow, 1)
    end
    Opener.stats.perSecond = #sentWindow
    if tokens < 1 then
        return
    end
    sendKind("box", Opener.inRange.boxes, now, Config.get("opener.boxes") and Gifts.remote("ClientInteracted"))
    sendKind("gift", Opener.inRange.gifts, now, Gifts.remote("RemoteProxy"))
end

function Opener.setEnabled(on)
    if not on then
        goHome()
    end
    running = on
    TaskManager:Cancel("opener.scan")
    if sender then
        sender:Disconnect()
        sender = nil
    end
    if not on then
        for gift in pairs(watched) do
            forget(gift)
        end
        Opener.stats.perSecond = 0
        return
    end
    if not Gifts.remote("RemoteProxy") then
        Logger.warn("Gift Opener: ReplicatedStorage.Interaction.RemoteProxy is not there")
    end
    tokens = math.max(Config.get("opener.persecond") * BURST, 1) -- ready for a burst at once
    report.at, report.sent, report.gifts, report.boxes = os.clock(), Opener.stats.sent, Opener.stats.giftsOpened, Opener.stats.boxesOpened
    far, farSince, lastOpened, arrivedAt, focusAt = nil, nil, 0, 0, -math.huge
    table.clear(skipped)
    scan()
    TaskManager:Loop("opener.scan", SCAN_EVERY, function()
        scan()
        travel(os.clock())
    end)
    sender = RunService.Heartbeat:Connect(function(dt)
        if not running then
            return
        end
        local ok, problem = pcall(step, dt)
        if not ok then
            Logger.error("Gift Opener: " .. tostring(problem))
        end
    end)
end

-- Gifts and boxes in the domain while the opener is off (for the range view).
function Opener.preview()
    if not running then
        scan()
    end
end

function Opener.unload()
    Opener.setEnabled(false)
    stopIndex()
    table.clear(boxTries)
    table.clear(openedSpots)
end

return Opener
