--[[
    Game/Bugs.lua
    The bug spawners (workspace.MonsterSpawners) and their timers, read the
    same way as the boss timers (Game/Bosses.lua): each spawner carries a
    TimerGui > TimerLabel that the game fills in itself. The label shows
    "Ladybug: 3:21" while the spawner is cooling down and is hidden when the
    bug is ready to spawn.

    Spawners are grouped by their MonsterType value (several spawners can
    make the same bug, for example four Ladybug bushes). Bugs.Types lists
    the bugs strongest first (longest respawn first).

    A spawner stands in (or right beside) a field, so it needs the field's
    bee count to be reached: a hive with fewer bees is sent back at the gate.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bosses = require("Game/Bosses")
local Data = require("Game/Data")
local Fields = require("Game/Fields")

local Bugs = {}

-- The bug types, strongest first.
Bugs.Types = { "Werewolf", "Spider", "Scorpion", "Mantis", "Rhino Beetle", "Ladybug" }

local FIELD_MARGIN = 20 -- studs round a field whose bugs still belong to it (the caves)
local beesAt = {} -- spawner name -> bees needed to get there (they do not move)

local function beesNeeded(spawner)
    local needed = beesAt[spawner.Name]
    if needed == nil then
        needed = 0
        for field, info in pairs(Data.FieldInfo) do
            if info.bees > needed and Fields.contains(field, spawner.Position, FIELD_MARGIN) then
                needed = info.bees
            end
        end
        beesAt[spawner.Name] = needed
    end
    return needed
end

-- True when a hive of `bees` bees can get to the spawner (0 = not known yet: try).
function Bugs.reachable(spawner, bees)
    return bees <= 0 or spawner.Bees <= bees
end

-- { { Name = spawner name, Position = Vector3, Bees = needed }, ... } for one bug type.
function Bugs.spawners(typeName)
    local folder = workspace:FindFirstChild("MonsterSpawners")
    local list = {}
    if not folder then
        return list
    end
    for _, spawner in ipairs(folder:GetChildren()) do
        local kind = spawner:FindFirstChild("MonsterType")
        if kind and kind.Value == typeName and spawner:IsA("BasePart") then
            table.insert(list, { Name = spawner.Name, Type = typeName, Position = spawner.Position, Bees = beesNeeded(spawner) })
        end
    end
    return list
end

-- Status of one spawner: text ("4m 05s", Bosses.READY or "?") and seconds
-- left (0 when ready, nil when unknown).
function Bugs.spawnerStatus(spawner)
    return Bosses.status({ Spawner = spawner.Name, Attachment = "TimerAttachment" })
end

function Bugs.isReady(spawner)
    return Bugs.spawnerStatus(spawner) == Bosses.READY
end

-- Status of a bug type for a hive of `bees` bees: how many of its reachable spawners are
-- ready ("Ready 2/4"), else the shortest time left, or "15 bees" when none can be reached.
-- Returns text, seconds (0 = ready, nil = unknown or locked).
function Bugs.status(typeName, bees)
    local soonest, needed = nil, nil
    local reachable, ready = 0, 0
    for _, spawner in ipairs(Bugs.spawners(typeName)) do
        if Bugs.reachable(spawner, bees or 0) then
            reachable += 1
            local text, seconds = Bugs.spawnerStatus(spawner)
            if text == Bosses.READY then
                ready += 1
            elseif seconds and (not soonest or seconds < soonest) then
                soonest = seconds
            end
        else
            needed = math.min(needed or spawner.Bees, spawner.Bees)
        end
    end
    if ready > 0 then
        return reachable > 1 and ("%s %d/%d"):format(Bosses.READY, ready, reachable) or Bosses.READY, 0
    end
    if soonest then
        return Bosses.formatSeconds(soonest), soonest
    end
    if reachable == 0 and needed then
        return ("%d bees"):format(needed), nil
    end
    return "?", nil
end

return Bugs
