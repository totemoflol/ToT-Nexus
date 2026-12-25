--[[
    Features/Opener.lua
    Ball Opener: opens the local player's gifts within `opener.range` studs, as fast as the game takes it, and then the box each
    one turns into, so the ball (the gift's contents) comes out. How the game opens them: Game/Gifts.lua.

    A gift can only be pressed once the game has given it its button (ButtonRemote_*): the 2026 white gifts had none on
    2026-12-24. Every gift in range is watched for that button (ChildAdded) and pressed in the moment it arrives on this client
    (not a frame later), then again every PER_TARGET seconds until it is gone. All sends share one budget of `opener.rate` a second, spent frame by frame, so a burst
    of hundreds of gifts never floods the connection.

        Opener.setEnabled(on)    Opener.stats    Opener.inRange -> { gifts, boxes }
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Gifts = require("Game/Gifts")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local SCAN_EVERY = 0.25 -- s between looks for gifts in range
local PER_TARGET = 0.2 -- s between two presses of the same gift
local BOX_EVERY = 0.25 -- s between two opens of the same box
local BOX_NEAR = 3 -- studs: a box this near a gift that was opened came out of it
local REMEMBER = 60 -- s an opened gift's spot is kept for its box
local BURST = 0.5 -- s of the budget that may go out at once (when many gifts open together)

local Opener = {
    stats = { sent = 0, giftsOpened = 0, boxesOpened = 0, ready = 0, waiting = 0, boxes = 0, perSecond = 0 },
    inRange = { gifts = {}, boxes = {} },
}

local running = false
local sender = nil
local watched = {} -- gift -> { connection, gone, lastTry, pressed }
local boxTries = {} -- box -> last open time
local openedSpots = {} -- { position, at }
local tokens = 0
local sentWindow = {} -- send times of the last second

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

local function send(remote, ...)
    local ok = pcall(remote.FireServer, remote, ...)
    if ok then
        tokens -= 1
        Opener.stats.sent += 1
        table.insert(sentWindow, os.clock())
    end
    return ok
end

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
    local entry = { lastTry = 0, pressed = false, part = part }
    -- the button arriving: pressed in the same moment, before the next frame (with budget left), else by the sender
    entry.connection = gift.ChildAdded:Connect(function(child)
        if child.Name:sub(1, 13) ~= "ButtonRemote_" or not child:IsA("BindableEvent") then
            return
        end
        entry.lastTry = 0
        local proxy = running and tokens >= 1 and Gifts.remote("RemoteProxy")
        if proxy then
            entry.lastTry = os.clock()
            entry.pressed = true
            send(proxy, child)
        end
    end)
    entry.gone = gift.AncestryChanged:Connect(function(_, parent)
        if parent == nil then
            if entry.pressed then
                Opener.stats.giftsOpened += 1
                table.insert(openedSpots, { position = part.Position, at = os.clock() })
            end
            forget(gift)
        end
    end)
    watched[gift] = entry
end

local function fromOpenedGift(box, part)
    local name = box:FindFirstChild("PurchasedBoxItemName")
    if name and tostring(name.Value):find("Ball$") then
        return true -- the balls of the gifts
    end
    for _, spot in ipairs(openedSpots) do
        if (spot.position - part.Position).Magnitude <= BOX_NEAR then
            return true
        end
    end
    return false
end

local function scan()
    local here = root()
    if not here then
        Opener.inRange = { gifts = {}, boxes = {} }
        return
    end
    local gifts, boxes = Gifts.near(here.Position, Config.get("opener.range"), wantedNames())
    local now = os.clock()
    for index = #openedSpots, 1, -1 do
        if now - openedSpots[index].at > REMEMBER then
            table.remove(openedSpots, index)
        end
    end
    local keep, ready = {}, 0
    for _, item in ipairs(gifts) do
        keep[item.model] = true
        watch(item.model, item.part)
        item.ready = Gifts.button(item.model) ~= nil
        if item.ready then
            ready += 1
        end
    end
    for gift in pairs(watched) do
        if not keep[gift] then
            forget(gift) -- out of range
        end
    end
    local openable = {}
    for _, item in ipairs(boxes) do
        item.ours = fromOpenedGift(item.model, item.part)
        if item.ours then
            table.insert(openable, item)
        end
    end
    Opener.inRange = { gifts = gifts, boxes = openable }
    Opener.stats.ready, Opener.stats.waiting, Opener.stats.boxes = ready, #gifts - ready, #openable
end

local function step(dt)
    local rate = math.max(Config.get("opener.rate"), 1)
    tokens = math.min(tokens + rate * dt, math.max(rate * BURST, 1))
    local now = os.clock()
    while sentWindow[1] and now - sentWindow[1] > 1 do
        table.remove(sentWindow, 1)
    end
    Opener.stats.perSecond = #sentWindow
    if tokens < 1 then
        return
    end
    local proxy = Gifts.remote("RemoteProxy")
    if proxy then
        for _, item in ipairs(Opener.inRange.gifts) do
            if tokens < 1 then
                return
            end
            local entry = watched[item.model]
            local button = entry and item.model.Parent and Gifts.button(item.model)
            if button and now - entry.lastTry >= PER_TARGET then
                entry.lastTry = now
                entry.pressed = true
                send(proxy, button)
            end
        end
    end
    local interacted = Config.get("opener.boxes") and Gifts.remote("ClientInteracted")
    if interacted then
        for _, item in ipairs(Opener.inRange.boxes) do
            if tokens < 1 then
                return
            end
            local box = item.model
            if box.Parent and now - (boxTries[box] or 0) >= BOX_EVERY then
                if boxTries[box] == nil then
                    box.AncestryChanged:Connect(function(_, parent)
                        if parent == nil then
                            Opener.stats.boxesOpened += 1
                            boxTries[box] = nil
                        end
                    end)
                end
                boxTries[box] = now
                send(interacted, box, "Open box")
            end
        end
    end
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
        Opener.stats.perSecond = 0
        return
    end
    if not Gifts.remote("RemoteProxy") then
        Logger.warn("Ball Opener: ReplicatedStorage.Interaction.RemoteProxy is not there")
    end
    tokens = math.max(Config.get("opener.rate") * BURST, 1) -- ready for a burst at once
    TaskManager:Loop("opener.scan", SCAN_EVERY, scan)
    sender = RunService.Heartbeat:Connect(function(dt)
        if not running then
            return
        end
        local ok, problem = pcall(step, dt)
        if not ok then
            Logger.error("Ball Opener: " .. tostring(problem))
        end
    end)
end

-- Gifts and boxes in range while the opener is off (for the range view).
function Opener.preview()
    if not running then
        scan()
    end
end

return Opener
