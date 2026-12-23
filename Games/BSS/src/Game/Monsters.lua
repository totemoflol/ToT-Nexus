--[[
    Game/Monsters.lua
    Monster lookup in workspace.Monsters.

    Monster models are named like "Vicious Bee (Lvl 7)" or "Ladybug (Lvl 3)".
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Util = require("Core/Util")
local Player = require("Game/Player")

local Monsters = {}

function Monsters.position(monster)
    local part = monster.PrimaryPart
        or monster:FindFirstChild("HumanoidRootPart")
        or monster:FindFirstChild("Torso")
        or monster:FindFirstChildWhichIsA("BasePart")
    return part and part.Position
end

function Monsters.level(monster)
    return Util.parseLevel(monster.Name)
end

function Monsters.alive(monster)
    if not monster.Parent then
        return false
    end
    local humanoid = monster:FindFirstChildOfClass("Humanoid")
    if humanoid then
        return humanoid.Health > 0
    end
    return Monsters.position(monster) ~= nil
end

function Monsters.all()
    local folder = workspace:FindFirstChild("Monsters")
    if not folder then
        return {}
    end
    local list = {}
    for _, monster in ipairs(folder:GetChildren()) do
        if monster:IsA("Model") and Monsters.alive(monster) then
            table.insert(list, monster)
        end
    end
    return list
end

-- Monsters whose name starts with `prefix` and whose level is within [minLevel, maxLevel].
function Monsters.find(prefix, minLevel, maxLevel)
    local found = {}
    for _, monster in ipairs(Monsters.all()) do
        if string.sub(monster.Name, 1, #prefix) == prefix then
            local level = Monsters.level(monster) or 0
            if level >= (minLevel or 0) and level <= (maxLevel or math.huge) then
                table.insert(found, monster)
            end
        end
    end
    return found
end

-- True when the monster's Target value points at the local player: their character, or anything
-- else carrying their name (Atlas compares the names [handler 262 area, original ~36395]).
function Monsters.isTargetingPlayer(monster)
    local target = monster:FindFirstChild("Target")
    local value = target and target.Value
    if not value then
        return false
    end
    return value == Player.character() or (typeof(value) == "Instance" and value.Name == Player.get().Name)
end

-- Monsters within `radius` studs of `position`.
function Monsters.near(position, radius)
    local found = {}
    for _, monster in ipairs(Monsters.all()) do
        local monsterPosition = Monsters.position(monster)
        if monsterPosition and (monsterPosition - position).Magnitude <= radius then
            table.insert(found, monster)
        end
    end
    return found
end

-- Monsters currently chasing the player.
function Monsters.chasingPlayer()
    local found = {}
    for _, monster in ipairs(Monsters.all()) do
        if Monsters.isTargetingPlayer(monster) then
            table.insert(found, monster)
        end
    end
    return found
end

return Monsters
