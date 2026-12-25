--[[
    Features/Farming/Safety.lua
    Fields Autofarm keeps out of (Safety.avoided):
      * the Mountain Top Field while the Mondo Chick is up, unless the player hunts it;
      * a field with a Vicious Bee that has hurt the character, until it is gone; one that is hunted only until the
        character has healed (HEALED), or while the hunter leaves it alone (Safety.leaveBee);
      * a field whose mob is winning a fight, for FLEE_SECONDS: long enough to heal, then it is farmed
        again (`autofarm.leavedanger`, Safety.flee).
    Dying in a field does NOT close it, however often (owner, 2026-12-24).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local Monsters = require("Game/Monsters")
local Player = require("Game/Player")

local Safety = {}

local FLEE_SECONDS = 60

local fled = {} -- field -> os.clock() until which it is left alone

local beesAt, bees = -math.huge, 0
local function beeCount()
    if os.clock() - beesAt >= 5 then -- asked often; reading the hive costs
        beesAt, bees = os.clock(), Hive.beeCount()
    end
    return bees
end

-- A mob in `field` is winning: stay away until the character has healed.
function Safety.flee(field)
    if field then
        fled[field] = os.clock() + FLEE_SECONDS
    end
end

local function fledFrom(field)
    return Config.get("autofarm.leavedanger") == true and (fled[field] or 0) > os.clock()
end

-- The Mondo Chick stands on the Mountain Top Field for a quarter of an hour every hour and kills whoever
-- farms there, unless the player hunts it.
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

-- A Vicious Bee stays in the field it came to, and each of its thorns takes a third of the health (level 8, seen on
-- the Mountain Top: dead twice within a minute, a bag of 640k with it). It chases nobody, so it is no field bug. A hive
-- it cannot hurt farms on beside it.
local VICIOUS = { Data.Monsters.Vicious, Data.Monsters.GiftedVicious }
local HURT = 0.7 -- of full health
local HEALED = 0.9
local LOOK_SECONDS = 0.5
local MARGIN = 10 -- studs round the field that still count as in it
local lookedAt, vicious = -math.huge, {}
local stung = Util.instanceMap() -- the ones that have hurt the character
local leftUntil = Util.instanceMap() -- the ones the hunter leaves alone -> os.clock()

-- The hunter gives up on this one for `seconds`: until then it counts like one nobody hunts.
function Safety.leaveBee(monster, seconds)
    stung[monster], leftUntil[monster] = true, os.clock() + seconds
end

local function hunted(monster)
    if Config.get("combat.killvicious") ~= true or (leftUntil[monster] or 0) > os.clock() then
        return false
    end
    local level = Monsters.level(monster) or 0
    local plain = string.sub(monster.Name, 1, #Data.Monsters.Vicious) == Data.Monsters.Vicious
    return level >= Config.get("combat.viciousmin") and level <= Config.get("combat.viciousmax")
        and not (plain and Config.get("combat.giftedvicious") == true)
end

local function viciousBee(field)
    if os.clock() - lookedAt >= LOOK_SECONDS then
        lookedAt, vicious = os.clock(), {}
        for _, name in ipairs(VICIOUS) do
            for _, monster in ipairs(Monsters.find(name)) do
                table.insert(vicious, monster)
            end
        end
    end
    for _, monster in ipairs(vicious) do
        local at = monster.Parent and Monsters.position(monster)
        if at and Fields.contains(field, at, MARGIN) then
            local humanoid = Player.humanoid()
            if not stung[monster] and humanoid and humanoid.Health < humanoid.MaxHealth * HURT and Fields.contains(field, Player.position(), MARGIN) then
                stung[monster] = true
                Logger.info(("%s hurts you: staying off the %s until %s"):format(monster.Name, field, hunted(monster) and "you have healed" or "it is gone"))
            end
            if stung[monster] and (not hunted(monster) or Player.healthShare() < HEALED) then
                return true
            end
        end
    end
    return false
end

function Safety.avoided(field)
    return fledFrom(field) or occupied(field) or viciousBee(field)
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

-- Data.bestField that keeps out of trouble. Right after a lost fight the other fields with strong
-- monsters are left out as well.
function Safety.bestField(color, bees)
    local weak = false
    for name in pairs(fled) do
        weak = weak or fledFrom(name)
    end
    if not weak then
        return Data.bestField(color, bees, Safety.avoided) or Data.bestField(nil, bees, Safety.avoided)
    end
    return Data.bestField(color, bees, risky) or Data.bestField(nil, bees, risky)
        or Data.bestField(nil, bees, Safety.avoided)
end

-- The field to farm instead of an avoided one. Of any colour: it is where a character with little health
-- flies to, and the next field of the same colour may have a mob as well (it died of that offline).
function Safety.substitute(field)
    return Safety.bestField(nil, Hive.beeCount()) or field
end

return Safety
