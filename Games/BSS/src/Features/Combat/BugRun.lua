--[[
    Features/Combat/BugRun.lua
    Kills the mobs switched on in Combat tab > Monsters (combat.bugtypes.<Type>).

    Each mob spawner has a timer (Game/Bugs.lua). When a switched-on mob's
    timer says it is ready, the character flies to the middle of its field
    (to the spawner when it has no field) and, while the bees fight, stands
    still there, jumping (Game/Dodge.lua); the fight ends when the timer starts counting again (the mob is down). Then, with Collect Drops on, it picks up the tokens lying
    round where the mob died. Every ready mob is done in one go before
    farming carries on.

    Health: a new fight starts only with HEALTH_START of it left, and below
    HEALTH_FLEE the character flies away to a safer field (or the hive). A
    spawner whose mob did that, or killed the player, is too strong for now:
    it and its field are left until the hive has more bees, or
    TOO_STRONG_RETRY.

    There is no time setting: it fights until the mob is dead. Only a safety
    cap (FIGHT_CAP, 5 minutes, like the bosses) keeps a mob that never spawns
    or never dies from holding the character for ever. Weaker mobs go first
    (Ladybug, Rhino Beetle, Mantis, Scorpion, Spider, Werewolf), so a small
    hive gets the easy kills before one that may drive it off; when several
    spawners of one mob are ready the nearest goes first. Spawners behind a
    bee gate the hive cannot pass are left out. A spawner that could not be
    reached or did not go down is left alone for RETRY_AFTER seconds.

    Experimental (test build only, Configuration/Beta; owner 2026-12-26):
      Re-enter When A Mob Is Stuck (combat.unstickmobs): when the mob is there but has not died after UNSTICK_AFTER and lost no
        health for NO_HITS (so it is not a weak hive's slow kill) and did not come within NEAR of the player for as long
        (one that comes at the player is not stuck), the character flies out of the field and back
        (MobAvoidance.reenter), at most UNSTICK_TRIES times; if it still takes no hits after that the spawner waits STUCK_RETRY
        (seen live on 2026-12-26: a Mantis in Pine Tree Forest stayed out of the bees' reach, and with 90 s it took half the time).
      Stay For Drops (combat.staydrops): after every kill, whatever Collect Drops says, it stays until the drops are picked up
        (Features/Combat/Loot, Loot.STAY).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Safety = require("Features/Farming/Safety")
local MobAvoidance = require("Features/Combat/MobAvoidance")
local Loot = require("Features/Combat/Loot")
local Bugs = require("Game/Bugs")
local Data = require("Game/Data")
local Dodge = require("Game/Dodge")
local Fields = require("Game/Fields")
local FarmState = require("Features/Farming/FarmState")
local Hive = require("Game/Hive")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Player = require("Game/Player")

local BugRun = {}

local RETRY_AFTER = 90
local TOO_STRONG_RETRY = 1800 -- s; for a mob that killed the player or forced a retreat
local FIGHT_CAP = 300 -- s; safety only, not a setting
local SPAWN_WAIT = 5 -- s without a mob before stepping onto the spawner to wake it...
local WAKE_TRIES = 3 -- ...this often in a row; then the spawner waits RETRY_AFTER
local HEALTH_START = 0.8 -- a fight begins only with this share of health
local HEALTH_FLEE = 0.4 -- ...and is left below this one
local LOOT_RADIUS = 30 -- studs round where the mob died
local LOOT_SECONDS = 8 -- most spent picking up
local LOOT_APPEAR = 1.5 -- the drops take a moment to show
local UNSTICK_AFTER = 20 -- s of a fight with the mob there and not dead...
local NO_HITS = 6 -- ...and this long without it losing health: stuck, out of the field and back in
local UNSTICK_TRIES = 2
local STUCK_RETRY = 600 -- s a spawner waits whose mob stayed out of reach after both trips
local NEAR = 22 -- studs (flat): a mob this close to the player is coming at it, not stuck
local retryAt = {} -- spawner name -> os.clock()
local tooStrong = {} -- spawner name -> bees the hive had when its mob won
local kills = {} -- type -> mobs killed this session
-- true while the job runs: Runner.shouldContinue asks Ready() again during the run, and
-- "nothing else is ready" or "health is down" must not cancel a fight or the drop pickup.
local busy = false

local beesAt, beesValue = -math.huge, 0
local function beeCount()
    if os.clock() - beesAt >= 2 then -- asked many times a second while walking
        beesAt, beesValue = os.clock(), Hive.beeCount()
    end
    return beesValue
end

local function wanted(typeName)
    return Config.get("combat.bugtypes." .. typeName) == true
end

local function flat(a, b)
    return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

local fieldsNear = {} -- spawner name -> fields it stands in or beside (spawners do not move)

local function fieldsOf(spawner)
    local list = fieldsNear[spawner.Name]
    if not list then
        list = {}
        for _, field in ipairs(Data.Fields) do
            if Fields.contains(field, spawner.Position, 20) then
                table.insert(list, field)
            end
        end
        if #list == 0 then -- a cave or ledge beside the fields its mob walks in
            local best, bestDistance = nil, 150
            for _, field in ipairs(Data.MonsterFields[spawner.Type] or {}) do
                local centre = Fields.center(field)
                if centre and flat(centre, spawner.Position) < bestDistance then
                    best, bestDistance = field, flat(centre, spawner.Position)
                end
            end
            if best then
                table.insert(list, best)
            end
        end
        fieldsNear[spawner.Name] = list
    end
    return list
end

local function available(spawner)
    local bees = tooStrong[spawner.Name]
    if bees and beeCount() > bees then -- a bigger hive: try it again
        tooStrong[spawner.Name], retryAt[spawner.Name] = nil, nil
    end
    for _, field in ipairs(fieldsOf(spawner)) do
        if Safety.avoided(field) then
            return false
        end
    end
    return os.clock() >= (retryAt[spawner.Name] or 0) and Bugs.reachable(spawner, beeCount()) and Bugs.isReady(spawner)
end

local function leaveAsTooStrong(spawner)
    tooStrong[spawner.Name] = beeCount()
    retryAt[spawner.Name] = os.clock() + TOO_STRONG_RETRY
end

-- Flies out of the mob's reach: a safer field, else the hive.
local function escape(job, spawner)
    local field = fieldsOf(spawner)[1]
    local away = field and Safety.avoided(field) and Safety.substitute(field)
    local goal = (away and away ~= field and Fields.center(away)) or Player.hivePosition()
    if goal then
        Movement.to(goal + Vector3.new(0, 3, 0), {
            mode = "Tween",
            tolerance = 8,
            label = "safety",
            shouldContinue = function()
                return Runner.shouldContinue(job)
            end,
        })
    end
end

-- The weakest switched-on mob with a ready spawner, and that spawner (the
-- nearest one when several are ready). Returns typeName, spawner or nil.
function BugRun.next()
    local here = Player.position()
    for index = #Bugs.Types, 1, -1 do -- Bugs.Types is strongest first
        local typeName = Bugs.Types[index]
        if wanted(typeName) then
            local best, bestDistance = nil, math.huge
            for _, spawner in ipairs(Bugs.spawners(typeName)) do
                if available(spawner) then
                    local distance = here and (spawner.Position - here).Magnitude or 0
                    if distance < bestDistance then
                        best, bestDistance = spawner, distance
                    end
                end
            end
            if best then
                return typeName, best
            end
        end
    end
    return nil
end

-- Ready spawners of every switched-on mob (for the status line).
local function readyCount()
    local count = 0
    for _, typeName in ipairs(Bugs.Types) do
        if wanted(typeName) then
            for _, spawner in ipairs(Bugs.spawners(typeName)) do
                if available(spawner) then
                    count += 1
                end
            end
        end
    end
    return count
end


-- Where this spawner's mob is now (nil when none is near it).
-- The mob of this spawner (the nearest of its type within 80 studs) and where it is.
local function mobOf(typeName, spawner)
    local best, bestAt, bestDistance = nil, nil, 80
    for _, monster in ipairs(Monsters.find(typeName)) do
        local position = Monsters.position(monster)
        if position and flat(position, spawner.Position) < bestDistance then
            best, bestAt, bestDistance = monster, position, flat(position, spawner.Position)
        end
    end
    return best, bestAt
end

local function mobPosition(typeName, spawner)
    local _, at = mobOf(typeName, spawner)
    return at
end

local function healthOf(monster)
    local humanoid = monster and monster:FindFirstChildOfClass("Humanoid")
    return humanoid and humanoid.Health or nil
end

-- Walks over the tokens lying round `centre` (what the mob dropped). Also for a Vicious Bee (Hunter). `options`: Loot.STAY
-- to stay until they are all picked up (Stay For Drops), else the old short look.
function BugRun.collectDrops(job, centre, options)
    return Loot.collect(function()
        return Runner.shouldContinue(job)
    end, { centre }, options or { appear = LOOT_APPEAR, cap = LOOT_SECONDS, radius = LOOT_RADIUS })
end

-- The mobs to keep away from: this one (at `at`) and any other after the player.
local function dangers(at)
    local list = at and { at } or {}
    for _, monster in ipairs(Monsters.chasingPlayer()) do
        local position = Monsters.position(monster)
        if position and (not at or (position - at).Magnitude > 1) then
            table.insert(list, position)
        end
    end
    return list
end

-- A death on the way or in the fight: leave that spawner for a while.
local function diedAt(typeName, spawner)
    if Player.alive() then
        return false
    end
    leaveAsTooStrong(spawner)
    Logger.warn(("Monsters: died going for %s (%s); trying again with more bees or in %d min"):format(typeName, spawner.Name, TOO_STRONG_RETRY // 60))
    return true
end

local function hunt(job)
    local typeName, spawner = BugRun.next()
    if not spawner then
        return
    end
    local continue = function()
        return Runner.shouldContinue(job) and wanted(typeName) and Bugs.isReady(spawner)
    end
    local ready = readyCount()
    Runner.setStatus(ready > 1 and ("Monsters: %s (%d ready)"):format(typeName, ready) or ("Monsters: " .. typeName))
    -- the approach stops as soon as the mob is near: walking on would go into it
    local met, nextLook = false, 0
    local function beforeTheMob()
        if os.clock() >= nextLook then
            nextLook = os.clock() + 0.1
            local at, here = mobPosition(typeName, spawner), Player.position()
            met = met or (at ~= nil and here ~= nil and flat(at, here) < Dodge.NEAR)
        end
        return not met and continue()
    end
    local field = fieldsOf(spawner)[1]
    local arrived
    if field then
        -- to the middle of its field, not onto the spawner where the mob comes out
        arrived = MobAvoidance.flyToMiddle(field, continue, typeName)
    else
        arrived = Movement.to(spawner.Position + Vector3.new(0, 3, 0), {
            tolerance = 8,
            label = typeName,
            shouldContinue = beforeTheMob,
        })
    end
    if diedAt(typeName, spawner) then
        return
    end
    if not arrived and not met then
        if continue() then
            retryAt[spawner.Name] = os.clock() + RETRY_AFTER -- could not get there
        end
        return
    end

    Logger.info("Monsters: fighting " .. typeName)
    local started = os.clock()
    local diedNear = spawner.Position
    local seenAt, wakes, noShow = started, 0, false
    local unstick = field ~= nil and Config.get("combat.unstickmobs") == true -- experimental: off in the normal build
    local tries, roundStart, lastHit, lastHealth, stuck = 0, started, started, nil, false
    local lastNear = started
    local area = field and Dodge.centreArea(field) or Dodge.circleArea(spawner.Position, 30)
    local state = {}
    FarmState.setNoConvert("bugrun", true) -- a full bag waits: the mob despawns when the player leaves (BugRun.run ends it)
    while continue() and os.clock() - started < FIGHT_CAP do
        local mob, at = mobOf(typeName, spawner)
        local threats = dangers(at) -- also a mob that chased the character far from its spawner
        local health = healthOf(mob)
        if health and (lastHealth == nil or health < lastHealth) then
            if lastHealth ~= nil then
                lastHit = os.clock()
            end
        end
        lastHealth = health or lastHealth
        local me = Player.position()
        if at and me and Vector3.new(at.X - me.X, 0, at.Z - me.Z).Magnitude <= NEAR then
            lastNear = os.clock()
        end
        if at and unstick and os.clock() - roundStart >= UNSTICK_AFTER and os.clock() - lastHit >= NO_HITS
            and os.clock() - lastNear >= NO_HITS then -- one that comes at the player is not stuck
            if tries >= UNSTICK_TRIES then
                stuck = true
                break
            end
            tries += 1
            Dodge.stop(state)
            Logger.info(("Monsters: %s has not died in %d s and took no hit for %d s: out of %s and back in (%d of %d)"):format(
                typeName, UNSTICK_AFTER, NO_HITS, field, tries, UNSTICK_TRIES))
            MobAvoidance.reenter(field, { at }, continue)
            roundStart, lastHit, seenAt, lastNear = os.clock(), os.clock(), os.clock(), os.clock()
            mob, at = mobOf(typeName, spawner)
            threats = dangers(at)
            lastHealth = healthOf(mob)
        end
        if at then
            diedNear = at
            seenAt, wakes = os.clock(), 0
        elseif #threats == 0 and os.clock() - seenAt > SPAWN_WAIT then
            -- not out yet, or gone again: it despawns when the player gets too far away
            if wakes >= WAKE_TRIES then
                noShow = true
                break
            end
            wakes += 1
            met = false
            Movement.to(spawner.Position + Vector3.new(0, 3, 0), {
                mode = "Walk",
                fallbackTween = false,
                tolerance = 3,
                timeout = 3,
                shouldContinue = beforeTheMob,
            })
            if field and continue() then
                MobAvoidance.flyToMiddle(field, continue, typeName)
            end
            seenAt = os.clock()
        end
        if Player.healthShare() < HEALTH_FLEE and Player.alive() then
            Dodge.stop(state)
            leaveAsTooStrong(spawner)
            for _, near in ipairs(fieldsOf(spawner)) do
                Safety.flee(near) -- the mob walks its field: farming there is no safer right now
            end
            Logger.warn(("Monsters: %s is winning, flying off (%s); trying again with more bees or in %d min"):format(typeName, spawner.Name, TOO_STRONG_RETRY // 60))
            escape(job, spawner)
            return
        end
        Dodge.stand(state, area) -- with none there: waiting in the middle for it to spawn
        task.wait(0.05)
    end
    Dodge.stop(state)
    FarmState.setNoConvert("bugrun", false)

    if diedAt(typeName, spawner) then
        return
    end
    if not Bugs.isReady(spawner) then
        kills[typeName] = (kills[typeName] or 0) + 1
        Logger.success(("Monsters: %s is down (%d this session)"):format(typeName, kills[typeName]))
        local stay = Config.get("combat.staydrops") == true -- experimental: off in the normal build
        if stay or Config.get("combat.bugloot") == true then
            Runner.setStatus("Monsters: picking up what " .. typeName .. " dropped")
            local picked = BugRun.collectDrops(job, diedNear, stay and Loot.STAY or nil)
            if stay and picked > 0 then
                Logger.info(("Monsters: picked up %d drops after %s"):format(picked, typeName))
            end
        end
    elseif stuck then
        Logger.info(("Monsters: %s still took no hits after %d tries; left alone for %d minutes"):format(typeName, UNSTICK_TRIES, STUCK_RETRY // 60))
        retryAt[spawner.Name] = os.clock() + STUCK_RETRY
    elseif noShow then
        Logger.info(("Monsters: no %s came out at %s; trying again in %d s"):format(typeName, spawner.Name, RETRY_AFTER))
        retryAt[spawner.Name] = os.clock() + RETRY_AFTER
    elseif os.clock() - started >= FIGHT_CAP then
        Logger.warn(typeName .. " did not go down in " .. FIGHT_CAP .. " s; trying again later")
        retryAt[spawner.Name] = os.clock() + RETRY_AFTER
    end
end

function BugRun.run(job)
    busy = true
    local ok, err = pcall(hunt, job)
    FarmState.setNoConvert("bugrun", false)
    busy = false
    if not ok then
        error(err, 0)
    end
end

function BugRun.init()
    Runner.register({
        Name = "Bug run",
        TripPauseMax = 0, -- each spawner waits by itself (retryAt)
        Priority = 60,
        Ready = function()
            return busy or (Player.healthShare() >= HEALTH_START and BugRun.next() ~= nil)
        end,
        Run = BugRun.run,
    })
end

return BugRun
