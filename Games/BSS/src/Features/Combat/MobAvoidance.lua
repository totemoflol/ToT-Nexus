--[[
    Features/Combat/MobAvoidance.lua
    `combat.avoidmobs`: a bug in the field being farmed. The farmer stops
    farming and fights it: the bees do the killing while the character stands
    still in the middle of the field, jumping (Game/Dodge.lua). If the bug wins (health under
    FLEE_HEALTH, or still alive after GIVE_UP while it chases), the character
    flies to a safer field and comes back a minute later (Safety.flee). Dying does not close the field.

    A fight starts by flying to the middle of the field (or right
    beside it when a mob stands there), over any mob in the way, so the character never ends up inside one.

    Only the field bugs (Game/Bugs.lua types) count: one that is chasing the
    player, or one standing inside the field. Bosses, the Vicious Bee and the
    Ant Challenge have their own features.

    Used by Autofarm and Puffshrooms: threat(field) is cheap enough to ask while
    walking, fight(field, continue) does the fighting.

    Experimental (test build only, Configuration/Beta; owner 2026-12-26: "sometimes the mobs get stuck, reenter field after
    20s if the mobs dont die ... or just check if its getting hit"):
      Re-enter When A Mob Is Stuck (combat.unstickmobs): a fight that is UNSTICK_AFTER old while no bug lost health for
        NO_HITS (it is not being hit, so it is not a slow kill of a weak hive) and none came within REACH for as long (one
        that comes at the player is not stuck) flies out of the field, OUT studs beyond its edge
        on the far side from the bug, and back to the middle (MobAvoidance.reenter), at most UNSTICK_TRIES times for that bug in all (`trips`);
        only then does the old rule leave a bug that cannot reach the player alone.
      Stay For Drops (combat.staydrops): after the fight the tokens lying where the bugs went are picked up (Features/Combat/Loot).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Pace = require("Core/Pace")
local Loot = require("Features/Combat/Loot")
local FarmState = require("Features/Farming/FarmState")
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
-- A bug out of reach (it stops at the edge of its own area, its Target going on and off: seen on a
-- Werewolf 28 studs from the middle of Pumpkin Patch): every bug of the same name (type and level)
-- is left alone this long, until the hive has more bees, or until it does come into REACH.
local TOO_STRONG_SECONDS = 600
local REACH = 22 -- a bug this close (flat) can get at the player; one that stays farther off cannot
local STALLED = 15 -- seconds with no bug in REACH and none losing health: nothing comes of this fight
local CHECK_EVERY = 0.2
local OVER = 25 -- studs up for a flight that would otherwise go through a mob
local TOUCH = 14 -- a flight passing this close to a mob (on the ground plane) goes through it
local UNSTICK_AFTER = 20 -- s of a fight without the bugs dying...
local NO_HITS = 6 -- ...and this long without any of them losing health: stuck, out of the field and back in
local UNSTICK_TRIES = 2 -- times a fight
local OUT = 45 -- studs beyond the edge of the field
local OUT_WAIT = 3 -- s out there, for the bug to go back or away

local tooStrong = {} -- monster name -> { untilTime, bees }
local trips = {} -- monster name -> { count, untilTime }: trips out and back in for it; a stuck bug gets UNSTICK_TRIES in all, not a fight
local lastCheck, lastField, lastAnswer = -math.huge, nil, false

local function isFieldBug(monster)
    for _, typeName in ipairs(Bugs.Types) do
        if string.sub(monster.Name, 1, #typeName) == typeName then
            return true
        end
    end
    return false
end

local function flatDistance(a, b)
    return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function leftAlone(monster, at, position)
    local entry = tooStrong[monster.Name]
    if not entry then
        return false
    end
    local reaches = Monsters.isTargetingPlayer(monster) and flatDistance(at, position) <= REACH
    if reaches or os.clock() >= entry.untilTime or Hive.beeCount() > entry.bees then
        tooStrong[monster.Name] = nil
        return false
    end
    return true
end

-- The field bugs the player should deal with now.
function MobAvoidance.threats(field, ignoredToo)
    local found = {}
    local position = Player.position()
    if not position then
        return found
    end
    for _, monster in ipairs(Monsters.all()) do
        if isFieldBug(monster) then
            local at = Monsters.position(monster)
            if at and (ignoredToo or not leftAlone(monster, at, position))
                and ((Monsters.isTargetingPlayer(monster) and (at - position).Magnitude <= CHASE_RADIUS)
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

-- True when a bug is close enough to get at the player.
local function inReach(threats)
    local position = Player.position()
    for _, at in ipairs(position and positions(threats) or {}) do
        if flatDistance(at, position) <= REACH then
            return true
        end
    end
    return false
end

-- Health of all of them together.
local function healthOf(threats)
    local total = 0
    for _, monster in ipairs(threats) do
        local humanoid = monster:FindFirstChildOfClass("Humanoid")
        total += humanoid and humanoid.Health or 0
    end
    return total
end

--[[
    Flies to the middle of `field`, or right beside it when a mob stands there, going up
    and over when the straight way runs through one. Returns what Movement.to does.
]]
function MobAvoidance.flyToMiddle(field, continue, label)
    local area, centre, here = Dodge.fieldArea(field), Fields.center(field), Player.position()
    if not (area and centre and here) then
        return false, "no field"
    end
    local mobs = positions(MobAvoidance.threats(field, true))
    local x, z = Dodge.safeSpot(area, mobs)
    local spot = Vector3.new(x, centre.Y + 3, z)
    if (Vector3.new(x, here.Y, z) - here).Magnitude <= 6 then
        return true
    end
    local function fly(target, extra)
        local options = { mode = "Tween", tolerance = 4, shouldContinue = continue }
        for key, value in pairs(extra or {}) do
            options[key] = value
        end
        return Movement.to(target, options)
    end
    if Dodge.crosses(here, spot, mobs, TOUCH) then
        local height = math.max(here.Y, spot.Y) + OVER
        local ok, reason = fly(Vector3.new(here.X, height, here.Z), { direct = true, avoid = false })
        if ok then
            ok, reason = fly(Vector3.new(x, height, z))
        end
        if not ok then
            return false, reason
        end
    end
    return fly(spot, { label = label })
end

--[[
    Out of `field` and back in: OUT studs beyond its edge on the far side from the bugs at `mobs` (list of Vector3), a moment
    there, then the middle again (a stuck bug goes back to its spawn or comes out anew). Returns what flyToMiddle does.
]]
function MobAvoidance.reenter(field, mobs, continue)
    local centre, size = Fields.center(field), Fields.size(field)
    if not centre then
        return false, "no field"
    end
    local sum = Vector3.zero
    for _, at in ipairs(mobs or {}) do
        sum += at
    end
    local from = #(mobs or {}) > 0 and sum / #mobs or centre
    local away = Vector3.new(centre.X - from.X, 0, centre.Z - from.Z)
    away = away.Magnitude > 1 and away.Unit or Vector3.new(1, 0, 0)
    local reach = (size and math.max(size.X, size.Z) / 2 or 40) + OUT
    local ok, reason = Movement.to(centre + away * reach + Vector3.new(0, 3, 0), {
        mode = "Tween",
        tolerance = 8,
        shouldContinue = continue,
        label = "out of " .. field,
    })
    if not ok then
        return false, reason
    end
    local left = Pace.clock()
    while Pace.clock() - left < OUT_WAIT and continue() do
        task.wait(0.2)
    end
    return MobAvoidance.flyToMiddle(field, continue, "back into " .. field)
end

-- The bug won: leaves `field` and flies to a safer one. False when there is none (or Leave
-- Dangerous Fields is off).
local function escape(field, name, continue)
    Safety.flee(field)
    local away = Safety.avoided(field) and Safety.substitute(field)
    if not away or away == field then
        return false
    end
    Logger.warn(("Field mobs: %s is winning; off to %s for a minute, then back to %s"):format(name, away, field))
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

-- Runs `fight` with trips to the hive held off: a mob despawns when the player leaves.
function MobAvoidance.stay(source, fight, ...)
    FarmState.setNoConvert(source, true)
    local ok, problem = pcall(fight, ...)
    FarmState.setNoConvert(source, false)
    if not ok then
        error(problem, 0)
    end
end

-- Fights the bugs in `field` until none is left, they win (escape) or GIVE_UP.
-- `continue` returns false when the caller has to stop.
local function fightIn(field, continue)
    local area = Dodge.centreArea(field)
    if not area then
        return
    end
    local started = os.clock()
    local state = {}
    if #MobAvoidance.threats(field) > 0 then
        MobAvoidance.flyToMiddle(field, continue, "the middle of " .. field)
    end
    local threats = MobAvoidance.threats(field)
    local lastLook = os.clock()
    local lastReach, lastProgress = os.clock(), os.clock()
    local health, count = healthOf(threats), #threats
    local cornered = false -- nowhere safer to go: keep fighting
    local last = threats[1] and threats[1].Name or "the bug"
    local unstick = Config.get("combat.unstickmobs") == true -- experimental: off in the normal build
    local roundStart, lastHit = os.clock(), os.clock() -- this round of the fight, the last time a bug lost health
    local function tripsSoFar(list)
        local most = 0
        for _, monster in ipairs(list) do
            local entry = trips[monster.Name]
            if entry and os.clock() < entry.untilTime then
                most = math.max(most, entry.count)
            end
        end
        return most
    end
    local tries = tripsSoFar(threats)
    local hitAtAll = false -- a bug that only went away (never hit) left nothing to pick up
    local seenAt = {} -- bug -> where it was last seen: the drops lie there
    local function remember(list)
        for _, monster in ipairs(list) do
            seenAt[monster] = Monsters.position(monster) or seenAt[monster]
        end
    end
    remember(threats)
    while #threats > 0 and continue() and Config.get("combat.avoidmobs") and Player.alive() do
        last = threats[1].Name
        local chaser = chasing(threats)
        local tooLong = os.clock() - started > GIVE_UP
        if chaser and not cornered and ((tooLong and os.clock() - lastReach <= STALLED) or Player.healthShare() < FLEE_HEALTH) then
            Dodge.stop(state)
            if escape(field, chaser.Name, continue) then
                lastCheck = -math.huge
                return
            end
            cornered = true
        elseif unstick and tries < UNSTICK_TRIES and os.clock() - roundStart >= UNSTICK_AFTER and os.clock() - lastHit >= NO_HITS
            and os.clock() - lastReach >= NO_HITS then -- one that comes at the player is not stuck
            tries += 1
            for _, monster in ipairs(threats) do
                trips[monster.Name] = { count = tries, untilTime = os.clock() + TOO_STRONG_SECONDS }
            end
            Dodge.stop(state)
            Logger.info(("Field mobs: %s has not died in %d s and took no hit for %d s: out of %s and back in (%d of %d)"):format(
                last, UNSTICK_AFTER, NO_HITS, field, tries, UNSTICK_TRIES))
            MobAvoidance.reenter(field, positions(threats), continue)
            threats = MobAvoidance.threats(field)
            remember(threats)
            -- not lastReach: a bug that never got at the player still has not, and the rule for lost fights reads it
            roundStart, lastHit, lastProgress = os.clock(), os.clock(), os.clock()
            health, count = healthOf(threats), #threats
        elseif (not unstick or tries >= UNSTICK_TRIES) and os.clock() - lastReach > STALLED
            and (tooLong or os.clock() - lastProgress > STALLED) then
            for _, monster in ipairs(threats) do
                tooStrong[monster.Name] = { untilTime = os.clock() + TOO_STRONG_SECONDS, bees = Hive.beeCount() }
            end
            Logger.info(("Field mobs: %s cannot reach you: farming on, ignored for %d minutes unless it comes close"):format(
                last, TOO_STRONG_SECONDS // 60))
            break
        end
        Dodge.stand(state, area)
        task.wait(0.05)
        if os.clock() - lastLook >= CHECK_EVERY then
            lastLook = os.clock()
            threats = MobAvoidance.threats(field)
            if inReach(threats) then
                lastReach = lastLook
            end
            local now = healthOf(threats)
            tries = math.max(tries, tripsSoFar(threats))
            if now < health or #threats ~= count then
                lastProgress = lastLook
            end
            if now < health or #threats < count then
                lastHit = lastLook
            end
            if now < health and #threats == count then -- the same bugs, less health: a hit (not one that only left)
                hitAtAll = true
            end
            health, count = now, #threats
            remember(threats)
        end
    end
    Dodge.stop(state)
    if not Player.alive() then
        Logger.warn(("Field mobs: died fighting %s in %s"):format(last, field))
    elseif #threats == 0 and hitAtAll and Config.get("combat.staydrops") == true and continue() then
        local spots = {}
        for _, at in pairs(seenAt) do
            table.insert(spots, at)
        end
        local picked = Loot.collect(continue, spots, Loot.STAY)
        if picked > 0 then
            Logger.info(("Field mobs: picked up %d drops after %s"):format(picked, last))
        end
    end
    lastCheck = -math.huge
end

function MobAvoidance.fight(field, continue)
    MobAvoidance.stay("avoidmobs", fightIn, field, continue)
end

return MobAvoidance
