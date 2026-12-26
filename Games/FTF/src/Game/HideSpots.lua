--[[
    Game/HideSpots.lua
    Places to wait in (owner, 2026-12-25: "when its waiting, make it hide somewhere safe bruh instead of just standing
    there"). Once per map, in the background (a few ms a frame): the floors of the map on a grid of GRID studs, every
    storey (a ray down, then on from under each floor it hits), kept where a standing body fits. Vents (Game/NavLinks)
    give a spot in their middle: the beast's body cannot pass the vent blocks (read live: its collision group
    BEAST_BODY collides with VENT, the survivors' does not), so in Blatant a vent is the best place there is.

        HideSpots.ensure(map)                      starts the survey (once per map)
        HideSpots.ready() -> bool, count
        HideSpots.pick(options) -> { spot ... }    best first; spot = { position (floor), vent, score, why }
            options.from      Vector3  your position
            options.beast     Vector3 or nil
            options.near      Vector3 or nil (the next computer: a spot by it makes the trip after the wait short)
            options.vents     true: vents count (Blatant: the flight can hover in one)
            options.avoid     { [key] = until os.clock() }   spots found unsafe a moment ago
    Scoring: far from the beast (at least AWAY studs when any is that far), out of its sight (a ray between the heads),
    walls round it (8 rays at chest height), a roof over it, and not far from you and the next computer.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Facility = require("Game/Facility")
local NavLinks = require("Game/NavLinks")

local Players = game:GetService("Players")

local HideSpots = {}

local GRID = 8 -- studs between columns
local MAX_FLOORS = 6 -- storeys looked at under each column
local BODY = Vector3.new(2, 4.6, 2) -- R6 is 5 tall; from 0.3 over the floor
local SLICE = 0.004 -- s of work a frame
local AWAY = 45 -- studs from the beast a spot should be
local REACH = 170 -- studs from you a spot may be
local LOOKED_AT = 24 -- candidates whose walls / sight are measured

local survey = { map = nil, spots = {}, done = false }

local function params()
    local skip = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player.Character then
            table.insert(skip, player.Character)
        end
    end
    local ray = RaycastParams.new()
    ray.FilterType = Enum.RaycastFilterType.Exclude
    ray.FilterDescendantsInstances = skip
    ray.RespectCanCollide = true
    ray.CollisionGroup = "PLAYERS_BODIES"
    local overlap = OverlapParams.new()
    overlap.FilterType = Enum.RaycastFilterType.Exclude
    overlap.FilterDescendantsInstances = skip
    overlap.RespectCanCollide = true
    overlap.CollisionGroup = "PLAYERS_BODIES"
    return ray, overlap
end

local function key(position)
    return math.floor(position.X) .. "," .. math.floor(position.Y) .. "," .. math.floor(position.Z)
end

function HideSpots.ensure(map)
    if not map or survey.map == map then
        return
    end
    local job = { map = map, spots = {}, done = false }
    survey = job
    task.spawn(function()
        local box = Facility.box(map)
        if not box then
            job.done = true
            return
        end
        local ray, overlap = params()
        local sliceAt = os.clock()
        local depth = box.high.Y - box.low.Y
        for x = box.low.X, box.high.X, GRID do
            for z = box.low.Z, box.high.Z, GRID do
                local top = box.high.Y
                for _ = 1, MAX_FLOORS do
                    local hit = workspace:Raycast(Vector3.new(x, top, z), Vector3.new(0, -depth, 0), ray)
                    if not hit then
                        break
                    end
                    local floor = hit.Position
                    if hit.Normal.Y > 0.7 and #workspace:GetPartBoundsInBox(
                        CFrame.new(floor + Vector3.new(0, 0.3 + BODY.Y / 2, 0)), BODY, overlap) == 0 then
                        table.insert(job.spots, { position = floor, key = key(floor) })
                    end
                    top = floor.Y - 0.05 -- on from just under this floor (a ray starting inside a part does not hit it)
                end
                if os.clock() - sliceAt > SLICE then
                    task.wait()
                    if survey ~= job then
                        return -- another map meanwhile
                    end
                    sliceAt = os.clock()
                end
            end
        end
        job.done = true
    end)
end

function HideSpots.ready()
    return survey.done, #survey.spots
end

local function walls(position, ray)
    local count = 0
    local chest = position + Vector3.new(0, 3, 0)
    for i = 0, 7 do
        local angle = i * math.pi / 4
        if workspace:Raycast(chest, Vector3.new(math.cos(angle), 0, math.sin(angle)) * 10, ray) then
            count += 1
        end
    end
    return count
end

local function vents()
    local list = {}
    for _, item in ipairs(NavLinks.pairs()) do
        if item.kind == "Vent" then
            local a, b = item.ends[1], item.ends[2]
            local middle = (a + b) / 2
            table.insert(list, { position = middle, key = "vent " .. key(middle), vent = true, entries = { a, b } })
        end
    end
    return list
end

function HideSpots.pick(options)
    local from, beast, near = options.from, options.beast, options.near
    local avoid, now = options.avoid or {}, os.clock()
    local ray = params()
    local pool = {}
    local function consider(spot)
        if (avoid[spot.key] or 0) > now then
            return
        end
        local mine = (spot.position - from).Magnitude
        if mine > REACH and not spot.vent then
            return
        end
        local away = beast and (spot.position - beast).Magnitude or 200
        local base = mine * 0.4 + (near and (spot.position - near).Magnitude or mine) * 0.6 - math.min(away, 150) * 0.8
        if away < AWAY then
            base += 400 -- only when nothing else is that far
        end
        if spot.vent then
            base -= 120 -- the beast cannot get in
        end
        table.insert(pool, { spot = spot, base = base, away = away })
    end
    for _, spot in ipairs(survey.spots) do
        consider(spot)
    end
    if options.vents then
        for _, spot in ipairs(vents()) do
            consider(spot)
        end
    end
    table.sort(pool, function(a, b)
        return a.base < b.base
    end)
    local picked = {}
    local eyes = beast and beast + Vector3.new(0, 1.5, 0)
    for i = 1, math.min(LOOKED_AT, #pool) do
        local item = pool[i]
        local spot = item.spot
        local enclosed = spot.vent and 8 or walls(spot.position, ray)
        local roofed = spot.vent or workspace:Raycast(spot.position + Vector3.new(0, 5.5, 0), Vector3.new(0, 40, 0), ray) ~= nil
        local hidden = not eyes or workspace:Raycast(eyes, spot.position + Vector3.new(0, 3, 0) - eyes, ray) ~= nil
        local score = item.base - enclosed * 6 - (roofed and 10 or 0) - (hidden and 40 or 0)
        local why = spot.vent and "in a vent" or ("%s%s, %d studs from the beast"):format(hidden and "out of its sight" or "in the open",
            enclosed >= 4 and ", walled in" or "", math.floor(item.away))
        table.insert(picked, { position = spot.position, key = spot.key, vent = spot.vent, entries = spot.entries,
            score = score, why = why })
    end
    table.sort(picked, function(a, b)
        return a.score < b.score
    end)
    return picked
end

return HideSpots
