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
    - Smart Pacing (`opener.smart`, Features/OpenPace.lua) finds out how the server takes the presses (all at once, a queue, one at
      a time dropping the rest, or a wait that every press restarts) and presses the way that server is fastest with; off =
      everything again every REPEAT_AFTER seconds. Checked offline against all four (Research/BSS/tools/sim, test `lumber`).
    What the server takes is measured either way (stats giftRate, boxRate, giftMode, boxMode) and written to the log every
    REPORT_EVERY seconds while it runs.
    All sends share one budget of `opener.persecond` a second, spent frame by frame, so a pile of hundreds never floods the
    connection.

        Opener.setEnabled(on)    Opener.unload()    Opener.preview()
        Opener.stats    Opener.inRange -> { gifts, boxes }    Opener.pressedAt[model] -> os.clock() of the last send
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Gifts = require("Game/Gifts")
local Logger = require("Core/Logger")
local OpenPace = require("Features/OpenPace")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SCAN_EVERY = 0.1 -- s between looks round the character
local REPEAT_AFTER = 0.15 -- s before a gift or box that is still there is pressed again
local BOX_NEAR = 3 -- studs: a box this near a gift that was opened came out of it
local REMEMBER = 60 -- s an opened gift's spot is kept for its box
local BURST = 0.5 -- s of the budget that may go out at once (when many gifts open together)
local LATE = { 0.03, 0.1, 0.3, 1 } -- s: looks again at a new model whose values or parts had not arrived yet
local SET_ASIDE = 3 -- s a gift or box whose paced press was not taken waits while the others go first
local REPORT_EVERY = 10 -- s between log lines while it runs

local Opener = {
    stats = {
        sent = 0, giftsOpened = 0, boxesOpened = 0, ready = 0, waiting = 0, boxes = 0, perSecond = 0,
        giftRate = 0, boxRate = 0, giftPace = nil, boxPace = nil, -- what the server takes (a second), its learned pace (s)
        reachable = 0, -- openable gifts within the game's own reach
    },
    inRange = { gifts = {}, boxes = {} },
    pressedAt = setmetatable({}, { __mode = "k" }),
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
local paces = { gift = OpenPace.new("gifts"), box = OpenPace.new("boxes") }
local pending = {} -- model -> { kind, at }: paced presses not answered yet
local setAside = setmetatable({}, { __mode = "k" }) -- model -> until
local report = { at = 0, sent = 0, gifts = 0, boxes = 0 }

-- A new item may be pressed the moment it is there (not while the presses are spaced out).
local function instant(kind)
    return not Config.get("opener.smart") or paces[kind]:mode() ~= "spaced"
end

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

local function inDomain(part)
    local here = root()
    if not here then
        return false
    end
    local distance = Gifts.flatDistance(here.Position, part.Position)
    return distance ~= nil and distance <= Config.get("opener.range")
end

-- What the server took --------------------------------------------------------------------------------------------------

local function waitingCount(kind, except)
    local count = 0
    if kind == "gift" then
        for gift, entry in pairs(watched) do
            if gift ~= except and entry.pressed and gift.Parent then
                count += 1
            end
        end
    else
        for box in pairs(boxTries) do
            if box ~= except and box.Parent then
                count += 1
            end
        end
    end
    return count
end

local function taken(kind, model)
    local now = os.clock()
    local press = pending[model]
    pending[model] = nil
    local at = kind == "gift" and Opener.pressedAt[model] or boxTries[model]
    if at and now - at < OpenPace.CONFIRM * 2 then
        paces[kind]:answered(now - at) -- from the last press to gone
    end
    local line = paces[kind]:accepted(now, waitingCount(kind, model), press ~= nil and now - press.at <= paces[kind]:confirm())
    if line then
        Logger.info("Gift Opener: " .. line .. (Config.get("opener.smart") and "" or " (Smart Pacing is off, so everything is still sent at once)"))
    end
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
        box.AncestryChanged:Connect(function(_, parent)
            if parent == nil and boxTries[box] then
                Opener.stats.boxesOpened += 1
                taken("box", box)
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
        if interacted and tokens >= 1 and instant("box") then
            openBox(interacted, box, os.clock())
            paces.box:sent(os.clock())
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
        local proxy = running and tokens >= 1 and instant("gift") and Gifts.remote("RemoteProxy")
        if proxy then
            entry.lastTry = os.clock()
            entry.firstPress = entry.firstPress or entry.lastTry
            entry.pressed = true
            send(proxy, gift, child)
            paces.gift:sent(entry.lastTry)
        end
    end)
    entry.gone = gift.AncestryChanged:Connect(function(_, parent)
        if parent == nil then
            if entry.pressed then
                Opener.stats.giftsOpened += 1
                table.insert(openedSpots, { position = part.Position, at = os.clock(), pressed = entry.firstPress or os.clock() })
                taken("gift", gift)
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
    for model, part in pairs(index) do
        if not model.Parent or not part.Parent then
            index[model] = nil
        else
            local distance = Gifts.flatDistance(position, part.Position)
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
    for gift in pairs(watched) do
        if not keep[gift] then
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
    stats.giftRate, stats.boxRate = paces.gift:rate(now), paces.box:rate(now)
    stats.giftPace, stats.boxPace = paces.gift:interval(), paces.box:interval()
    stats.giftMode, stats.boxMode = paces.gift:mode(), paces.box:mode()
    if running then
        for kind, pace in pairs(paces) do
            local line = pace:update(now, waitingCount(kind))
            if line then
                Logger.info("Gift Opener: " .. line .. (Config.get("opener.smart") and "" or " (Smart Pacing is off: all are still pressed together)"))
            end
        end
    end
    if running and now - report.at >= REPORT_EVERY then
        local sent = stats.sent - report.sent
        if sent > 0 then
            local function pace(kind)
                local mode, every = paces[kind]:mode(), paces[kind]:interval()
                return mode .. (every and (" every %.2f s"):format(every) or "") .. (Config.get("opener.smart") and "" or ", not used")
            end
            Logger.info(("Gift Opener: %d presses in %d s, the game took %d gifts and %d boxes (gifts %s, boxes %s)"):format(
                sent, math.floor(now - report.at + 0.5), stats.giftsOpened - report.gifts, stats.boxesOpened - report.boxes, pace("gift"), pace("box")))
        end
        report.at, report.sent, report.gifts, report.boxes = now, stats.sent, stats.giftsOpened, stats.boxesOpened
    end
end

-- The sender ---------------------------------------------------------------------------------------------------------

-- A spaced press not answered in time: the item waits a moment, the presses are spaced out more.
local function checkPending(now)
    for model, press in pairs(pending) do
        if now - press.at > paces[press.kind]:confirm() then
            pending[model] = nil
            if model.Parent then
                paces[press.kind]:missed(now)
                setAside[model] = now + SET_ASIDE -- maybe out of the server's reach: the others go first
            end
        end
    end
end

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

local function press(kind, model, now, remote, spaced)
    if kind == "gift" then
        local entry = watched[model]
        entry.lastTry = now
        entry.firstPress = entry.firstPress or now
        entry.pressed = true
        send(remote, model, entry.button)
    else
        openBox(remote, model, now)
    end
    if spaced then
        pending[model] = { kind = kind, at = now }
    end
    paces[kind]:sent(now)
end

-- The presses of one kind this frame, the way the server wants them (Features/OpenPace.lua). The list has the items within the
-- game's reach first; the rest of the circle is only pressed when none within it is left.
local function sendKind(kind, list, now, remote)
    if not remote or not list[1] then
        return
    end
    local pace = paces[kind]
    local mode = Config.get("opener.smart") and pace:mode() or "parallel"
    local near = list[1].reach
    if mode == "stream" or mode == "spaced" then
        if tokens < 1 or not pace:due(now) then
            return
        end
        local best, bestTry = nil, math.huge
        for _, item in ipairs(list) do
            if near and not item.reach then
                break
            end
            local model = item.model
            if model.Parent and not pending[model] and (setAside[model] or 0) <= now then
                local try = lastTryOf(kind, model)
                if try and try < bestTry then
                    best, bestTry = item, try
                end
            end
        end
        if best then
            press(kind, best.model, now, remote, mode == "spaced")
        end
        return
    end
    -- probe, all at once, queue: every item not pressed yet now; repeats as the mode allows
    local again = mode == "parallel" and REPEAT_AFTER or (mode == "queue" and pace:repeatAfter(now)) or nil
    for pass = 1, again and 2 or 1 do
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
            if try and ((pass == 1 and fresh) or (pass == 2 and not fresh and now - try >= again)) then
                press(kind, model, now, remote, false)
            end
        end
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
    checkPending(now)
    if tokens < 1 then
        return
    end
    sendKind("box", Opener.inRange.boxes, now, Config.get("opener.boxes") and Gifts.remote("ClientInteracted"))
    sendKind("gift", Opener.inRange.gifts, now, Gifts.remote("RemoteProxy"))
end

function Opener.setEnabled(on)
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
        table.clear(pending)
        Opener.stats.perSecond = 0
        return
    end
    if not Gifts.remote("RemoteProxy") then
        Logger.warn("Gift Opener: ReplicatedStorage.Interaction.RemoteProxy is not there")
    end
    tokens = math.max(Config.get("opener.persecond") * BURST, 1) -- ready for a burst at once
    report.at, report.sent, report.gifts, report.boxes = os.clock(), Opener.stats.sent, Opener.stats.giftsOpened, Opener.stats.boxesOpened
    scan()
    TaskManager:Loop("opener.scan", SCAN_EVERY, scan)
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
