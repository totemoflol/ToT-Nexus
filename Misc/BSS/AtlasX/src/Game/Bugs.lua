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
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bosses = require("Game/Bosses")

local Bugs = {}

-- The bug types, strongest first.
Bugs.Types = { "Werewolf", "Spider", "Scorpion", "Mantis", "Rhino Beetle", "Ladybug" }

-- { { Name = spawner name, Position = Vector3 }, ... } for one bug type.
function Bugs.spawners(typeName)
    local folder = workspace:FindFirstChild("MonsterSpawners")
    local list = {}
    if not folder then
        return list
    end
    for _, spawner in ipairs(folder:GetChildren()) do
        local kind = spawner:FindFirstChild("MonsterType")
        if kind and kind.Value == typeName and spawner:IsA("BasePart") then
            table.insert(list, { Name = spawner.Name, Position = spawner.Position })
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

-- Status of a bug type: ready when any of its spawners is; otherwise the
-- shortest time left. Returns text, seconds.
function Bugs.status(typeName)
    local soonest = nil
    for _, spawner in ipairs(Bugs.spawners(typeName)) do
        local text, seconds = Bugs.spawnerStatus(spawner)
        if text == Bosses.READY then
            return Bosses.READY, 0
        end
        if seconds and (not soonest or seconds < soonest) then
            soonest = seconds
        end
    end
    if soonest then
        return Bosses.formatSeconds(soonest), soonest
    end
    return "?", nil
end

return Bugs
