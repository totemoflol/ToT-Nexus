--[[
    Features/Combat/MobAvoidance.lua
    `combat.avoidmobs`: a bug in the field being farmed. The farmer stops
    farming and fights it: the bees do the killing while the character keeps
    out of its reach, jumping (Game/Dodge.lua). If the bug wins (health under
    FLEE_HEALTH, or still alive after GIVE_UP while it chases), the character
    flies to a safer field and this one is left for a while (Safety.flee).

    Only the field bugs (Game/Bugs.lua types) count: one that is chasing the
    player, or one standing inside the field. Bosses, the Vicious Bee and the
    Ant Challenge have their own features.

    Used by Autofarm and Puffshrooms: threat(field) is cheap enough to ask while
    walking, fight(field, continue) does the fighting.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Safety = require("Features/Farming/Safety")
local Bugs = require("Game/Bugs")
local Dodge = require("Game/Dodge")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Player = require("Game/Player")

local MobAvoidance = {}

local FIELD_MARGIN = 10 -- studs round the field that still count as in it
local CHASE_RADIUS = 60 -- a chasing bug farther off than this is not waited for
local GIVE_UP = 60 -- seconds of one fight (too high a level to hit, or stuck somewhere)
local FLEE_HEALTH = 0.4 -- of full health: below this a chasing bug has won
-- A bug that survived GIVE_UP without chasing is stuck or out of reach: every bug of the same
-- name (type and level) is left alone this long, or until the hive has more bees. A chasing
-- one is never ignored.
local TOO_STRONG_SECONDS = 600
local CHECK_EVERY = 0.2

local tooStrong = {} -- monster name -> { untilTime, bees }
local lastCheck, lastField, lastAnswer = -math.huge, nil, false

local function isFieldBug(monster)
    for _, typeName in ipairs(Bugs.Types) do
        if string.sub(monster.Name, 1, #typeName) == typeName then
            return true
        end
    end
    return false
end

local function leftAlone(monster)
    local entry = tooStrong[monster.Name]
    if not entry then
        return false
    end
    if os.clock() >= entry.untilTime or Hive.beeCount() > entry.bees then
        tooStrong[monster.Name] = nil
        return false
    end
    return true
end

-- The field bugs the player should deal with now.
function MobAvoidance.threats(field)
    local found = {}
    local position = Player.position()
    if not position then
        return found
    end
    for _, monster in ipairs(Monsters.all()) do
        if isFieldBug(monster) then
            local at = Monsters.position(monster)
            if at and ((Monsters.isTargetingPlayer(monster) and (at - position).Magnitude <= CHASE_RADIUS)
                or (not leftAlone(monster) and Fields.contains(field, at, FIELD_MARGIN))) then
                table.insert(found, monster)
            end
        end
    end
    return found
end

-- True when a fight is due (asked often: the answer is kept for CHECK_EVERY).
function MobAvoidance.threat(field)
    if not Config.get("combat.avoidmobs") then
        return false
    end
    if field ~= lastField or os.clock() - lastCheck >= CHECK_EVERY then
        lastField, lastCheck = field, os.clock()
        lastAnswer = #MobAvoidance.threats(field) > 0
    end
    return lastAnswer
end

local function chasing(threats)
    for _, monster in ipairs(threats) do
        if Monsters.isTargetingPlayer(monster) then
            return monster
        end
    end
    return nil
end

local function positions(threats)
    local list = {}
    for _, monster in ipairs(threats) do
        local at = Monsters.position(monster)
        if at then
            table.insert(list, at)
        end
    end
    return list
end

-- The bug won: leaves `field` and flies to a safer one. False when there is none (or Leave
-- Dangerous Fields is off).
local function escape(field, name, continue)
    Safety.flee(field)
    local away = Safety.avoided(field) and Safety.substitute(field)
    if not away or away == field then
        return false
    end
    Logger.warn(("Avoid Mobs: %s is winning; leaving %s for %s"):format(name, field, away))
    local centre = Fields.center(away)
    if centre then
        Movement.to(centre + Vector3.new(0, 3, 0), {
            mode = "Tween", -- flying: nothing on the ground reaches the character
            tolerance = 8,
            label = away,
            shouldContinue = continue,
        })
    end
    return true
end

-- Fights the bugs in `field` until none is left, they win (escape) or GIVE_UP.
-- `continue` returns false when the caller has to stop.
function MobAvoidance.fight(field, continue)
    local area = Dodge.fieldArea(field)
    if not area then
        return
    end
    local started = os.clock()
    local state = {}
    local threats = MobAvoidance.threats(field)
    local lastLook = os.clock()
    local cornered = false -- nowhere safer to go: keep dodging
    local last = threats[1] and threats[1].Name or "the bug"
    while #threats > 0 and continue() and Config.get("combat.avoidmobs") and Player.alive() do
        last = threats[1].Name
        local chaser = chasing(threats)
        local tooLong = os.clock() - started > GIVE_UP
        if chaser and not cornered and (tooLong or Player.healthShare() < FLEE_HEALTH) then
            Dodge.stop(state)
            if escape(field, chaser.Name, continue) then
                lastCheck = -math.huge
                return
            end
            cornered = true
        elseif not chaser and tooLong then
            for _, monster in ipairs(threats) do
                tooStrong[monster.Name] = { untilTime = os.clock() + TOO_STRONG_SECONDS, bees = Hive.beeCount() }
            end
            Logger.warn(("Avoid Mobs: %s survived %d s out of reach: ignored for %d minutes"):format(
                last, GIVE_UP, TOO_STRONG_SECONDS // 60))
            break
        end
        Dodge.step(state, positions(threats), area)
        task.wait(0.05)
        if os.clock() - lastLook >= CHECK_EVERY then
            lastLook = os.clock()
            threats = MobAvoidance.threats(field)
        end
    end
    Dodge.stop(state)
    if not Player.alive() then
        Safety.flee(field)
        Logger.warn(("Avoid Mobs: died fighting %s in %s%s"):format(last, field,
            Safety.avoided(field) and "; farming another field for a while" or ""))
    end
    lastCheck = -math.huge
end

return MobAvoidance
