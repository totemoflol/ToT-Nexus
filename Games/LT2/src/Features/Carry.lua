--[[
    Features/Carry.lua
    Takes things to their places one after the other, while the player walks on as a phantom (Features/Phantom.lua).

        Carry.run(body, slots, pool, watch) -> how many are in place
            slots = { { key, frame = function() -> CFrame of the middle, raw = Vector3 (its box along that frame) }, ... } the lowest first
            pool = { [key] = { { model, part, size, offset }, ... } }    see Things.box; things of one key are interchangeable
            watch = { going = function() -> bool, done = function(count), park = function(size) -> CFrame or nil }

    Taken from the top of a pile first, so that nothing falls over. A thing that lies where another has to go is used there itself, or parked on free
    ground until its turn. The pace is that of Auto Buy, measured live: 0.15 s a thing, 0.08 s for a move to arrive.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Items = require("Game/Items")

-- The character stays that high over the things. The game hands them over from 17 studs away (live), and three studs over a truck's load the server sat it
-- down in the cabin: its weight rolled the truck half a stud.
local ABOVE = Vector3.new(0, 9, 0)
local BESIDE, LOWEST, HIGHEST = 6, 7.5, 12 -- studs from it, across and up, that need no hop
local HOP = 0.05 -- s until the server knows where the character is
local GRAB = 1.2 -- s
local SETTLE, SLOWER, SETTLE_MOST = 0.08, 0.025, 0.16
local THERE = 0.12 -- studs: it lies there already
local LOST = 1.5 -- studs from its place: once more
local ROUNDS = 3
local REST = 0.35 -- s until everything lies still

local Carry = {}

local function middle(entry)
    return entry.part.CFrame * entry.offset
end

local function placeAt(entry, frame)
    Items.place(entry.model, frame * CFrame.new(-entry.offset))
end

function Carry.run(body, slots, pool, watch)
    local settle, at, since = SETTLE, nil, 0
    local open = {} -- not in place yet
    for _, list in pairs(pool) do
        for _, entry in ipairs(list) do
            table.insert(open, entry)
        end
    end
    local filled = {} -- slot -> entry
    local inPlace = 0

    local function go(entry)
        local over = entry.part.Position + ABOVE
        local away = at and at - entry.part.Position
        if not away or (away * Vector3.new(1, 0, 1)).Magnitude > BESIDE or away.Y < LOWEST or away.Y > HIGHEST then
            body.Put(CFrame.new(over))
            at, since = over, os.clock()
        end
    end
    local function take(entry)
        go(entry)
        task.wait(math.max(0, since + HOP - os.clock()))
        return Items.grab(entry.model, GRAB)
    end
    local function drop(entry)
        local index = table.find(open, entry)
        if index then
            table.remove(open, index)
        end
    end

    -- Which thing goes there: one that is in the way already, else the highest and then the nearest. And what else is in the way.
    local function choose(slot, frame)
        local best, score, blocking = nil, -math.huge, {}
        for index = #open, 1, -1 do
            local entry = open[index]
            if not entry.part.Parent or not Items.loose(entry.model) then
                table.remove(open, index)
                continue
            end
            local position = middle(entry)
            local away = frame:PointToObjectSpace(position)
            local half = math.min(entry.size.X, entry.size.Y, entry.size.Z) / 2 - 0.1
            local blocks = math.abs(away.X) < slot.raw.X / 2 + half and math.abs(away.Y) < slot.raw.Y / 2 + half and math.abs(away.Z) < slot.raw.Z / 2 + half
            if blocks then
                table.insert(blocking, entry)
            end
            if entry.key == slot.key then
                local value = math.floor(entry.part.Position.Y * 2) * 1000 - (at and (at - entry.part.Position).Magnitude or 0)
                if blocks then
                    value += 1e7 - away.Magnitude * 1e4
                end
                if value > score then
                    best, score = entry, value
                end
            end
        end
        return best, blocking
    end

    for round = 1, ROUNDS do
        for index, slot in ipairs(slots) do
            if filled[slot] then
                continue
            end
            while watch.going() and body.Alive() do
                local frame = slot.frame()
                local entry, blocking = choose(slot, frame)
                if not entry then
                    break
                end
                local lies = entry.part.CFrame * CFrame.new(entry.offset)
                local still = (lies.Position - frame.Position).Magnitude < THERE and math.abs(lies.UpVector:Dot(frame.UpVector)) > 0.995
                    and math.max(math.abs(lies.LookVector:Dot(frame.LookVector)), math.abs(lies.LookVector:Dot(frame.RightVector))) > 0.995
                for _, other in ipairs(blocking) do
                    if other ~= entry and watch.going() and take(other) then
                        local spot = watch.park(other.size)
                        if spot then
                            placeAt(other, spot)
                            task.wait(settle)
                        end
                    end
                end
                if still or take(entry) then
                    if not still then
                        placeAt(entry, slot.frame())
                    end
                    drop(entry)
                    filled[slot] = entry
                    inPlace += 1
                    watch.done(inPlace)
                    if not still then
                        local following = slots[index + 1]
                        local ahead = following and not filled[following] and choose(following, following.frame())
                        if ahead then
                            go(ahead)
                        end
                        task.wait(settle)
                    end
                    break
                end
                drop(entry) -- the game does not hand it over: another one takes its place
            end
        end
        task.wait(REST)
        local lost = 0
        for slot, entry in pairs(filled) do
            if not entry.part.Parent then
                filled[slot] = nil
                inPlace -= 1
            elseif (middle(entry) - slot.frame().Position).Magnitude > LOST then -- it jumped back, or fell
                filled[slot] = nil
                table.insert(open, entry)
                inPlace -= 1
                lost += 1
            end
        end
        watch.done(inPlace)
        if lost == 0 or round == ROUNDS or not watch.going() or not body.Alive() then
            break
        end
        settle = math.min(settle + SLOWER, SETTLE_MOST)
        at = nil
    end
    return inPlace
end

return Carry
