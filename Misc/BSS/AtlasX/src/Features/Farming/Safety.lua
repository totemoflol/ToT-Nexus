--[[
    Features/Farming/Safety.lua
    Leaves a field the hive is too weak for (`autofarm.leavedanger`). Monsters there can kill a small
    account in seconds, over and over. After DEATHS deaths in one field within WINDOW seconds the field
    is avoided for AVOID seconds: quest tasks for it are passed over, "Farm best field" skips it, and if
    it is the chosen field the best other one is farmed instead. Then it is tried again.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local Player = require("Game/Player")

local Safety = {}

local DEATHS = 2
local WINDOW = 240
local AVOID = 900
local HURT_BELOW = 60 -- a death after being this hurt is a monster's; a reset goes from full health to none

local recent = {} -- field -> times of the last deaths there
local avoidUntil = {} -- field -> os.clock() until which it is left alone

-- Records a death in `field`; true when that makes the field avoided.
function Safety.note(field, now)
    local list = recent[field] or {}
    recent[field] = list
    table.insert(list, now)
    while list[1] and now - list[1] > WINDOW do
        table.remove(list, 1)
    end
    if #list < DEATHS then
        return false
    end
    recent[field] = nil
    avoidUntil[field] = now + AVOID
    return true
end

function Safety.avoided(field)
    if not Config.get("autofarm.leavedanger") then
        return false
    end
    return (avoidUntil[field] or 0) > os.clock()
end

-- Not worth fleeing into: fields whose monsters kill a small hive just as fast.
local STRONG_MONSTERS = { "Spider", "Mantis", "Scorpion", "Werewolf" }

local function risky(field)
    if Safety.avoided(field) or field == "Stump Field" then
        return true
    end
    for _, monster in ipairs(STRONG_MONSTERS) do
        if table.find(Data.MonsterFields[monster] or {}, field) then
            return true
        end
    end
    return false
end

-- Data.bestField that keeps out of trouble. Once the hive has shown it is too weak for one field,
-- the other fields with strong monsters are left out as well.
function Safety.bestField(color, bees)
    local weak = false
    for name in pairs(avoidUntil) do
        weak = weak or Safety.avoided(name)
    end
    if not weak then
        return Data.bestField(color, bees) or Data.bestField(nil, bees)
    end
    return Data.bestField(color, bees, risky) or Data.bestField(nil, bees, risky)
        or Data.bestField(nil, bees, Safety.avoided)
end

-- The field to farm instead of an avoided one.
function Safety.substitute(field)
    return Safety.bestField(nil, Hive.beeCount()) or field
end

function Safety.clear()
    recent = {}
    avoidUntil = {}
end

local lastField, lastHealth, dead = nil, 100, false

local function watch()
    local humanoid = Player.humanoid()
    local health = humanoid and humanoid.Health or 0
    if health > 0 then
        dead = false
        lastHealth = health
        local position = Player.position()
        lastField = position and Fields.at(position) or nil
    elseif not dead then
        dead = true
        if lastField and lastHealth < HURT_BELOW and Safety.note(lastField, os.clock()) then
            Logger.warn(("Died %d times in %s; leaving it for %d minutes"):format(DEATHS, lastField, AVOID // 60))
        end
    end
end

function Safety.init()
    Binder.toggle("autofarm.leavedanger", function()
        TaskManager:Loop("autofarm.leavedanger", 0.25, watch)
    end, function()
        TaskManager:Cancel("autofarm.leavedanger")
    end, { automation = false })
end

return Safety
