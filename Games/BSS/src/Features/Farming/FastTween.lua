--[[
    Features/Farming/FastTween.lua
    Debug > Detected Features: Fast Shower Tween, Fast Coconut Tween, Fast
    Tween To Rares.

    While one is on, Autofarm flies (Atlas's fast tween: the same AlignPosition
    at 300 studs/s, Atlas handler 17) to what it covers instead of walking,
    stays until it has landed, then flies to the next. The things are found in
    the world, like the walking targets (Game/Tokens):
        showers, meteor showers   Particles "WarningDisk" under 10 wide, or purple
        coconuts, combo coconuts  Particles "WarningDisk" 20-40 wide
        rare tokens               Collectibles showing a picture from the Rares List

    Which next: a rare token first, then combo coconuts, then showers and
    meteors, then coconuts; among the same kind the smallest disk first, then
    the one landing soonest. A disk that would land before the flight ends is
    left out. When disks land is learned from how long they last (until two of
    a kind have been seen, every one counts as reachable).

    These are "detected" features: moving this fast can get the player kicked.
    All are off by default. If the game sends the character back from a flight,
    fast tweening pauses for two minutes (the targets are walked to meanwhile).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local TaskManager = require("Core/TaskManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Binder = require("Features/Binder")
local Runner = require("Features/Runner")
local FarmState = require("Features/Farming/FarmState")
local Fields = require("Game/Fields")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local Tokens = require("Game/Tokens")
local TokenKinds = require("Game/TokenKinds")

local FastTween = {}

local SPEED = 300 -- studs/s
local ARRIVE_SECONDS = 0.25 -- margin on top of the flight time (slow frames)
local HOLD_SECONDS = 4 -- longest wait for a disk to land on the player
local TOKEN_SECONDS = 0.5 -- a token is taken on touch
local DEFAULT_FALL = 3 -- seconds; only orders disks before their real fall time is known
local SAMPLES = 12 -- disk lifetimes kept per group
local STICKER = "Sticker" -- Rares List entry: tokens with a "Spots" part [Atlas]
local SENT_BACK_PAUSE = 120 -- seconds without fast flights after the game sent one back

local SWITCHES = {
    ["detected.fastshowertween"] = { "showers", "meteorshowers" },
    ["detected.fastcoconuttween"] = { "coconuts", "combococonuts" },
    ["detected.fastraretween"] = { "rares" },
}
local RANK = { rares = 1, combococonuts = 2, showers = 3, meteorshowers = 3, coconuts = 4 }
local LABELS = {
    rares = "a rare token",
    combococonuts = "a combo coconut",
    showers = "a falling star",
    meteorshowers = "a meteor",
    coconuts = "a coconut",
}

local born = Util.instanceMap() -- disk -> { at = os.clock(), size = studs }
local skipUntil = Util.instanceMap() -- disk / token -> os.clock()
local lifetimes = {} -- group -> seconds, newest last
local pausedUntil = 0

-- A disk that grows in or shrinks away is measured at its widest of the two sights of it.
local function widest(info, disk)
    return math.max(info.size, disk.Size.X)
end

-- Disks of one group fall for the same time.
local function groupOf(disk, size)
    if disk.BrickColor.Name == "Royal purple" then
        return "meteorshowers"
    elseif size < 10 then
        return "showers"
    elseif size > 20 and size < 40 then
        return "coconuts"
    end
    return nil
end

local function record(disk)
    if not born[disk] and disk.Name == "WarningDisk" and disk:IsA("BasePart") then
        born[disk] = { at = os.clock(), size = disk.Size.X }
    end
end

local function forget(disk)
    local info = born[disk]
    if not info then
        return
    end
    born[disk] = nil
    local group = groupOf(disk, widest(info, disk))
    local seconds = os.clock() - info.at
    if group and seconds > 0.3 and seconds < 15 then
        local list = lifetimes[group] or {}
        table.insert(list, seconds)
        if #list > SAMPLES then
            table.remove(list, 1)
        end
        lifetimes[group] = list
    end
end

-- Seconds a disk of `group` lasts (median of those seen), or nil before two were seen.
function FastTween.fallTime(group)
    local list = lifetimes[group]
    if not list or #list < 2 then
        return nil
    end
    local sorted = table.clone(list)
    table.sort(sorted)
    return sorted[math.ceil(#sorted / 2)]
end

local function switchedOn()
    for flag in pairs(SWITCHES) do
        if Config.get(flag) == true then
            return true
        end
    end
    return false
end

function FastTween.active()
    return os.clock() >= pausedUntil and switchedOn()
end

-- Target kinds (Game/Tokens names, plus "rares") flown to now.
function FastTween.kinds()
    local kinds = {}
    if os.clock() < pausedUntil then
        return kinds
    end
    for flag, list in pairs(SWITCHES) do
        if Config.get(flag) == true then
            for _, kind in ipairs(list) do
                kinds[kind] = true
            end
        end
    end
    return kinds
end

local rareSignature, rareIds, rareStickers = nil, nil, false

-- The Rares List as picture ids (and whether "Sticker" is chosen).
local function rares()
    local selected = Config.get("detected.rares")
    selected = type(selected) == "table" and selected or {}
    local chosen, names = {}, {}
    for name, on in pairs(selected) do
        if on == true then
            table.insert(names, name)
            if name ~= STICKER then
                chosen[name] = true
            end
        end
    end
    table.sort(names)
    local signature = table.concat(names, "|")
    if signature ~= rareSignature then
        rareSignature = signature
        rareIds = TokenKinds.resolve(chosen)
        rareStickers = selected[STICKER] == true
    end
    return rareIds, rareStickers
end

local function isRare(token, ids, stickers)
    if stickers and token:FindFirstChild("Spots") then
        return true
    end
    local decal = ids and token:FindFirstChild("FrontDecal")
    local id = decal and string.match(decal.Texture, "%d+")
    return id ~= nil and ids[id] == true
end

local function better(a, b)
    if a.rank ~= b.rank then
        return a.rank < b.rank
    end
    if math.abs(a.size - b.size) > 0.5 then
        return a.size < b.size
    end
    if math.abs(a.left - b.left) > 0.25 then
        return a.left < b.left
    end
    return a.distance < b.distance
end

-- The candidate to fly to, or nil. Each: { rank, size, left (seconds until it lands),
-- known (left comes from disks seen before), distance }.
function FastTween.choose(list, speed)
    local best = nil
    for _, candidate in ipairs(list) do
        local flight = candidate.distance / speed + ARRIVE_SECONDS
        -- a disk well past its time means the estimate is wrong: try it
        local reachable = not candidate.known or candidate.left < -0.5 or flight <= candidate.left
        if reachable and (not best or better(candidate, best)) then
            best = candidate
        end
    end
    return best
end

local function candidates(field, from)
    local now = os.clock()
    local list = {}
    local function add(part, kind, size, left, known)
        if (skipUntil[part] or 0) > now or not Fields.contains(field, part.Position, 2) then
            return
        end
        local dx, dz = part.Position.X - from.X, part.Position.Z - from.Z
        table.insert(list, {
            part = part,
            kind = kind,
            rank = RANK[kind],
            size = size,
            left = left,
            known = known,
            distance = math.sqrt(dx * dx + dz * dz),
        })
    end
    for kind in pairs(FastTween.kinds()) do
        if kind == "rares" then
            local ids, stickers = rares()
            if ids or stickers then
                for _, token in ipairs(Tokens.partsOfKind("tokens")) do
                    if isRare(token, ids, stickers) then
                        add(token, kind, 0, 0, false)
                    end
                end
            end
        else
            local group = kind == "combococonuts" and "coconuts" or kind
            local fall = FastTween.fallTime(group)
            for _, disk in ipairs(Tokens.partsOfKind(kind)) do
                record(disk) -- one already there when the switch went on
                local info = born[disk]
                if info then
                    add(disk, kind, widest(info, disk), (fall or DEFAULT_FALL) - (now - info.at), fall ~= nil)
                end
            end
        end
    end
    return list
end

-- What to fly to now in `field`, or nil.
function FastTween.find(field)
    if not FastTween.active() then
        return nil
    end
    local from = Player.position()
    if not from then
        return nil
    end
    return FastTween.choose(candidates(field, from), SPEED)
end

-- Flies to `candidate` and waits there until it has landed (a disk) or been taken (a token).
function FastTween.fly(candidate, shouldContinue)
    local part = candidate.part
    local token = candidate.kind == "rares"
    local function wanted()
        if not shouldContinue() then
            return false
        end
        if token then
            return Tokens.available(part, "tokens")
        end
        return part.Parent ~= nil
    end
    Runner.setStatus("Fast tween to " .. LABELS[candidate.kind])
    local goal = token and part.Position or part.Position + Vector3.new(0, 3, 0)
    local arrived, why = Movement.to(goal, {
        mode = "Tween",
        speed = SPEED,
        avoid = false, -- a short flight over the field
        direct = true,
        tolerance = 3,
        quiet = true,
        shouldContinue = wanted,
    })
    if arrived then
        local deadline = os.clock() + (token and TOKEN_SECONDS or HOLD_SECONDS)
        while wanted() and os.clock() < deadline do
            task.wait(0.05)
        end
    end
    if why == "sent back by the game" then
        pausedUntil = os.clock() + SENT_BACK_PAUSE
        Logger.warn("Fast Tween: the game sent the character back; walking for 2 minutes")
    end
    if shouldContinue() then
        -- landed, taken or out of reach: not again for a while
        skipUntil[part] = os.clock() + (token and 5 or 30)
    end
    return arrived
end

-- One fast tween in `field`. Returns true when it flew (the caller looks again).
function FastTween.step(field, shouldContinue)
    local candidate = FastTween.find(field)
    if not candidate then
        return false
    end
    FastTween.fly(candidate, shouldContinue)
    return true
end

-- The disk watcher (for the fall times) runs while any fast switch is on.
local function watch()
    local particles = workspace:FindFirstChild("Particles")
    if not particles then
        return false
    end
    for _, child in ipairs(particles:GetChildren()) do
        record(child)
    end
    TaskManager:Add("fasttween.added", particles.ChildAdded:Connect(record))
    TaskManager:Add("fasttween.removed", particles.ChildRemoved:Connect(forget))
    return true
end

local function unwatch()
    TaskManager:Cancel("fasttween.added")
    TaskManager:Cancel("fasttween.removed")
    table.clear(born)
end

-- Run Without Autofarm: with Autofarm off, the same flights in the field the player stands in.
local function alone()
    if Config.get("detected.alone") ~= true or FarmState.farming() or not FastTween.active() then
        return nil
    end
    local field = Fields.at(Player.position())
    return field and FastTween.find(field) and field or nil
end

function FastTween.init()
    Runner.register({
        Name = "Fast Tween",
        Priority = 9,
        TripPauseMax = 0, -- a flight that was sent back pauses the flights by itself
        Ready = function()
            return alone() ~= nil
        end,
        Run = function(job)
            local field = Fields.at(Player.position())
            if field then
                FastTween.step(field, function()
                    -- the thing flown to is no longer looked for once the character is on it
                    return Runner.current() == job and not Runner.isPaused() and Player.alive()
                        and Config.get("detected.alone") == true and not FarmState.farming()
                end)
            end
        end,
    })
    local watching = false
    local function update()
        local wanted = switchedOn()
        if wanted and not watching then
            watching = watch()
        elseif not wanted and watching then
            watching = false
            unwatch()
        end
    end
    for flag in pairs(SWITCHES) do
        Binder.watch(flag, update)
    end
end

return FastTween
