--[[
    Game/Pack.lua
    Works out where things go. Only numbers, nothing of the game.

        Pack.lie(size) -> turn, width, height, length        how a thing lies: as it is, or on its flat side when it would topple
        Pack.grid(groups, wide, long) -> slots, size         rows on the ground: every group its own block of wide x long, as many layers as it takes
        Pack.heap(groups) -> slots, size                     the same without a wish: every group a block, flat unless there are many, the blocks in rows, as square as it goes
        Pack.bed(bed, groups, taken, layers, higher) -> slots, left  a truck filled from the cabin backwards, layer on layer
            layers = at most so many on each other, what lies there already counted     higher > 0: as many as fit, to so many studs above the walls
            groups = { { key, count, size = Vector3 }, ... }     taken = { { least, most }, ... } what already lies in it
            slot = { key, at = CFrame (the middle of the thing's box, turned as it lies), size = Vector3 (as it lies) }, the lowest first
            grid: round the middle of the ground area, y = 0 is the ground     bed: in Bed.frame
            left = how many did not fit
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local TALL = 1.25 -- so much higher than wide: it is laid down
local GAP = 0.03 -- studs between things: six gifts of 1.5 go side by side into a bed of 9.4
local BETWEEN = 1 -- studs between blocks
local LIFT = 0.02
local FLAT, TWO = 64, 160 -- so many things lie flat, so many in two layers, more in three: what stands on another has to wait for it
local SPREAD = 0.2 -- the free room is shared out between them, up to this much
local HELD = 0.4 -- studs of wall that have to stand beside a thing
local SUPPORT = 0.8 -- share of a thing that has to stand on something
local LEVEL = 0.06
local RESTS = 0.3 -- the same for what lies in there already, which is never quite even
local SLICE = 0.008 -- s of work in one frame

local Pack = {}

function Pack.lie(size)
    local low = math.min(size.X, size.Z)
    if size.Y <= low * TALL then
        return CFrame.identity, size.X, size.Y, size.Z
    elseif size.X <= size.Z then
        return CFrame.Angles(0, 0, math.rad(90)), size.Y, size.X, size.Z
    end
    return CFrame.Angles(math.rad(90), 0, 0), size.X, size.Z, size.Y
end

-- One group as a block with its corner at x, z. Returns how wide, high and deep it is.
local function block(slots, group, wide, long, x, z)
    local turn, w, h, l = Pack.lie(group.size)
    local columns = math.min(wide, group.count)
    local rows = math.min(long, math.ceil(group.count / columns))
    local highest = 0
    for index = 0, group.count - 1 do
        local layer = index // (columns * rows)
        local row = index % (columns * rows) // columns
        local column = index % columns
        local at = Vector3.new(x + w / 2 + column * (w + GAP), h / 2 + LIFT + layer * (h + LIFT), z + l / 2 + row * (l + GAP))
        table.insert(slots, { key = group.key, at = CFrame.new(at) * turn, size = Vector3.new(w, h, l) })
        highest = math.max(highest, at.Y + h / 2)
    end
    return columns * (w + GAP) - GAP, highest, rows * (l + GAP) - GAP
end

local function centred(slots, wide, high, deep)
    local middle = CFrame.new(-wide / 2, 0, -deep / 2)
    for _, slot in ipairs(slots) do
        slot.at = middle * slot.at
    end
    table.sort(slots, function(a, b)
        return a.at.Y < b.at.Y - 0.01 or math.abs(a.at.Y - b.at.Y) <= 0.01 and a.at.Z < b.at.Z
    end)
    return slots, Vector3.new(math.max(wide, 0), high, deep)
end

function Pack.grid(groups, wide, long)
    local slots, x, deepest, highest = {}, 0, 0, 0
    for _, group in ipairs(groups) do
        local w, h, d = block(slots, group, wide, long, x, 0)
        x += w + BETWEEN
        deepest, highest = math.max(deepest, d), math.max(highest, h)
    end
    return centred(slots, x - BETWEEN, highest, deepest)
end

function Pack.heap(groups)
    local plans, area, count = {}, 0, 0
    for _, group in ipairs(groups) do
        count += group.count
    end
    local high = count <= FLAT and 1 or count <= TWO and 2 or 3
    for _, group in ipairs(groups) do
        local _, w, _, l = Pack.lie(group.size)
        local floor = math.ceil(group.count / high)
        local columns = math.clamp(math.floor(math.sqrt(floor * l / w) + 0.5), 1, floor)
        local rows = math.ceil(floor / columns)
        local plan = { group = group, columns = columns, rows = rows, wide = columns * (w + GAP), deep = rows * (l + GAP) }
        area += (plan.wide + BETWEEN) * (plan.deep + BETWEEN)
        table.insert(plans, plan)
    end
    table.sort(plans, function(a, b)
        return a.deep > b.deep or a.deep == b.deep and a.group.key < b.group.key
    end)
    local side = math.sqrt(area) * 1.1
    local slots, x, z, deep, widest, highest = {}, 0, 0, 0, 0, 0
    for _, plan in ipairs(plans) do
        if x > 0 and x + plan.wide > side then
            x, z, deep = 0, z + deep + BETWEEN, 0
        end
        local w, h, d = block(slots, plan.group, plan.columns, plan.rows, x, z)
        x += w + BETWEEN
        deep, widest, highest = math.max(deep, d), math.max(widest, x - BETWEEN), math.max(highest, h)
    end
    return centred(slots, widest, highest, z + deep)
end

-- How much of the free room goes between things of that width.
local function share(room, size)
    local count = math.max(math.floor((room - GAP) / (size + GAP)), 1)
    return math.clamp((room - count * size) / (count + 1), GAP, SPREAD)
end

-- The layer of a thing that lies there already: one more than what it stands on. The wheel arches count as floor.
local function layerOn(boxes, least, most)
    local layer = 1
    for _, box in ipairs(boxes) do
        if math.abs(box.most.Y - least.Y) < RESTS and box.most.X > least.X and box.least.X < most.X and box.most.Z > least.Z and box.least.Z < most.Z then
            layer = math.max(layer, box.layer + 1)
        end
    end
    return layer
end

function Pack.bed(bed, groups, taken, layers, higher)
    local slots, left, boxes = {}, 0, {}
    for _, box in ipairs(bed.blocks) do
        table.insert(boxes, { least = box.least, most = box.most, layer = 0 })
    end
    local there = table.clone(taken)
    table.sort(there, function(a, b)
        return a.least.Y < b.least.Y
    end)
    for _, box in ipairs(there) do
        table.insert(boxes, { least = box.least, most = box.most, layer = layerOn(boxes, box.least, box.most) })
    end
    local limit = higher > 0 and bed.rim - HELD + higher or -math.huge
    local since = os.clock()
    local order = table.clone(groups)
    table.sort(order, function(a, b)
        return a.size.X * a.size.Y * a.size.Z > b.size.X * b.size.Y * b.size.Z
    end)
    for _, group in ipairs(order) do
        local turn, w, h, l = Pack.lie(group.size)
        local lies = { { turn, w, l } }
        if math.abs(w - l) > 0.1 then
            table.insert(lies, { CFrame.Angles(0, math.rad(90), 0) * turn, l, w })
        end
        local gapX, gapZ = share(bed.most.X - bed.least.X, w), share(bed.most.Y - bed.least.Y, l)
        for number = 1, group.count do
            local best = nil
            for _, way in ipairs(lies) do
                local wide, long = way[2], way[3]
                -- beside the walls and beside everything that is there already
                local xs, zs, had = { bed.least.X + gapX }, { bed.least.Y + gapZ }, {}
                for _, box in ipairs(boxes) do
                    for list, at in pairs({ [xs] = box.most.X + gapX, [zs] = box.most.Z + gapZ }) do
                        local key = (list == xs and "x" or "z") .. math.floor(at * 50 + 0.5)
                        if not had[key] then
                            had[key] = true
                            table.insert(list, at)
                        end
                    end
                end
                table.sort(zs)
                table.sort(xs)
                for _, z in ipairs(zs) do
                    if z < bed.least.Y or z + long > bed.most.Y - 0.02 then
                        continue
                    end
                    for _, x in ipairs(xs) do
                        if x < bed.least.X or x + wide > bed.most.X - 0.02 then
                            continue
                        end
                        local y, layer = bed.floor, 1
                        for _, box in ipairs(boxes) do
                            if box.most.Y > y - LEVEL and box.most.X > x and box.least.X < x + wide and box.most.Z > z and box.least.Z < z + long then
                                layer = box.most.Y > y + LEVEL and box.layer + 1 or math.max(layer, box.layer + 1)
                                y = math.max(y, box.most.Y)
                            end
                        end
                        if layer > layers and y > limit or best and y > best.y - 0.01 then
                            continue -- not better than what was found: they come from the cabin backwards
                        end
                        local held = y == bed.floor and 1 or 0
                        if held == 0 then
                            for _, box in ipairs(boxes) do
                                if math.abs(box.most.Y - y) < LEVEL then
                                    held += math.max(math.min(box.most.X, x + wide) - math.max(box.least.X, x), 0) * math.max(math.min(box.most.Z, z + long) - math.max(box.least.Z, z), 0) / (wide * long)
                                end
                            end
                        end
                        if held >= SUPPORT then
                            best = { x = x, y = y, z = z, way = way, layer = layer }
                        end
                    end
                end
            end
            if not best then
                left += group.count - number + 1
                break
            end
            local wide, long = best.way[2], best.way[3]
            local low = Vector3.new(best.x, best.y + LIFT, best.z)
            table.insert(boxes, { least = low, most = low + Vector3.new(wide, h, long), layer = best.layer })
            table.insert(slots, { key = group.key, at = CFrame.new(low + Vector3.new(wide, h, long) / 2) * best.way[1], size = Vector3.new(wide, h, long) })
            if os.clock() - since > SLICE then
                task.wait()
                since = os.clock()
            end
        end
    end
    table.sort(slots, function(a, b)
        local p, q = a.at.Y - a.size.Y / 2, b.at.Y - b.size.Y / 2
        return p < q - 0.05 or math.abs(p - q) <= 0.05 and a.at.Z < b.at.Z
    end)
    return slots, left
end

return Pack
