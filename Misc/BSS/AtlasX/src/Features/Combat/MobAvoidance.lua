--[[
    Features/Combat/MobAvoidance.lua
    `combat.avoidmobs`: a bug in the field being farmed. The farmer stops
    farming, goes to the middle of the field and jumps until it is dead (the
    bees do the killing; jumping makes most attacks miss). Walking on while
    jumping often ran into the monster.

    Only the field bugs (Game/Bugs.lua types) count: one that is chasing the
    player, or one standing inside the field. Bosses, the Vicious Bee and the
    Ant Challenge have their own features.

    Used by Autofarm: threat(field) is cheap enough to ask while walking,
    fight(field, continue) does the standing and jumping.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Bugs = require("Game/Bugs")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local Input = require("Game/Input")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Player = require("Game/Player")

local MobAvoidance = {}

local FIELD_MARGIN = 10 -- studs round the field that still count as in it
local CENTRE_RADIUS = 6 -- studs from the middle that count as there
local CHASE_RADIUS = 60 -- a chasing bug farther off than this is not waited for
local GIVE_UP = 45 -- seconds of one fight (too high a level to hit, or stuck somewhere)
-- A bug that survived GIVE_UP is too strong for this hive for now: every bug of the same
-- name (type and level) is left alone this long, or until the hive has more bees.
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
        if isFieldBug(monster) and not leftAlone(monster) then
            local at = Monsters.position(monster)
            if at and ((Monsters.isTargetingPlayer(monster) and (at - position).Magnitude <= CHASE_RADIUS)
                or Fields.contains(field, at, FIELD_MARGIN)) then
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

local function fromCentre(centre)
    local position = Player.position()
    if not position then
        return 0
    end
    return (Vector3.new(position.X, 0, position.Z) - Vector3.new(centre.X, 0, centre.Z)).Magnitude
end

-- Goes to the middle of the field and jumps until no bug is left (or GIVE_UP).
-- `continue` returns false when the caller has to stop.
function MobAvoidance.fight(field, continue)
    local centre = Fields.center(field)
    if not centre then
        return
    end
    local started = os.clock()
    local function goToCentre()
        if fromCentre(centre) <= CENTRE_RADIUS then
            return
        end
        Movement.to(centre + Vector3.new(0, 3, 0), {
            mode = Config.get("autofarm.movement"),
            avoid = false,
            fallbackTween = false,
            tolerance = CENTRE_RADIUS - 2,
            timeout = 6,
            shouldContinue = continue,
        })
    end
    local threats = MobAvoidance.threats(field)
    local lastLook = os.clock()
    while #threats > 0 and continue() and Config.get("combat.avoidmobs") and Player.alive() do
        if os.clock() - started > GIVE_UP then
            for _, monster in ipairs(threats) do
                tooStrong[monster.Name] = { untilTime = os.clock() + TOO_STRONG_SECONDS, bees = Hive.beeCount() }
            end
            Logger.warn(("Avoid Mobs: %s survived %d s, too strong for now: ignored for %d minutes"):format(
                threats[1].Name, GIVE_UP, TOO_STRONG_SECONDS // 60))
            break
        end
        goToCentre()
        Input.jump() -- ignored while in the air, so this jumps again on each landing
        task.wait(0.05)
        if os.clock() - lastLook >= CHECK_EVERY then
            lastLook = os.clock()
            threats = MobAvoidance.threats(field)
        end
    end
    lastCheck = -math.huge
end

return MobAvoidance
