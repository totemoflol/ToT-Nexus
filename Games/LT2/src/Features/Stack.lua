--[[
    Features/Stack.lua
    Where every box of a purchase goes, piled up so that nothing falls (owner, 2026-12-26: a box that did not arrive left a hole, others fell in and the pile
    toppled). A slot is only given out when the box below it is certain to lie there; one that did not arrive keeps its slot, and one that has gone since
    leaves it to the next box.

        local stack = Stack.new({ Ignore = { instances }, Ground = function(size) -> CFrame or nil, Place = { base, size, slots } or nil })
        stack:Expect(id, size, count)       so many boxes of that size are to come: how large the heaps get
        stack:Take(id, size) -> slot, or nil: none that is ready now (what lies below is not certain yet)
        stack:Free(slot)                    not used after all, or empty again
        stack:Sure(slot)                    its box lies there
        stack:Renew(id)                     gives the slots up that never get ready: the rest goes to a new heap
            slot = { id, frame = CFrame of the box's part, cell = { frame, order } }      cell: the square of the heap it is in, frame: over the middle of that
        Place: from UI/ArrangeView.lua; for an id without slots there, and without a Place, heaps on free ground
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Pack = require("Game/Pack")

local Workspace = game:GetService("Workspace")

local SIDE, HIGH = 16, 16 -- studs: a heap is no larger
local MANY = 40 -- so many of one kind get heaps of their own, fewer share one
local SHARED = 160 -- boxes in a heap that several kinds share
local CELL = 16 -- studs: Open Boxes goes from one such square to the next
local INNER = 0.6 -- share of a box that has to be free: the neighbours touch it
local LOOKED = 3000 -- slots looked through at a time

local Stack = {}
Stack.__index = Stack

function Stack.new(options)
    local self = setmetatable({ ignore = options.Ignore, ground = options.Ground, free = {}, coming = {}, heaps = 0, last = nil }, Stack)
    if options.Place then
        local list = {}
        for id, slots in pairs(options.Place.slots) do
            for _, slot in ipairs(slots) do
                table.insert(list, { key = id, at = slot.at, size = slot.size })
            end
        end
        table.sort(list, function(a, b)
            return a.at.Y < b.at.Y - 0.01 or math.abs(a.at.Y - b.at.Y) <= 0.01 and a.at.Z < b.at.Z
        end)
        self:_add(list, options.Place.base, options.Place.size)
    end
    return self
end

-- A heap: slots from Pack, the lowest first. Each knows the one that carries it.
function Stack:_add(slots, base, size)
    self.heaps += 1
    self.last = { base = base, size = size }
    local top, cells = {}, {}
    for _, slot in ipairs(slots) do
        local at = slot.at
        local column = math.floor(at.X * 10 + 0.5) .. " " .. math.floor(at.Z * 10 + 0.5)
        local x, z = math.floor(at.X / CELL + 0.5), math.floor(at.Z / CELL + 0.5)
        local cell = x .. " " .. z
        cells[cell] = cells[cell] or { frame = base * CFrame.new(x * CELL, size.Y, z * CELL), order = ("%05d %s"):format(self.heaps, cell) }
        local new = { id = slot.key, frame = base * at, box = CFrame.new((base * at).Position) * base.Rotation, size = slot.size, below = top[column], cell = cells[cell] }
        top[column] = new
        self.free[slot.key] = self.free[slot.key] or {}
        table.insert(self.free[slot.key], new)
    end
end

function Stack:Expect(id, size, count)
    local one = self.coming[id]
    if one then
        one.count += count
    else
        self.coming[id] = { size = size, count = count }
    end
end

function Stack:_heap(id, size)
    local one = self.coming[id]
    if not one or one.count < 1 then
        one = { size = size, count = 1 }
        self.coming[id] = one
    end
    local slots, whole
    if one.count >= MANY then
        local _, w, h, l = Pack.lie(one.size)
        local wide, long, high = math.max(math.floor(SIDE / w), 1), math.max(math.floor(SIDE / l), 1), math.max(math.floor(HIGH / h), 1)
        local count = math.min(one.count, wide * long * high)
        slots, whole = Pack.grid({ { key = id, count = count, size = one.size } }, wide, long)
        one.count -= count
    else
        local groups, room = { { key = id, count = one.count, size = one.size } }, SHARED - one.count
        one.count = 0
        for other, entry in pairs(self.coming) do
            if entry.count > 0 and entry.count < MANY and entry.count <= room then
                table.insert(groups, { key = other, count = entry.count, size = entry.size })
                room -= entry.count
                entry.count = 0
            end
        end
        slots, whole = Pack.heap(groups)
    end
    local base = self.ground(whole, self.last == nil)
    if not base then -- no ground left: on top of the last heap
        base = self.last.base * CFrame.new(0, self.last.size.Y + 0.05, 0)
    end
    self:_add(slots, base, whole)
end

function Stack:_there(slot)
    local look = OverlapParams.new()
    look.FilterDescendantsInstances = self.ignore
    return #Workspace:GetPartBoundsInBox(slot.box, slot.size * INNER, look) > 0
end

function Stack:Take(id, size)
    local free = self.free[id]
    if not free or #free == 0 then
        self:_heap(id, size)
        free = self.free[id]
    end
    local index = 1
    while index <= math.min(#free, LOOKED) do
        local slot = free[index]
        local below = slot.below
        if below and below.sure and not self:_there(below) then -- somebody took it away: that hole first
            self:Free(below)
            index = 1
            continue
        end
        if not (below and not below.sure) and not self:_there(slot) then
            table.remove(free, index)
            slot.taken = true
            return slot
        end
        index += 1
    end
    return nil
end

function Stack:Free(slot)
    slot.sure, slot.taken = false, false
    local free = self.free[slot.id]
    for index, other in ipairs(free) do -- by height, before those above it
        if other.frame.Position.Y >= slot.frame.Position.Y - 0.01 then
            table.insert(free, index, slot)
            return
        end
    end
    table.insert(free, slot)
end

function Stack:Sure(slot)
    slot.sure = true
end

function Stack:Renew(id)
    local free = self.free[id]
    if free and #free > 0 then
        self:Expect(id, free[1].size, #free)
        self.free[id] = {}
    end
end

return Stack
