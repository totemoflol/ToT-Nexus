--[[
    Features/TruckCarry.lua
    Brings things to their places with the truck the player sits in (Game/Truck.lua): everything loose under it is this client's at once, so a whole pile goes
    in one moment. Same call as Features/Carry.lua:

        TruckCarry.run(body, truck, slots, pool, watch) -> how many are in place

    The server moves a truck along the straight line to where it is next, through whatever stands there: that pushed eight parked trucks (live). So it only goes
    straight up, across high above everything, and straight down, with a stop at each corner. It never comes down where a vehicle or anything loose that was not
    selected is in the way: those things stay where they are.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Carry = require("Features/Carry")
local Items = require("Game/Items")
local Things = require("Game/Things")
local Truck = require("Game/Truck")

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local HIGH = 90 -- studs over the ground on the way
local CORNER = 0.2 -- s at every corner: the server has been told of it several times by then
local REACH = 10 -- studs round the middle of the truck that it gets hold of
local SIDE = 3 -- studs free beside it
local FIRST, SWEEP, MORE = 2, 0.8, 0.15 -- s to get hold of the first things at all; of the next ones; without another one
local KEEP = 0.3 -- s that they are held at their places
local MINE = 2.6 -- s until the server has them back: only then it is certain where they are
local ROUNDS = 3
local TRIES = 2 -- for one thing in one round

local TruckCarry = {}

function TruckCarry.run(body, truck, slots, pool, watch)
    local open, filled, under = {}, {}, Carry.supports(slots)
    for _, list in pairs(pool) do
        for _, entry in ipairs(list) do
            table.insert(open, entry)
        end
    end
    local kept = {} -- { slot, entry, till }: held at its place until then
    local half = (truck.most - truck.least) / 2
    local look = OverlapParams.new()
    look.FilterDescendantsInstances = { truck.model, Players.LocalPlayer.Character, body.Copy }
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

    local at = nil -- over which spot it is; nil: at home
    local function lift()
        if at then
            body.Put(Truck.above(truck, Vector3.new(at.X, truck.home.Position.Y + HIGH, at.Z)))
        else
            body.Put(truck.home + Vector3.new(0, HIGH, 0))
        end
        pause(CORNER)
    end
    local function goTo(spot)
        if at and ((at - spot) * Vector3.new(1, 0, 1)).Magnitude < 0.5 then
            return
        end
        lift()
        body.Put(Truck.above(truck, Vector3.new(spot.X, truck.home.Position.Y + HIGH, spot.Z)))
        at = spot
        pause(CORNER)
        body.Put(Truck.above(truck, spot))
    end

    local wanted = {} -- model -> true
    for _, entry in ipairs(open) do
        wanted[entry.model] = true
    end
    -- Where it would hover to have that thing under it, or nil when something else is in the way.
    local function above(entry)
        local position, top = entry.part.Position, nil
        for _, other in ipairs(open) do
            local p = other.part.Position
            if other.part.Parent and math.abs(p.X - position.X) < half.X + 2 and math.abs(p.Z - position.Z) < half.Z + 2 then
                top = math.max(top or p.Y, p.Y + other.size.Magnitude / 2)
            end
        end
        if not top or top - position.Y > 7 then
            return nil
        end
        local size = Vector3.new(half.X * 2 + SIDE * 2, HIGH, half.Z * 2 + SIDE * 2)
        for _, part in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(position.X, top + HIGH / 2 + 0.3, position.Z), size, look)) do
            if not part.Anchored then
                local model = Things.fromPart(part)
                if not (model and wanted[model]) then
                    return nil
                end
            end
        end
        return Vector3.new(position.X, top, position.Z)
    end
    local function beneath(entry, spot)
        return entry.part.Parent and ((entry.part.Position - spot) * Vector3.new(1, 0, 1)).Magnitude < REACH
    end

    -- The spot with the most under it.
    local function best(tried)
        local counts = {}
        for index = #open, 1, -1 do
            local entry = open[index]
            if not entry.part.Parent or not Items.loose(entry.model) then
                table.remove(open, index)
            end
        end
        for _, entry in ipairs(open) do
            if (tried[entry] or 0) < TRIES then
                local count = 0
                for _, other in ipairs(open) do
                    count += (tried[other] or 0) < TRIES and beneath(other, entry.part.Position) and 1 or 0
                end
                table.insert(counts, { entry = entry, count = count })
            end
        end
        table.sort(counts, function(a, b)
            return a.count > b.count
        end)
        for index, one in ipairs(counts) do
            local spot = above(one.entry)
            if spot then
                return spot
            end
            if index % 40 == 0 then
                task.wait()
            end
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
            if entry.part.Parent and not table.find(near, entry) and (entry.part.Position - place).Magnitude < (entry.size.Magnitude + slot.size.Magnitude) / 2 then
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
            goTo(spot)
            local near = {}
            for _, entry in ipairs(open) do
                if beneath(entry, spot) then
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
            for _, entry in ipairs(near) do
                if Items.held(entry.model) then
                    table.insert(mine, entry)
                end
            end
            for _, slot in ipairs(slots) do
                if not filled[slot] and #mine > 0 then
                    for index, entry in ipairs(mine) do
                        if entry.key == slot.key and free(slot, near) then
                            table.remove(mine, index)
                            table.remove(open, table.find(open, entry))
                            filled[slot] = entry
                            table.insert(kept, { slot = slot, entry = entry, from = entry.part.Position, till = os.clock() + KEEP })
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
        if at then
            lift()
            body.Put(truck.home + Vector3.new(0, HIGH, 0))
            at = nil
            pause(CORNER)
            body.Put(truck.home)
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
        table.clear(kept)
        for slot, entry in pairs(filled) do
            if entry.part.Parent and Carry.away(entry, slot) > Carry.limit(entry) then
                filled[slot] = nil
                table.insert(open, entry)
            end
        end
        watch.done(count())
        if #open == 0 or count() == before or not going() then
            break
        end
        before = count()
    end
    return count()
end

return TruckCarry
