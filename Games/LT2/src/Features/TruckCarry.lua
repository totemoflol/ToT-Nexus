--[[
    Features/TruckCarry.lua
    Brings things to their places with a truck (Game/Truck.lua): everything loose under it is this client's at once, so a whole pile goes in one moment.
    The player sits in it, or the real character got into it by itself (Phantom.Board).

        TruckCarry.run(body, truck, slots, pool, watch, leave) -> how many are in place, slots that are left, what is left for them (as Features/Carry.lua takes it)

    leave: called when the truck is home again, for getting out. The game takes everything back in that moment, so it shows at once what stayed.
    Where a vehicle or anything loose that was not selected is in the way it does not come down: those things are left.
    Measured with a Pickup1 (live): it gets what lies in a patch of about 17 x 19 studs under it, 0.36 s after it came and 0.04 s at the next patch beside it. So
    a pile is gone through in strips from one side, low over it, without climbing in between.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Carry = require("Features/Carry")
local Items = require("Game/Items")
local Truck = require("Game/Truck")

local WIDE, DEEP = 7.5, 8 -- studs from its middle, along X and Z, in which it surely gets hold of things
local PILE = 32 -- studs from where it is: goes on there first
local FIRST, SWEEP, MORE = 2, 0.8, 0.15 -- s to get hold of the first things at all; of the next ones; without another one
local KEEP = 0.3 -- s that they are held at their places
local MINE = 2.6 -- s until the server has them back: only then it is certain where they are
local ROUNDS = 3
local SEARCH = 4 -- s of looking for a next spot: with hundreds of things and no way down it went on for minutes, deaf to Stop (owner, live). The rest is brought by hand
local TRIES = 2 -- for one thing in one round

local TruckCarry = {}

function TruckCarry.run(body, truck, slots, pool, watch, leave)
    local open, filled, under = {}, {}, Carry.supports(slots)
    for _, list in pairs(pool) do
        for _, entry in ipairs(list) do
            table.insert(open, entry)
        end
    end
    local kept = {} -- { slot, entry, till }: held at its place until then
    local half = (truck.most - truck.least) / 2
    local got = false -- it has had hold of something

    local function going()
        return watch.going() and body.Alive()
    end
    local function pause(seconds)
        local over = os.clock() + seconds
        repeat
            for _, one in ipairs(kept) do
                if os.clock() < one.till and one.entry.part.Parent and Items.held(one.entry.model) then
                    Carry.placeAt(one.entry, one.slot.frame())
                end
            end
            task.wait()
        until os.clock() >= over
    end

    local wanted = {} -- model -> true
    for _, entry in ipairs(open) do
        wanted[entry.model] = true
    end
    local all = table.clone(open) -- also those that are in place already: they may lie under its next spot
    local pilot = Truck.pilot(body, truck, { Mine = wanted, Wait = pause })
    -- Where it would hover over that spot, or nil when they are piled too high there.
    local function above(x, z)
        local top, lowest = nil, nil
        for _, other in ipairs(all) do
            local p = other.part.Position
            if other.part.Parent and math.abs(p.X - x) < half.X + 2 and math.abs(p.Z - z) < half.Z + 2 then
                top = math.max(top or p.Y, p.Y + other.size.Magnitude / 2)
                lowest = math.min(lowest or p.Y, p.Y)
            end
        end
        if not top or top - lowest > 7 then
            return nil
        end
        return Vector3.new(x, top, z)
    end
    local function beneath(entry, x, z)
        local p = entry.part.Parent and entry.part.Position
        return p and math.abs(p.X - x) <= WIDE and math.abs(p.Z - z) <= DEEP
    end

    -- Goes to the next spot: at the edge of what is left, there with the most under it.
    local function best(tried)
        local till = os.clock() + SEARCH
        while going() and os.clock() < till do
            local first, near, at = nil, false, pilot.At()
            for index = #open, 1, -1 do
                local entry = open[index]
                if not entry.part.Parent or not Items.loose(entry.model) then
                    table.remove(open, index)
                elseif (tried[entry] or 0) < TRIES then
                    local p = entry.part.Position
                    local close = at ~= nil and ((p - at) * Vector3.new(1, 0, 1)).Magnitude < PILE
                    if not first or close and not near or close == near and p.X < first.part.Position.X then
                        first, near = entry, close
                    end
                end
            end
            if not first then
                return nil
            end
            local corner, spots = first.part.Position, {}
            for _, x in ipairs({ corner.X + WIDE - 0.3, corner.X, corner.X - WIDE + 0.3 }) do
                for _, entry in ipairs(open) do
                    local z = entry.part.Parent and entry.part.Position.Z + DEEP - 0.3
                    if z and #spots < 120 and math.abs(entry.part.Position.X - x) <= WIDE and math.abs(corner.Z - z) <= DEEP then
                        local count = 0
                        for _, other in ipairs(open) do
                            count += beneath(other, x, z) and 1 or 0
                        end
                        table.insert(spots, { x = x, z = z, count = count })
                    end
                end
                table.insert(spots, { x = x, z = corner.Z, count = 1 })
                table.insert(spots, { x = x, z = corner.Z - DEEP + 0.3, count = 1 })
            end
            table.sort(spots, function(a, b)
                return a.count > b.count
            end)
            for index, one in ipairs(spots) do
                if index % 8 == 0 then
                    task.wait()
                end
                if not going() or os.clock() > till then
                    return nil
                end
                local spot = above(one.x, one.z)
                if spot and pilot.Over(spot) then
                    return spot
                end
            end
            tried[first] = TRIES
            task.wait()
        end
        return nil
    end

    local function free(slot, near)
        for _, below in ipairs(under[slot]) do
            if not filled[below] then
                return false
            end
        end
        local place = slot.frame().Position
        for _, entry in ipairs(open) do -- one that is still to be fetched lies there
            if entry.part.Parent and not near[entry] and (entry.part.Position - place).Magnitude < (entry.size.Magnitude + slot.size.Magnitude) / 2 then
                return false
            end
        end
        return true
    end

    local function count()
        local number = 0
        for _ in pairs(filled) do
            number += 1
        end
        return number
    end

    local function round()
        local tried = {}
        while going() and #open > 0 do
            local spot = best(tried)
            if not spot then
                break
            end
            local near = {}
            for _, entry in ipairs(open) do
                if beneath(entry, spot.X, spot.Z) then
                    table.insert(near, entry)
                end
            end
            local since, held, changed = os.clock(), 0, os.clock()
            repeat
                pause(0)
                local now = 0
                for _, entry in ipairs(near) do
                    now += Items.held(entry.model) and 1 or 0
                end
                if now ~= held then
                    held, changed = now, os.clock()
                end
            until held == #near or held > 0 and os.clock() - changed > MORE or os.clock() - since > (got and SWEEP or FIRST) or not going()
            if not going() then
                break
            end
            got = got or held > 0
            local mine = {}
            for _, entry in ipairs(open) do -- also what it got beside them
                if entry.part.Parent and Items.held(entry.model) then
                    table.insert(mine, entry)
                end
            end
            local coming = {}
            for _, entry in ipairs(mine) do
                coming[entry] = true
            end
            for _, slot in ipairs(slots) do
                if not filled[slot] and #mine > 0 then
                    for index, entry in ipairs(mine) do
                        if entry.key == slot.key and free(slot, coming) then
                            table.remove(mine, index)
                            table.remove(open, table.find(open, entry))
                            filled[slot] = entry
                            table.insert(kept, { slot = slot, entry = entry, till = os.clock() + KEEP })
                            Carry.placeAt(entry, slot.frame())
                            break
                        elseif entry.key == slot.key then
                            break
                        end
                    end
                end
            end
            for _, entry in ipairs(near) do
                tried[entry] = (tried[entry] or 0) + 1
            end
            watch.done(count())
        end
    end

    local before = nil
    for _ = 1, ROUNDS do
        round()
        pilot.Home()
        if leave then
            leave()
        end
        local over = os.clock() + MINE
        local waiting
        repeat
            pause(0)
            waiting = false
            for _, one in ipairs(kept) do
                waiting = waiting or os.clock() < one.till or one.entry.part.Parent and Items.held(one.entry.model)
            end
        until not waiting or os.clock() > over or not body.Alive()
        pause(Items.late())
        table.clear(kept)
        for slot, entry in pairs(filled) do
            if entry.part.Parent and Carry.away(entry, slot) > Carry.limit(entry) then
                filled[slot] = nil
                table.insert(open, entry)
            end
        end
        watch.done(count())
        if leave or #open == 0 or count() == before or not going() then
            break
        end
        before = count()
    end
    local rest, left = {}, {}
    for _, slot in ipairs(slots) do
        if not filled[slot] then
            table.insert(rest, slot)
        end
    end
    for _, entry in ipairs(open) do
        if entry.part.Parent then
            left[entry.key] = left[entry.key] or {}
            table.insert(left[entry.key], entry)
        end
    end
    return count(), rest, left
end

return TruckCarry
