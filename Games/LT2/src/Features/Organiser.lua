--[[
    Features/Organiser.lua
    Puts what is selected (Features/Selection.lua) into neat rows on the ground, or into a truck.

        Organiser.plan(models, wide, long) -> plan          { slots, size, pool }: rows on the ground (Game/Pack.lua); without wide and long one heap
        Organiser.place(plan, frame, text) -> true, or false and why      frame: the middle of the area on the ground; text: what the bar says
        Organiser.load(models, vehicle) -> true, or false and why
        Organiser.running()    Organiser.stop()    Organiser.state = { text, doing, done, total }
        Organiser.OnEnd = function(state, text)

    A truck gets only what is selected, wherever it comes from: which other trucks are left alone is decided when selecting. What lies in the bed and is not
    selected stays and is packed around.
    With the setting items.fast, place() and load() go with a truck (Features/TruckCarry.lua): the one the player sits in, else the real character gets into an empty one of
    the player's by itself, brings everything at once, parks it as it stood and gets out. What a truck cannot get to is brought by hand afterwards.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AutoBuy = require("Features/AutoBuy")
local Bed = require("Game/Bed")
local Carry = require("Features/Carry")
local Config = require("Configuration/ConfigManager")
local Items = require("Game/Items")
local Logger = require("Core/Logger")
local Pack = require("Game/Pack")
local Phantom = require("Features/Phantom")
local Selection = require("Features/Selection")
local Things = require("Game/Things")
local Truck = require("Game/Truck")
local TruckCarry = require("Features/TruckCarry")

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local ALIKE = 0.05 -- studs: things of one kind and nearly one size share a group
local PARK_FROM, PARK_TO, PARK_STEP = 8, 90, 4 -- studs from the player
local FEW = 8 -- things: fewer are there sooner by hand
local HIGH = 14 -- studs over a bed that are looked at

local Organiser = { state = { text = "", doing = "", done = 0, total = 0 } }
local run = nil

function Organiser.running()
    return run ~= nil
end

function Organiser.stop()
    if run then
        run.going = false
    end
end

-- Things that are interchangeable: the same kind and size. The largest group first.
local function sortOut(models)
    local groups, pool, byKey = {}, {}, {}
    for _, model in ipairs(models) do
        if Things.usable(model) then
            local size, offset = Things.box(model)
            local function round(value)
                return math.floor(value / ALIKE + 0.5)
            end
            local key = ("%s|%d|%d|%d"):format(Things.kind(model), round(size.X), round(size.Y), round(size.Z))
            if not byKey[key] then
                byKey[key] = { key = key, count = 0, size = size }
                pool[key] = {}
                table.insert(groups, byKey[key])
            end
            byKey[key].count += 1
            byKey[key].size = byKey[key].size:Max(size)
            table.insert(pool[key], { model = model, part = Items.part(model), size = size, offset = offset, key = key })
        end
    end
    table.sort(groups, function(a, b)
        return a.count > b.count or a.count == b.count and a.key < b.key
    end)
    return groups, pool
end

local function finishSlots(slots, groups, base)
    local raw = {}
    for _, group in ipairs(groups) do
        raw[group.key] = group.size
    end
    for _, slot in ipairs(slots) do
        slot.raw = raw[slot.key]
        slot.frame = function()
            return base() * slot.at
        end
    end
    return slots
end

function Organiser.plan(models, wide, long)
    local groups, pool = sortOut(models)
    local slots, size
    if wide then
        slots, size = Pack.grid(groups, wide, long)
    else
        slots, size = Pack.heap(groups)
    end
    return { groups = groups, pool = pool, slots = slots, size = size }
end

-- Free ground somewhere round the player, for what is in the way for a moment.
local function parking(home, ignore)
    local cast = RaycastParams.new()
    cast.FilterType = Enum.RaycastFilterType.Exclude
    cast.FilterDescendantsInstances = ignore
    local look = OverlapParams.new()
    look.FilterDescendantsInstances = ignore
    local ring, step = PARK_FROM, 0
    return function(size)
        while ring <= PARK_TO do
            local steps = math.floor(ring * 1.5)
            while step < steps do
                local angle = step / steps * math.pi * 2
                step += 1
                local ground = Workspace:Raycast(home + Vector3.new(math.cos(angle) * ring, 6, math.sin(angle) * ring), Vector3.new(0, -14, 0), cast)
                if ground and ground.Normal.Y > 0.98 and not Things.fromPart(ground.Instance) then
                    local frame = CFrame.new(ground.Position + Vector3.new(0, size.Y / 2 + 0.1, 0))
                    if #Workspace:GetPartBoundsInBox(frame + Vector3.new(0, 0.3, 0), size + Vector3.new(1, 0.4, 1), look) == 0 then
                        return frame
                    end
                end
            end
            ring, step = ring + PARK_STEP, 0
        end
        return nil
    end
end

local function start(slots, pool, text, ended, trucking, target) -- target: a vehicle that is filled
    if run then
        return false, "Still moving things"
    elseif AutoBuy.running() then
        return false, "Auto Buy is still buying"
    elseif Config.get("opener.enabled") then
        return false, "Switch the Gift Opener off first, both need your character"
    elseif #slots == 0 then
        return false, "Nothing to move"
    end
    if Phantom.busy() then
        return false, "Your character is busy with something else"
    end
    local truck, beside, why = nil, nil, nil
    local character = Players.LocalPlayer.Character
    local human = character and character:FindFirstChildOfClass("Humanoid")
    local seated = human and human.SeatPart ~= nil
    if trucking and seated and not target then
        truck, why = Truck.current("Use My Truck")
        if not truck then
            return false, why
        end
        local spot = parking(truck.home.Position, { Players.LocalPlayer.Character, truck.model })(Vector3.new(3, 6, 3))
        beside = spot or truck.home + Vector3.new(0, truck.most.Y + 4, 0)
    end
    Config.set("fly.enabled", false)
    local body
    body, why = Phantom.start(truck, beside)
    if not body then
        return false, why == "Get out of the vehicle first, or switch Truck Buy on" and "Get out of the vehicle first" or why
    end
    local state = { text = text, doing = text, done = 0, total = #slots }
    local mine = { going = true, body = body }
    Organiser.state, run = state, mine
    local watch = {
        going = function()
            return mine.going
        end,
        done = function(count)
            state.done = count
        end,
        park = parking(body.Home.Position, { Players.LocalPlayer.Character, body.Copy }),
    }
    task.spawn(function()
        local ok, wrong = xpcall(function()
            local list, things, done = slots, pool, 0
            if truck then
                TruckCarry.run(body, truck, slots, pool, watch)
                return
            elseif trucking and #slots >= FEW then
                local own = Truck.find(body.Home.Position, target)
                if own and mine.going and body.Board(own) then
                    done, list, things = TruckCarry.run(body, own, slots, pool, watch, body.Leave)
                    body.Leave() -- if it is still in there
                    if #list == 0 or not mine.going or not body.Alive() then
                        return
                    end
                end
            end
            Carry.run(body, list, things, {
                going = watch.going,
                park = watch.park,
                done = function(count)
                    watch.done(done + count)
                end,
            })
        end, debug.traceback)
        if not ok then
            Logger.error("Organiser: " .. tostring(wrong))
        end
        local alive = body.Alive()
        body.Stop()
        run = nil
        local result = not ok and "Something went wrong, see the log" or not alive and "Your character died" or not mine.going and "Stopped"
            or state.done < state.total and truck and ("%d of %d are in place. The truck cannot get to the rest, other things are in the way: switch Use My Truck off for those"):format(state.done, state.total)
            or state.done < state.total and ("%d of %d are in place, the game did not hand over the rest"):format(state.done, state.total) or "Done"
        state.text, state.doing = result, result
        if ended then
            ended()
        end
        if Organiser.OnEnd then
            Organiser.OnEnd(state, result)
        end
    end)
    return true
end

function Organiser.place(plan, frame, text)
    return start(finishSlots(plan.slots, plan.groups, function()
        return frame
    end), plan.pool, text or "Putting them in rows", nil, Config.get("items.fast"))
end

function Organiser.load(models, vehicle)
    if run then
        return false, "Still moving things"
    end
    local bed = Bed.of(vehicle)
    if not bed then
        return false, "There is no room for things on that one"
    end
    local groups, pool = sortOut(models)
    if #groups == 0 then
        return false, "Select what goes in first"
    end
    local moving = {}
    for _, list in pairs(pool) do
        for _, entry in ipairs(list) do
            moving[entry.model] = true
        end
    end
    local base = Bed.frame(vehicle)
    local taken = {}
    for _, model in ipairs(Things.all()) do -- what else lies in there
        local part = not moving[model] and Items.part(model)
        if part then
            local size, offset = Things.box(model)
            local least, most = Bed.bounds(base:ToObjectSpace(part.CFrame * CFrame.new(offset)), size)
            if most.X > bed.least.X and least.X < bed.most.X and most.Z > bed.least.Y and least.Z < bed.most.Y and most.Y > bed.floor - 0.2 and least.Y < bed.floor + HIGH then
                table.insert(taken, { least = least, most = most })
            end
        end
    end
    local slots, left = Pack.bed(bed, groups, taken, Config.get("items.double") and 2 or 1, Config.get("items.higher"))
    if #slots == 0 then
        if not Config.get("items.double") and #taken > 0 then
            return false, "No room left on its floor. Double Layer puts them on top"
        end
        return false, "That truck is full"
    end
    local ok, why = start(finishSlots(slots, groups, function()
        return Bed.frame(vehicle)
    end), pool, "Loading the truck", function()
        local vehicles, loaded = { vehicle }, {}
        for model in pairs(moving) do
            if model.Parent and Things.vehicleOf(model, vehicles) then
                table.insert(loaded, model)
            end
        end
        Selection.remove(loaded)
    end, Config.get("items.fast"), vehicle)
    return ok, ok and (left > 0 and ("%d fit, %d stay where they are"):format(#slots, left) or nil) or why
end

function Organiser.unload()
    Organiser.stop()
    if run then
        run.body.Stop()
    end
end

return Organiser
