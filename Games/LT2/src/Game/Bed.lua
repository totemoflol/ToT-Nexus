--[[
    Game/Bed.lua
    Where a truck or trailer can be loaded, worked out from its parts, so that it fits every vehicle.

        Bed.of(vehicle) -> bed or nil       as it stands now (an open tailgate counts)
        Bed.like(vehicle)                   the same, remembered by the vehicle's name: good enough to tell what lies in it
            bed = { least = Vector2, most = Vector2 (x and z), floor, rim (top of its walls), blocks = { { least, most }, ... } (wheel arches) }
            all in Bed.frame(vehicle)
        Bed.bounds(cframe, size) -> least, most      the box round a turned box

    Pickup1_Vehicle, read live 2026-12-26: 9.4 x 17.7 studs behind the cabin, floor 0.7 and walls to 2.9 above its main part, arches 1.3 high over the back
    wheels. How: every solid part becomes the box round it; the largest even area is the floor; from its middle outwards until most of a strip is
    wall or has no floor any more.
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local CELL = 0.5 -- studs, to find the floor
local COARSE, STEP = 0.6, 0.05 -- studs, to find its edges
local SAMPLE = 0.4
local EVEN = 0.12 -- studs up or down that are still the same floor
local MOSTLY = 0.6 -- share of a strip that has to be blocked to be the end
local WALL = 1.5 -- studs past the edge where walls are looked for

local Bed = {}

function Bed.bounds(frame, size)
    local x, y, z = frame.XVector * size.X, frame.YVector * size.Y, frame.ZVector * size.Z
    local half = Vector3.new(math.abs(x.X) + math.abs(y.X) + math.abs(z.X), math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y), math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z)) / 2
    return frame.Position - half, frame.Position + half
end

function Bed.frame(vehicle)
    local main = vehicle:FindFirstChild("Main") or vehicle.PrimaryPart
    return main and main.CFrame or vehicle:GetPivot()
end

local function height(boxes, x, z)
    local top = -math.huge
    for _, box in ipairs(boxes) do
        if x > box.least.X and x < box.most.X and z > box.least.Z and z < box.most.Z and box.most.Y > top then
            top = box.most.Y
        end
    end
    return top
end

-- The largest even area: its height and a point well inside it.
local function findFloor(boxes, least, most)
    local wide, long = math.ceil((most.X - least.X) / CELL), math.ceil((most.Z - least.Z) / CELL)
    local tops, seen = {}, {}
    for cell = 0, wide * long - 1 do
        tops[cell] = -math.huge
    end
    for _, box in ipairs(boxes) do -- the cells whose middle it covers
        for i = math.max(math.ceil((box.least.X - least.X) / CELL - 0.5), 0), math.min(math.floor((box.most.X - least.X) / CELL - 0.5), wide - 1) do
            for j = math.max(math.ceil((box.least.Z - least.Z) / CELL - 0.5), 0), math.min(math.floor((box.most.Z - least.Z) / CELL - 0.5), long - 1) do
                tops[i * long + j] = math.max(tops[i * long + j], box.most.Y)
            end
        end
    end
    local best = nil
    for start = 0, wide * long - 1 do
        if not seen[start] and tops[start] > -math.huge then
            local level, queue, index = tops[start], { start }, 1
            seen[start] = true
            while queue[index] do
                local cell = queue[index]
                index += 1
                local i, j = cell // long, cell % long
                for _, near in ipairs({ i > 0 and cell - long, i < wide - 1 and cell + long, j > 0 and cell - 1, j < long - 1 and cell + 1 }) do
                    if near and not seen[near] and math.abs(tops[near] - level) < EVEN then
                        seen[near] = true
                        table.insert(queue, near)
                    end
                end
            end
            if not best or #queue > #best.cells then
                best = { cells = queue, level = level }
            end
        end
    end
    if not best then
        return nil
    end
    local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
    for _, cell in ipairs(best.cells) do
        local x, z = least.X + (cell // long + 0.5) * CELL, least.Z + (cell % long + 0.5) * CELL
        x0, x1, z0, z1 = math.min(x0, x), math.max(x1, x), math.min(z0, z), math.max(z1, z)
    end
    return best.level, x0, x1, z0, z1
end

local function make(vehicle)
    local frame = Bed.frame(vehicle)
    local boxes, least, most = {}, Vector3.one * math.huge, Vector3.one * -math.huge
    for _, part in ipairs(vehicle:GetDescendants()) do
        if part:IsA("BasePart") and part.CanCollide then
            local low, high = Bed.bounds(frame:ToObjectSpace(part.CFrame), part.Size)
            table.insert(boxes, { least = low, most = high })
            least, most = least:Min(low), most:Max(high)
        end
    end
    if #boxes == 0 then
        return nil
    end
    local floor, x0, x1, z0, z1 = findFloor(boxes, least, most)
    if not floor then
        return nil
    end
    -- true: the strip is wall, or the floor has ended
    local function ends(across, at, from, to)
        local blocked, count = 0, 0
        for other = from, to, SAMPLE do
            local top = across and height(boxes, at, other) or not across and height(boxes, other, at)
            count += 1
            blocked += math.abs(top - floor) > EVEN and 1 or 0
        end
        return count == 0 or blocked / count >= MOSTLY
    end
    local function edge(across, at, step, from, to)
        for _, stride in ipairs({ COARSE, STEP }) do
            while not ends(across, at + step * stride, from, to) do
                at += step * stride
            end
        end
        return at
    end
    local midX, midZ = (x0 + x1) / 2, (z0 + z1) / 2
    local left, right = edge(true, midX, -1, z0, z1), edge(true, midX, 1, z0, z1)
    local front, back = edge(false, midZ, -1, left + 0.1, right - 0.1), edge(false, midZ, 1, left + 0.1, right - 0.1)
    if right - left < 1 or back - front < 1 then
        return nil
    end
    local blocks, walls = {}, {}
    for _, box in ipairs(boxes) do
        if box.most.Y > floor + EVEN and box.most.X > left - WALL and box.least.X < right + WALL and box.most.Z > front and box.least.Z < back then
            if box.most.X > left + STEP and box.least.X < right - STEP and box.most.Z > front + STEP and box.least.Z < back - STEP then
                table.insert(blocks, box)
            end
            if box.most.X <= left + 0.3 or box.least.X >= right - 0.3 then
                table.insert(walls, box.most.Y)
            end
        end
    end
    local rim = floor
    for _, top in ipairs(walls) do
        rim = math.max(rim, top)
    end
    return { least = Vector2.new(left, front), most = Vector2.new(right, back), floor = floor, rim = rim, blocks = blocks }
end

local remembered = {}

function Bed.of(vehicle)
    local bed = make(vehicle)
    remembered[vehicle.Name] = bed or false
    return bed
end

function Bed.like(vehicle)
    if remembered[vehicle.Name] == nil then
        Bed.of(vehicle)
    end
    return remembered[vehicle.Name] or nil
end

return Bed
