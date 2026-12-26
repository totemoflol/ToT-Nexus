--[[
    Features/Carry.lua
    Takes things to their places one after the other, while the player walks on as a phantom (Features/Phantom.lua).

        Carry.run(body, slots, pool, watch) -> how many are in place
            slots = { { key, frame = function() -> CFrame of the middle, raw = Vector3 (its box along that frame), at, size (Game/Pack.lua) }, ... } the lowest first
            pool = { [key] = { { model, part, size, offset }, ... } }    see Things.box; things of one key are interchangeable
            watch = { going = function() -> bool, done = function(count), park = function(size) -> CFrame or nil }

    Taken from the top of a pile first, so that nothing falls over. A thing that lies where another has to go is used there itself, or parked on free
    ground until its turn.

    The pace, measured live 2026-12-26 (450 moves of small boxes, 21 ms ping): the game hands over one thing at a time, 45 ms after the ask, and a move
    arrives only when this client's next message about it goes out before the next ask takes it back. Kept for 0.1 s every one arrives (0.16 s a thing), for
    0.065 s eight or nine of ten (0.12 s), for 0.01 s four of ten. 0.08 s is as fast in all as 0.065 (40 boxes in 5.7 s) and loses next to nothing. The few
    that jumped back are done again. A thing is drawn at its
    place while it is asked for, so that its first message already has it there. What stands on another one waits until that one is known to be there: one that
    did not arrive is shown at its place for 0.29 s more and only then jumps back. Judged after 0.2 s, whole piles were built on things that were not there.
    So it is judged after 0.33 s, and what counts as there is looked at again all the time.

    Some always jump back (live: 3 of 100 at a ping of 50 ms, 10 of 50 at 120). Those are seen at their new places all the same (Features/CarryMask.lua) and
    are fetched when the others are through: hopping back for each at once stuttered (owner).

    A slow server (live the same day: an answer took 80 to 600 ms, 350 on average) made that 0.9 s a thing, all of it waiting. Asked for every 0.15 s without
    waiting for the answer it still hands over nine of ten, each for 0.1 to 0.4 s. So when answers take longer than SLOW several are on their way at once.
    There the server also needs up to 1.2 s to know of a long jump of the character, and refuses all until then: so the character hovers in one place
    for all that is in reach there, and in a new place one thing is asked for until it is given.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local CarryMask = require("Features/CarryMask")
local Items = require("Game/Items")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

-- The character stays that high over the things. The game hands them over from 17 studs away (live), and three studs over a truck's load the server sat it
-- down in the cabin: its weight rolled the truck half a stud.
local ABOVE = Vector3.new(0, 9, 0)
local BESIDE, LOWEST, HIGHEST = 11, 7.5, 12 -- studs from it, across and up, that need no hop
local HOP = 0.05 -- s until the server knows where the character is
local GRAB = 1.2 -- s
local GRAB_FIRST = 2.5 -- s for the first thing in a new place
local STEP_UP, REACHED = 8, 60 -- on a slow server: studs of way that half a stud of height is worth, and what is in reach already
local REACHED_QUICK = 2500 -- the same on a quick one: a bit over a stud of height
local SURE = 0.1 -- s for a move to arrive for certain
local HOLD, HOLD_MOST = 0.08, 0.18 -- s a thing is kept before the next one is asked for
local QUICK, SHARE = 0.06, 0.4 -- an answer after so many s is a quick one; that share of what it takes longer it is kept longer
local WORSE, BETTER, WORST = 0.01, 0.002, 0.04 -- s more for each one that jumped back, less for each that did not, at most
local EARLY = 0.006 -- a frame that ends so little too soon counts, else a whole one more goes by
local KNOWN, KNOWN_PINGS, ENDLESS = 0.32, 2, 1.5 -- s until one that did not arrive has jumped back, so many pings more; still gliding
local STILL = 0.03 -- studs from one look to the next
local THERE = 0.12 -- studs: it lies there already
local LOST, LOST_LEAST = 1, 0.35 -- studs from its place: once more; for small things half their height or width
local TRIES = 14 -- for one place
local ROUNDS = 3
local SLOW = 0.12 -- s for an answer from which on it is not waited for
local BETWEEN, FLYING = 0.06, 10 -- s on top of the holding time between two asks; that many on their way at most
local AGAIN = 6 -- times that a thing which was not handed over is tried
local REST, REST_MOST = 0.1, 0.8 -- s until everything lies still at the end

local Carry = {}

local function middle(entry)
    return entry.part.CFrame * CFrame.new(entry.offset)
end

local function placeAt(entry, frame)
    local goal, now = frame * CFrame.new(-entry.offset), entry.part.CFrame
    if (goal.Position - now.Position).Magnitude < 0.001 and goal.UpVector:Dot(now.UpVector) > 0.99999 and goal.LookVector:Dot(now.LookVector) > 0.99999 then
        entry.part.AssemblyLinearVelocity, entry.part.AssemblyAngularVelocity = Vector3.zero, Vector3.zero -- set again in every frame it would drift
    else
        Items.place(entry.model, goal)
    end
end
Carry.placeAt, Carry.middle = placeAt, middle

local function away(entry, slot)
    return (middle(entry).Position - slot.frame().Position).Magnitude
end

local function limit(entry)
    return math.clamp(math.min(entry.size.X, entry.size.Y, entry.size.Z) / 2, LOST_LEAST, LOST)
end

local function known(slow)
    local ok, ping = pcall(function()
        return Players.LocalPlayer:GetNetworkPing()
    end)
    return KNOWN + math.clamp(math.max(ok and type(ping) == "number" and ping or 0.05, slow > SLOW and slow or 0), 0, 0.5) * KNOWN_PINGS
end

-- Whether a thing that was let go lies at its place: true, false, or nil while that cannot be told yet.
local function arrived(one, late)
    local entry, gone = one.entry, os.clock() - one.at
    if not entry.part.Parent then
        return true -- sold, opened or deleted meanwhile
    elseif gone < late then
        return nil
    end
    local position = middle(entry).Position
    local gliding = one.last == nil or (position - one.last).Magnitude > STILL
    one.last = position
    if gliding and gone < ENDLESS then
        return nil
    end
    local goal = one.slot.frame().Position
    return (position - goal).Magnitude <= math.min(limit(entry), (one.from - goal).Magnitude / 2)
end

-- What every slot stands on: slot -> { slots }.
local function supports(slots)
    local under = {}
    for index, slot in ipairs(slots) do
        local list = {}
        local p, a = slot.at.Position, slot.size
        for before = 1, index - 1 do
            local q, b = slots[before].at.Position, slots[before].size
            if q.Y + b.Y / 2 < p.Y - a.Y / 2 + 0.1 and math.abs(p.X - q.X) < (a.X + b.X) / 2 and math.abs(p.Z - q.Z) < (a.Z + b.Z) / 2 then
                table.insert(list, slots[before])
            end
        end
        under[slot] = list
    end
    return under
end

local function run(mask, body, slots, pool, watch)
    local extra, at, since = 0, nil, 0 -- extra: s on top because things jumped back
    local sure = nil -- where the character was when something was handed over: the server knows that it is there
    local open = {} -- not in place yet
    for _, list in pairs(pool) do
        for _, entry in ipairs(list) do
            table.insert(open, entry)
        end
    end
    local filled, inPlace = {}, 0 -- slot -> entry
    local lies, under = {}, supports(slots) -- slot -> true: it is known to be there
    local tries = {}
    local sent, bound = {}, {} -- on their way: { slot, entry, from, at }; entry -> slot: jumped back from there
    local slow, flying, asked, no = 0, {}, 0, {} -- s an answer takes; asked for: { slot, entry, was, from, at, got }; when the last ask went out; entry -> refusals

    -- With 40 ms to the server nothing jumps back after 0.08 s, with 80 to 120 ms 7 to 10 of 50 did (live).
    local function hold()
        return math.min(HOLD + math.max(slow - QUICK, 0) * SHARE + extra, HOLD_MOST)
    end
    local function going()
        return watch.going() and body.Alive()
    end
    local function reaches(entry)
        local away = at and at - entry.part.Position
        return away and (away * Vector3.new(1, 0, 1)).Magnitude <= BESIDE and away.Y >= LOWEST and away.Y <= HIGHEST
    end
    local function go(entry)
        local over = entry.part.Position + ABOVE
        if not reaches(entry) then
            body.Put(CFrame.new(over))
            at, since = over, os.clock()
        end
    end
    local function take(entry, meanwhile)
        go(entry)
        local left = since + HOP - os.clock()
        if left > 0 then -- waiting for nothing would still take a frame, for every thing
            task.wait(left)
        end
        local began = os.clock()
        local got = Items.loose(entry.model) and Items.grab(entry.model, sure == at and GRAB or GRAB_FIRST, meanwhile)
        if got and sure == at then -- the first one in a new place says how late the server knows of the way there, not how slow it answers
            slow = slow == 0 and os.clock() - began or slow * 0.7 + (os.clock() - began) * 0.3
        end
        sure = got and at or sure
        return got
    end
    mask.watch(function() -- in the frame in which it jumps back, not when that is certain
        for _, one in ipairs(sent) do
            local entry = one.entry
            if entry.part.Parent and not Items.held(entry.model) then
                if away(entry, one.slot) > limit(entry) then
                    mask.hide(entry, one.slot.frame())
                else
                    mask.show(entry)
                end
            end
        end
    end)
    local function giveUp(entry)
        no[entry] = (no[entry] or 0) + 1
        if no[entry] < AGAIN then
            table.insert(open, entry)
        else
            bound[entry] = nil
            mask.show(entry)
        end
    end
    local function drop(entry)
        local index = table.find(open, entry)
        if index then
            table.remove(open, index)
        end
    end
    local function keep(entry, slot, seconds)
        local over = os.clock() + seconds
        repeat
            RunService.Heartbeat:Wait()
            if slot and entry.part.Parent and Items.held(entry.model) then
                placeAt(entry, slot.frame())
            end
        until os.clock() >= over - EARLY
    end

    -- Which thing goes there: one that is in the way already, else the highest and then the nearest. And what else is in the way.
    local function choose(slot, frame)
        local best, score, blocking = nil, -math.huge, {}
        for index = #open, 1, -1 do
            local entry = open[index]
            if not entry.part.Parent then
                table.remove(open, index)
                continue
            elseif bound[entry] and bound[entry] ~= slot then
                continue
            end
            local position = middle(entry).Position
            local away = frame:PointToObjectSpace(position)
            local half = math.min(entry.size.X, entry.size.Y, entry.size.Z) / 2 - 0.1
            local blocks = math.abs(away.X) < slot.raw.X / 2 + half and math.abs(away.Y) < slot.raw.Y / 2 + half and math.abs(away.Z) < slot.raw.Z / 2 + half
            if blocks then
                table.insert(blocking, entry)
            end
            if entry.key == slot.key then
                local value = math.floor(entry.part.Position.Y * 2) * (slow > SLOW and STEP_UP or 1000) - (at and (at - entry.part.Position).Magnitude or 0)
                if reaches(entry) then
                    value += slow > SLOW and REACHED or REACHED_QUICK
                end
                if bound[entry] then
                    value += 1e9
                end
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

    local given = {} -- slots that nothing can be got for: what would stand on them does not wait
    local function nextOf(queue)
        for entry, slot in pairs(bound) do -- jumped back and still in reach: now, without a way for it
            local index = reaches(entry) and table.find(queue, slot)
            if index then
                return table.remove(queue, index)
            end
        end
        for index, slot in ipairs(queue) do
            local free = true
            for _, below in ipairs(under[slot]) do
                if not lies[below] and not given[below] then
                    free = false
                    break
                end
            end
            if free then
                return table.remove(queue, index)
            end
        end
        return nil
    end

    local function work(queue)
        -- Those that were asked for ahead: drawn at their places, and let go once the game had handed them over for long enough.
        local function fly()
            for index = #flying, 1, -1 do
                local one = flying[index]
                local entry = one.entry
                local mine = entry.part.Parent and Items.held(entry.model)
                if mine and not one.got then
                    one.got = os.clock()
                    placeAt(entry, one.slot.frame())
                    mask.show(entry)
                    slow = slow * 0.8 + (one.got - one.at) * 0.2
                    sure = one.over
                end
                if not entry.part.Parent then
                    table.remove(flying, index)
                    table.insert(queue, 1, one.slot)
                elseif one.got and (not mine or os.clock() - one.got >= hold()) then
                    table.remove(flying, index)
                    filled[one.slot] = entry
                    table.insert(sent, { slot = one.slot, entry = entry, from = one.from, at = os.clock() })
                elseif not one.got and os.clock() - one.at > GRAB then
                    table.remove(flying, index)
                    entry.model:PivotTo(one.was)
                    giveUp(entry)
                    table.insert(queue, 1, one.slot)
                else
                    placeAt(entry, one.slot.frame())
                end
            end
        end
        while going() and (#queue > 0 or #sent > 0 or #flying > 0) do
            local late = known(slow)
            fly()
            for index = #sent, 1, -1 do
                local one = sent[index]
                local there = arrived(one, late)
                if there ~= nil then
                    local lost = not there
                    table.remove(sent, index)
                    extra = lost and math.min(extra + WORSE, WORST) or math.max(extra - BETTER, 0)
                    if not lost then
                        bound[one.entry] = nil
                        mask.show(one.entry)
                        lies[one.slot] = true
                        inPlace += 1
                        watch.done(inPlace)
                    else
                        filled[one.slot] = nil
                        table.insert(open, one.entry)
                        bound[one.entry] = one.slot
                        mask.hide(one.entry, one.slot.frame())
                        tries[one.slot] = (tries[one.slot] or 0) + 1
                        if tries[one.slot] < TRIES then
                            table.insert(queue, one.slot) -- after the others: going back for each at once is what stutters
                        else
                            given[one.slot] = true
                            bound[one.entry] = nil
                            mask.show(one.entry)
                        end
                    end
                end
            end
            for slot in pairs(lies) do -- one that jumped back late, or was pushed
                local entry = filled[slot]
                if entry and entry.part.Parent and away(entry, slot) > limit(entry) then
                    filled[slot], lies[slot] = nil, nil
                    inPlace -= 1
                    table.insert(open, entry)
                    bound[entry] = slot
                    mask.hide(entry, slot.frame())
                    tries[slot] = (tries[slot] or 0) + 1
                    if tries[slot] < TRIES then
                        table.insert(queue, slot)
                    end
                end
            end
            if slow > SLOW and (#flying >= FLYING or os.clock() - asked < hold() + BETWEEN - EARLY) then
                RunService.Heartbeat:Wait()
                continue
            end
            local slot = nextOf(queue)
            if slot and slow > SLOW then
                local frame = slot.frame()
                local entry, blocking = choose(slot, frame)
                local near = entry and sure == at and reaches(entry)
                if near and #blocking == 0 and Items.loose(entry.model) then
                    if Items.ask(entry.model) then
                        drop(entry)
                        asked = os.clock()
                        table.insert(flying, { slot = slot, entry = entry, was = entry.model:GetPivot(), from = middle(entry).Position, at = asked, over = at })
                        placeAt(entry, frame)
                        continue
                    end
                elseif #flying > 0 then -- something is in the way, or it lies there, or it is far: one at a time, when the others are through
                    table.insert(queue, 1, slot)
                    RunService.Heartbeat:Wait()
                    continue
                end
            end
            if not slot and #sent == 0 and #flying == 0 then
                break
            elseif not slot then
                RunService.Heartbeat:Wait()
                continue
            end
            while going() do
                local frame = slot.frame()
                local entry, blocking = choose(slot, frame)
                if not entry then
                    given[slot] = true
                    break
                end
                local now = middle(entry)
                local still = (now.Position - frame.Position).Magnitude < THERE and math.abs(now.UpVector:Dot(frame.UpVector)) > 0.995
                    and math.max(math.abs(now.LookVector:Dot(frame.LookVector)), math.abs(now.LookVector:Dot(frame.RightVector))) > 0.995
                for _, other in ipairs(blocking) do
                    if other ~= entry and going() and take(other) then
                        local spot = watch.park(other.size)
                        if spot then
                            placeAt(other, spot)
                            task.wait(SURE)
                        end
                    end
                end
                if still then
                    drop(entry)
                    filled[slot], lies[slot] = entry, true
                    inPlace += 1
                    watch.done(inPlace)
                    break
                end
                local was = entry.model:GetPivot()
                local got = take(entry, function()
                    placeAt(entry, slot.frame())
                end)
                drop(entry)
                if got then
                    placeAt(entry, slot.frame())
                    mask.show(entry)
                    filled[slot] = entry
                    local ahead = queue[1] and choose(queue[1], queue[1].frame())
                    if ahead and slow <= SLOW then
                        go(ahead)
                    end
                    keep(entry, slot, hold())
                    table.insert(sent, { slot = slot, entry = entry, from = now.Position, at = os.clock() })
                    break
                elseif entry.model.Parent then -- the game does not hand it over: another one takes its place
                    entry.model:PivotTo(was)
                    giveUp(entry)
                end
            end
        end
    end

    local function letGo() -- stopped: what the game had not handed over yet is where it was
        for _, one in ipairs(flying) do
            if one.got then
                filled[one.slot] = one.entry
            elseif one.entry.part.Parent then
                one.entry.model:PivotTo(one.was)
            end
        end
        table.clear(flying)
    end

    for round = 1, ROUNDS do
        local queue = {}
        for _, slot in ipairs(slots) do
            if not filled[slot] then
                table.insert(queue, slot)
            end
        end
        table.clear(given)
        work(queue)
        letGo()
        if not going() then
            task.wait(SURE) -- the last one still has to arrive
            break
        end
        local ended = os.clock()
        local restless = nil
        repeat
            task.wait(REST)
            restless = false
            for slot, entry in pairs(filled) do
                restless = restless or entry.part.Parent and away(entry, slot) > limit(entry)
            end
        until not restless or os.clock() - ended > REST_MOST
        local lost = 0
        for slot, entry in pairs(filled) do
            if not entry.part.Parent then
                filled[slot], lies[slot] = nil, nil
                inPlace -= 1
            elseif away(entry, slot) > limit(entry) then -- it fell
                filled[slot], lies[slot] = nil, nil
                table.insert(open, entry)
                inPlace -= 1
                lost += 1
            end
        end
        watch.done(inPlace)
        if lost == 0 or round == ROUNDS then
            break
        end
        table.clear(tries)
        at = nil
    end
    return inPlace
end

function Carry.run(...)
    local mask = CarryMask.new()
    local ok, result = xpcall(run, debug.traceback, mask, ...)
    mask.clear()
    if not ok then
        error(result, 0)
    end
    return result
end

return Carry
