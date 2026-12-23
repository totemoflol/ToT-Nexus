--[[
    Features/Farming/Safety.lua
    Leaves a field the hive is too weak for (`autofarm.leavedanger`). Monsters there can kill a small
    account in seconds, over and over. After DEATHS deaths in one field within WINDOW seconds the field
    is avoided for AVOID seconds: quest tasks for it are passed over, "Farm best field" skips it, and if
    it is the chosen field the best other one is farmed instead. Then it is tried again. A mob that wins
    a fight (Avoid Mobs, Kill <mob>) gets its field left at once (Safety.flee), for FLEE_SECONDS or
    until the hive has more bees.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local Monsters = require("Game/Monsters")
local Player = require("Game/Player")

local Safety = {}

local DEATHS = 2
local WINDOW = 240
local AVOID = 900
local HURT_BELOW = 60 -- a death after being this hurt is a monster's; a reset goes from full health to none
local HURT_CHASED = 95 -- ...or any hurt at all with a mob after the player a moment before
local FLEE_SECONDS = 1800 -- a field whose mob won a fight

local recent = {} -- field -> times of the last deaths there
local avoidUntil = {} -- field -> os.clock() until which it is left alone
local fled = {} -- field -> { untilTime, bees }

local beesAt, bees = -math.huge, 0
local function beeCount()
    if os.clock() - beesAt >= 5 then -- asked often; reading the hive costs
        beesAt, bees = os.clock(), Hive.beeCount()
    end
    return bees
end

-- A mob in `field` won a fight: leave it, until the hive has more bees or FLEE_SECONDS pass.
function Safety.flee(field)
    if field then
        fled[field] = { untilTime = os.clock() + FLEE_SECONDS, bees = beeCount() }
    end
end

local function fledFrom(field)
    local entry = fled[field]
    if not entry then
        return false
    end
    if os.clock() >= entry.untilTime or beeCount() > entry.bees then
        fled[field] = nil
        return false
    end
    return true
end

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

-- The Mondo Chick stands on the Mountain Top Field for a quarter of an hour every hour and kills whoever
-- farms there; not waited for two deaths (and two bags), unless the player hunts it.
local MONDO_FIELD = "Mountain Top Field"
local mondoAt, mondoUp = -math.huge, false
local function mondoChick()
    if os.clock() - mondoAt >= 2 then
        local up = #Monsters.find("Mondo Chick") > 0
        if up and not mondoUp and beeCount() >= Data.FieldInfo[MONDO_FIELD].bees then
            Logger.info("The Mondo Chick is up: staying off the Mountain Top Field")
        end
        mondoAt, mondoUp = os.clock(), up
    end
    return mondoUp and Config.get("combat.killmondochick") ~= true
end

local function occupied(field)
    return field == MONDO_FIELD and mondoChick()
end

function Safety.avoided(field)
    if not Config.get("autofarm.leavedanger") then
        return false
    end
    return (avoidUntil[field] or 0) > os.clock() or fledFrom(field) or occupied(field)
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
    for _, list in ipairs({ avoidUntil, fled }) do
        for name in pairs(list) do
            weak = weak or (Safety.avoided(name) and not occupied(name))
        end
    end
    if not weak then
        return Data.bestField(color, bees, Safety.avoided) or Data.bestField(nil, bees, Safety.avoided)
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
    fled = {}
end

local lastField, lastHealth, chasedAt, dead = nil, 100, -math.huge, false

local function watch()
    local humanoid = Player.humanoid()
    local health = humanoid and humanoid.Health or 0
    if health > 0 then
        dead = false
        lastHealth = health
        local position = Player.position()
        lastField = position and Fields.at(position) or nil
        if #Monsters.chasingPlayer() > 0 then
            chasedAt = os.clock()
        end
    elseif not dead then
        dead = true
        local byMob = lastHealth < HURT_BELOW or (os.clock() - chasedAt < 1 and lastHealth < HURT_CHASED)
        if lastField and byMob and Safety.note(lastField, os.clock()) then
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
