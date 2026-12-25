--[[
    Features/Farming/Autofarm.lua
    Farms pollen in the selected field.

    Each cycle:
      1. Pick the field (the Field setting, or a field another feature asks for).
      2. Travel there, place sprinklers when needed.
      3. Walk the selected pattern while swinging the collector; between
         pattern points run through the tokens, bubbles, flames ... inside
         the field (autofarm.farmtokens, farmbubbles, ...). It does not stop
         on them (Movement's options.flow): a token is picked up at full
         speed as well (measured in the game). Only what has to land first
         (a coconut, a shower) is stood on.
    The job yields to Convert (bag full), toys, planters and combat jobs
    through Runner.shouldContinue().
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Paused = require("Configuration/Paused")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Runner = require("Features/Runner")
local Patterns = require("Features/Farming/Patterns")
local Sprinklers = require("Features/Farming/Sprinklers")
local Player = require("Game/Player")
local Clearings = require("Game/Clearings")
local Fields = require("Game/Fields")
local Movement = require("Game/Movement")
local Tokens = require("Game/Tokens")
local TokenKinds = require("Game/TokenKinds")
local PreciseTargets = require("Game/PreciseTargets")
local FarmState = require("Features/Farming/FarmState")
local Safety = require("Features/Farming/Safety")
local FieldChoice = require("Features/Farming/FieldChoice")
local FieldTrial = require("Features/Farming/FieldTrial")
local Binder = require("Features/Binder")
local Face = require("Features/Farming/Face")
local Stand = require("Features/Farming/Stand")
local FastTween = require("Features/Farming/FastTween")
local Stats = require("Features/Home/Stats")
local PreciseLog = require("Game/PreciseLog")
local Speed = require("Game/Speed")
local PlayerMods = require("Features/Misc/PlayerMods")
local MobAvoidance = require("Features/Combat/MobAvoidance")

local Autofarm = {}

local MAX_TARGETS_PER_POINT = 40 -- targets collected before the pattern moves on
local RECHECK_INTERVAL = 0.1 -- seconds between looks for a better target while walking
local RETARGET_GAIN = 6 -- switch to a new target this many studs nearer than the current one
local THROUGH = 2.5 -- studs: a target that was passed this close has been run through
local POINT_THROUGH = 4 -- ...and a point of the pattern
local PASSED_SECONDS = 0.6 -- a token that still lies there this long after it was not picked up: once more
local TURN_RATE = 750 -- studs/s a second: how fast the humanoid changes its run (measured in the game)
local RUN_OUT = 3 -- studs outside the field it may be sent to

-- The field Autofarm would farm, leaving out one override source (the Coconut
-- Crab rule asks what the field is without its own override).
function Autofarm.chosenField(exceptSource)
    local field = FarmState.override(exceptSource)
    if not (field and Fields.farmable(field)) then
        field = FieldChoice.field()
        if not (field and field ~= "None" and field ~= "" and Fields.farmable(field)) then
            return nil
        end
    end
    if Safety.avoided(field) then
        return Safety.substitute(field) -- the Mondo Chick is up there, or a mob is winning
    end
    local centre = Fields.center(field)
    if centre and Movement.isBlocked(centre + Vector3.new(0, 3, 0)) then
        -- the game keeps sending the character back from there: farm the best open field meanwhile
        local other = Safety.substitute(field)
        if other ~= field then
            Logger.warnEvery(600, ("Autofarm: the game does not let you into %s yet; farming %s and trying again later"):format(field, other))
        end
        return other
    end
    return field
end

function Autofarm.currentField()
    return Autofarm.chosenField(nil)
end

local REASONS = { -- FarmState override source -> what the player reads
    quest = "Quest",
    badges = "Badge",
    sprouts = "Sprout",
    boost = "Boosted",
    crab = "Crab Is Up",
    guidingstar = "Guiding Star",
    grind = "Materials",
    accounts = "Accounts Tab",
}

-- Why `field` (the current one) is farmed: "Quest", "Materials", "Best Field" ...
function Autofarm.reason(field)
    local wanted, source = FarmState.override()
    if not (wanted and Fields.farmable(wanted)) then
        wanted, source = FieldChoice.field(), nil
    end
    if wanted ~= field then
        return wanted and Safety.avoided(wanted) and "Safer Field" or "Other Is Locked"
    end
    return source and (REASONS[source] or source) or FieldChoice.reason()
end

-- Runner.status() for the player: "Farming Cactus Field (Quest)". Features compare the plain one.
function Autofarm.statusText()
    local text = Runner.status()
    for _, start in ipairs({ "Farming ", "Travelling to ", "Placing sprinklers in " }) do
        if string.sub(text, 1, #start) == start then
            local field = string.sub(text, #start + 1)
            if field == Autofarm.currentField() then
                return ("%s (%s)"):format(text, Autofarm.reason(field))
            end
        end
    end
    return text
end

-- Target kinds switched on under Field Targets (Game/Tokens.lua SettingKeys).
-- Read at most every KINDS_TTL seconds: the loops below ask every frame, and
-- each answer was a new table plus ~20 settings reads.
local KINDS_TTL = 0.3
local kindsCache, kindsAt = nil, 0

-- Priority Tokens: the chosen names are turned into token picture ids when the
-- selection changes (reads game data once; always on the farming thread).
local prioritySignature = nil

local function updatePriority()
    local selected = Config.get("autofarm.prioritytokens")
    local chosen = table.clone(FarmState.questTokens)
    for name in pairs(FarmState.grindTokens) do
        chosen[name] = true
    end
    for name, on in pairs(type(selected) == "table" and selected or {}) do
        if on == true then
            chosen[name] = true
        end
    end
    local names = {}
    for name in pairs(chosen) do
        table.insert(names, name)
    end
    table.sort(names)
    local signature = table.concat(names, "|")
    if signature == prioritySignature then
        return
    end
    prioritySignature = signature
    Tokens.setPriority(TokenKinds.resolve(chosen))
end

local function targetKinds()
    if kindsCache and os.clock() - kindsAt < KINDS_TTL then
        return kindsCache
    end
    local kinds = {}
    for _, entry in ipairs(Tokens.SettingKeys) do
        if Config.get("autofarm." .. entry.key) and not (entry.kind == "precise" and Paused.Precise) then
            table.insert(kinds, entry.kind)
        end
    end
    if not Paused.Precise and Config.get("convert.standInPrecise") and not Config.get("autofarm.farmprecise") then
        table.insert(kinds, "precise") -- Precise Convert needs the targets
    end
    -- Use Coconuts: the coconut that falls after the item is used has to be caught.
    if Config.get("convert.coconut") == true and not Config.get("autofarm.farmcoconuts")
        and Player.pollenPercent() >= (tonumber(Config.get("convert.coconutAt")) or 85) then
        table.insert(kinds, "coconuts")
    end
    for _, extra in ipairs({ FarmState.questKinds, FarmState.starKinds }) do
        for kind in pairs(extra) do
            if not table.find(kinds, kind) then
                table.insert(kinds, kind)
            end
        end
    end
    -- what Fast Tween covers is left out of the walking targets
    local fast = FastTween.kinds()
    for index = #kinds, 1, -1 do
        if fast[kinds[index]] then
            table.remove(kinds, index)
        end
    end
    Tokens.comboAmount = tonumber(Config.get("autofarm.comboamount")) or 0
    Tokens.ignoreHoney = Config.get("autofarm.ignorehoneytokens") == true and not FarmState.questTokens.Honey
    updatePriority()
    kindsCache, kindsAt = kinds, os.clock()
    return kinds
end

-- [Atlas convert.standInPrecise / standInPreciseAt] Precise Convert: once
-- the bag is this full, the farmer stands on a purple target of a Precise
-- group until it is shot (the part shrinks away) or gone, so the bee's shot lands on the player.
-- The purple state is read from the target's colour in the world; no game function is hooked.
local function preciseConvertActive()
    return not Paused.Precise
        and Config.get("convert.standInPrecise") == true
        and Player.pollen() > 0
        and Player.pollenPercent() >= (tonumber(Config.get("convert.standInPreciseAt")) or 100)
end

local PURPLE_ARRIVE = 2.5 -- studs: close enough to count as standing in it
local PURPLE_MAX_SECONDS = 4

--[[
    Precise Convert, once the bag is full enough: stand on a PURPLE target
    (the group turned purple, the bee shoots it next) until its shot has
    landed or it is gone. Returns true when it moved or waited for one, so the
    caller looks again; false when no purple target is up (the farmer then
    goes on touching green ones, which turns the group purple).
]]
local function standInPurple(job)
    local acted = false
    local deadline = os.clock() + PURPLE_MAX_SECONDS
    while os.clock() < deadline and Runner.shouldContinue(job) and preciseConvertActive() do
        local here = Player.position()
        if not here then
            break
        end
        local best, bestDistance
        for _, target in ipairs(Tokens.purpleTargets()) do
            local dx, dz = target.Position.X - here.X, target.Position.Z - here.Z
            local distance = math.sqrt(dx * dx + dz * dz)
            if not bestDistance or distance < bestDistance then
                best, bestDistance = target, distance
            end
        end
        if not best then
            break
        end
        acted = true
        Runner.setStatus("Precise Convert: standing in a purple target")
        if bestDistance > PURPLE_ARRIVE then
            Movement.to(best.Position, {
                mode = "Walk",
                avoid = false, -- a few studs inside the field: no route planning
                tolerance = 1.5,
                timeout = 1.2,
                shouldContinue = function()
                    return Runner.shouldContinue(job) and Tokens.preciseTurnedPurple(best)
                end,
            })
            task.wait() -- never loop without yielding
        else
            task.wait(0.05)
        end
    end
    return acted
end

-- How the character runs at the moment (Tokens.nearest). One table for all calls.
local running = { x = 0, z = 0, turn = 0, speed = 16 }

local function motion()
    local root, humanoid = Player.root(), Player.humanoid()
    if not root or not humanoid then
        return nil
    end
    local velocity = root.AssemblyLinearVelocity
    local speed = math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
    running.speed = math.max(humanoid.WalkSpeed, 8)
    if speed > 1 then
        running.x, running.z = velocity.X / speed, velocity.Z / speed
        speed = math.min(speed, running.speed)
        running.turn = 2 * speed * speed / TURN_RATE -- braking, and the way back to where it began to brake
    else
        running.x, running.z, running.turn = 0, 0, 0
    end
    return running
end

-- Stands on a HOLD target (a falling coconut, a shower, a duped token) until
-- it is gone (a duped token: charged) or its time is up.
local function holdOn(part, seconds, shouldContinue, kind)
    local deadline = os.clock() + seconds
    while part.Parent and os.clock() < deadline and shouldContinue() do
        if kind == "duped" and Tokens.charged(part) then
            break
        end
        task.wait(0.1)
    end
end

-- Collects targets anywhere in the field (no radius). Returns false if the
-- job must stop. Puffshrooms and Robo Bear Challenge pass a radius (around the
-- character); Stand and Face passes a radius around `origin`, its spot.
-- Pattern points the character could not walk to (a rock or a wall in the way) are skipped for a
-- while. Third kick report: the farmer repeated "Walk stuck: flying to (-458, 125, 541) instead"
-- every 5 s for minutes inside Pepper Patch: the hop was stuck, flew there (noclip) and met the
-- same point again on the next lap. In-field hops no longer fly (fallbackTween = false).
local UNREACHABLE_SECONDS = 600
local unreachable = {} -- "x,z" -> os.clock() until which the point is skipped

local function pointKey(point)
    return ("%d,%d"):format(point.X // 3, point.Z // 3)
end

-- stopAt: an os.clock() after which no further target is started on (returns true).
local function collectTargets(job, field, radiusOverride, origin, stopAt)
    Clearings.clear(field) -- it walks straight at what it wants
    local kinds = targetKinds()
    local radius = radiusOverride or math.huge
    local own = radiusOverride == nil or origin ~= nil -- Autofarm's own farming
    if #kinds == 0 and not (own and FastTween.active()) then
        return true
    end
    local function jobRuns()
        return Runner.shouldContinue(job)
    end
    -- the character runs on after a target: only plain farming has the next order ready at once
    local function leave(answer)
        if radiusOverride ~= nil or not answer or not jobRuns() then
            Movement.rest()
        end
        return answer
    end
    local function bounds(point)
        return Fields.clamp(field, point, RUN_OUT)
    end
    for _ = 1, MAX_TARGETS_PER_POINT do
        if not Runner.shouldContinue(job) then
            return leave(false)
        end
        if stopAt and os.clock() >= stopAt then
            return leave(true)
        end
        if own and Autofarm.currentField() ~= field then
            return leave(false) -- something there wins, or another field is wanted
        end
        -- a bug in the field comes first (Avoid Mobs)
        if own and MobAvoidance.threat(field) then
            Movement.rest()
            Runner.setStatus("Field mobs: fighting in " .. field)
            MobAvoidance.fight(field, function()
                return Runner.shouldContinue(job)
            end)
            if Autofarm.currentField() ~= field then
                return false -- the bug won: on to the safer field
            end
            Runner.setStatus("Farming " .. field)
            continue
        end
        if own and preciseConvertActive() and standInPurple(job) then
            continue
        end
        -- Fast Tween: falling disks and rare tokens it covers come before walking
        if own and FastTween.step(field, jobRuns) then
            Runner.setStatus("Farming " .. field)
            continue
        end
        local position = Player.position()
        if not position then
            return leave(false)
        end
        local target, _, kind = Tokens.nearest(kinds, field, origin or position, radius, not origin and motion() or nil)
        if not target then
            return leave(true)
        end
        Tokens.markVisited(target)
        local flow = not Tokens.HOLD[kind] and kind ~= "precise"
        if kind == "precise" then
            Stats.increment("precisevisits")
            Tokens.lockGroup(target) -- Finish Precise Groups: the other targets of its token come first
        end
        -- Stop at once when the target is gone (picked up on the way or
        -- despawned), and switch when something much nearer or urgent shows
        -- up, so no time is spent walking to nothing.
        local nextCheck = 0
        local switched = false
        local chosenAt = os.clock()
        local continue = function()
            if not Runner.shouldContinue(job) or not Tokens.available(target, kind) then
                return false
            end
            if own and MobAvoidance.threat(field) then
                switched = true -- come back for this one after the fight
                return false
            end
            if os.clock() >= nextCheck then
                nextCheck = os.clock() + RECHECK_INTERVAL
                if own and FastTween.find(field) then
                    switched = true -- something to fly to: come back for this one later
                    return false
                end
                local here = Player.position()
                local run = not origin and motion() or nil
                local other, _, otherKind, otherCost = Tokens.nearest(kinds, field, origin or here or position, radius, run)
                local cost = here and run and Tokens.cost(target, kind, here, run) or 0
                if cost == math.huge then
                    return false -- it will be gone before the character is there
                end
                if here and other and other ~= target then
                    -- Switch to something that matters more, or to something clearly nearer of the
                    -- same kind of importance. Never to a LESS important one: with a far precise
                    -- target and a nearer plain token, the old rule dropped the precise target, picked
                    -- it again next loop, and spun without moving until the target was gone.
                    local otherTier, targetTier = Tokens.tier(other, otherKind), Tokens.tier(target, kind)
                    -- (distances from a fixed spot say nothing about which is nearer to the character)
                    if otherTier > targetTier or (run and otherTier == targetTier and otherCost + RETARGET_GAIN < cost) then
                        switched = true
                        return false
                    end
                end
            end
            return true
        end
        -- Precise targets: the trip is timed. With Pace Precise Targets on, the farmer waits before
        -- running so that distance / time stays at or under the game's own speed however fast the
        -- character runs; the log records what each chase looked like.
        local chaseFrom
        if kind == "precise" then
            local here = Player.position()
            if here then
                chaseFrom = Vector3.new(target.Position.X - here.X, 0, target.Position.Z - here.Z).Magnitude
                if Config.get("autofarm.precisepace") == true then
                    local gameSpeed = PlayerMods.gameWalkSpeed() or Speed.current() or 33
                    local allowed = gameSpeed -- pacing has no bonus of its own; the Precise Speed Limit is a separate cap on how fast you RUN
                    local running = math.max(Player.humanoid() and Player.humanoid().WalkSpeed or allowed, allowed)
                    local pause = chaseFrom / allowed - chaseFrom / running
                    local until_ = chosenAt + pause
                    while os.clock() < until_ and continue() do
                        task.wait(0.03)
                    end
                end
            end
        end
        local maxVelocity = 0
        local innerContinue = continue
        if kind == "precise" then
            innerContinue = function()
                local root = Player.root()
                if root then
                    local v = root.AssemblyLinearVelocity
                    maxVelocity = math.max(maxVelocity, Vector3.new(v.X, 0, v.Z).Magnitude)
                end
                return continue()
            end
        end
        local arrived = Movement.to(target.Position, {
            mode = "Walk",
            avoid = false, -- token hops inside the field: no route planning
            fallbackTween = false, -- never fly a short hop (see UNREACHABLE_SECONDS)
            tolerance = flow and THROUGH or 2,
            timeout = 3,
            flow = flow,
            bounds = bounds,
            shouldContinue = innerContinue,
        })
        if kind == "precise" and arrived and chaseFrom and chaseFrom > 3 then
            PreciseLog.add(chaseFrom, os.clock() - chosenAt, maxVelocity, PlayerMods.gameWalkSpeed() or Speed.current())
        end
        if switched then
            Tokens.unmarkVisited(target) -- still there: come back for it later
        elseif flow and kind == "tokens" then
            Tokens.markVisited(target, PASSED_SECONDS)
        end
        if not flow and not arrived and os.clock() - chosenAt < 0.03 then
            task.wait() -- nothing happened this frame: never loop without yielding
        end
        local hold = Tokens.HOLD[kind]
        if arrived and hold then
            holdOn(target, hold, function()
                return Runner.shouldContinue(job) and not (own and FastTween.find(field))
            end, kind)
            if kind == "duped" then
                Tokens.markVisited(target, 20) -- charged, or it will not charge: leave it
            end
        end
    end
    return leave(true)
end

Autofarm.collectTargets = collectTargets

-- Pattern Start (Atlas autofarm.patternstart; Atlas handler 141 maps the four
-- corner names to start 1-4 and anything else to 5). ToT Hub mirrors the whole
-- pattern so its first point lands in the chosen corner; the path keeps its
-- shape and order. "Closest" picks the mirror whose first point is nearest to
-- the character. Best guess for what Atlas's start 5 does.
local START_CORNERS = {
    ["Top Left"] = { -1, -1 },
    ["Top Right"] = { 1, -1 },
    ["Bottom Left"] = { -1, 1 },
    ["Bottom Right"] = { 1, 1 },
}
local MIRRORS = { { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }

local function startMirror(field, first, halfX, halfZ)
    local start = Config.get("autofarm.patternstart")
    local corner = START_CORNERS[start]
    if corner then
        local mx = (first[1] ~= 0 and first[1] * corner[1] < 0) and -1 or 1
        local mz = (first[2] ~= 0 and first[2] * corner[2] < 0) and -1 or 1
        return mx, mz
    end
    if start ~= "Closest" then
        return 1, 1
    end
    local here = Player.position()
    if not here then
        return 1, 1
    end
    local bestX, bestZ, bestDistance = 1, 1, math.huge
    for _, mirror in ipairs(MIRRORS) do
        local world = Fields.toWorld(field, first[1] * mirror[1] * halfX, first[2] * mirror[2] * halfZ)
        if world then
            local distance = (Vector3.new(world.X, 0, world.Z) - Vector3.new(here.X, 0, here.Z)).Magnitude
            if distance < bestDistance then
                bestX, bestZ, bestDistance = mirror[1], mirror[2], distance
            end
        end
    end
    return bestX, bestZ
end

local function patternTargets(field)
    local size = Fields.size(field)
    if not size then
        return {}
    end
    local scale = math.clamp(Config.get("autofarm.patternsize"), 10, 100) / 100
    local halfX = math.max(size.X / 2 - 4, 2) * scale
    local halfZ = math.max(size.Z / 2 - 4, 2) * scale
    local targets = {}
    local points = Patterns.get(Config.get("autofarm.pattern"))
    local mirrorX, mirrorZ = 1, 1
    if points[1] then
        mirrorX, mirrorZ = startMirror(field, points[1], halfX, halfZ)
    end
    for _, point in ipairs(points) do
        local world = Fields.toWorld(field, point[1] * mirrorX * halfX, point[2] * mirrorZ * halfZ)
        if world then
            table.insert(targets, world)
        end
    end
    return targets
end

Autofarm.patternTargets = patternTargets

-- Farming > Stand and Face (Features/Farming/Stand.lua): holds one spot and facing instead of
-- walking the pattern. Tokens around the spot are fetched per the setting, then it goes back.
local STAND_LOOK = 0.1 -- seconds between looks while standing
local STAND_SLACK = 2 -- studs off the spot before walking back
local STAND_RETRY = 10 -- seconds before trying again when the spot cannot be walked to

local function standFarm(job, field)
    local function go()
        return Runner.shouldContinue(job) and Config.get("autofarm.stand") == true
            and Autofarm.currentField() == field
    end
    local retryAt = 0
    while go() do
        local plan = Stand.plan(field)
        local here = Player.position()
        if not plan or not here then
            return
        end
        if MobAvoidance.threat(field) then
            Stand.release()
            Runner.setStatus("Field mobs: fighting in " .. field)
            MobAvoidance.fight(field, go)
            continue
        end
        if preciseConvertActive() then
            Stand.release()
            if standInPurple(job) then
                continue
            end
        end
        local fastTarget = FastTween.find(field)
        if fastTarget then
            Stand.release()
            FastTween.fly(fastTarget, go)
            task.wait()
            continue -- back to the spot
        end
        local mode = Config.get("autofarm.standtokens")
        if mode ~= "Ignore" then
            local radius = mode == "Get All" and math.huge or tonumber(Config.get("autofarm.standradius")) or 16
            local kinds = targetKinds()
            if #kinds > 0 and Tokens.nearest(kinds, field, plan.position, radius) then
                Stand.release()
                Runner.setStatus("Standing: picking up tokens in " .. field)
                if not collectTargets(job, field, radius, plan.position) then
                    return
                end
                task.wait()
                continue -- back to the spot
            end
        end
        if Movement.distanceTo(plan.position) > STAND_SLACK and os.clock() >= retryAt then
            Stand.release()
            Runner.setStatus("Standing: going back to the spot in " .. field)
            local nextLook = 0
            local reached, why = Movement.to(plan.position, {
                mode = "Walk",
                avoid = false, -- inside the field: open ground
                fallbackTween = false, -- never fly a short hop
                tolerance = 1.2,
                timeout = 5,
                shouldContinue = function()
                    if os.clock() >= nextLook then
                        nextLook = os.clock() + RECHECK_INTERVAL
                        if FastTween.find(field) then
                            return false -- fly there first, then come back
                        end
                    end
                    return go() and not MobAvoidance.threat(field)
                end,
            })
            if not reached and why == "stuck" then
                retryAt = os.clock() + STAND_RETRY
            end
            task.wait() -- never loop without yielding
        else
            Stand.face(plan.facing)
            local swinging = Config.get("autofarm.autodig") == true
            Runner.setStatus("Standing in " .. field .. " (" .. plan.source .. ")" .. (swinging and "" or ": turn on Auto Dig"))
            task.wait(STAND_LOOK)
        end
    end
end

function Autofarm.run(job)
    local field = Autofarm.currentField()
    if not field then
        Logger.warnEvery(120, "Autofarm: no field is selected (Farming > Field)")
        Runner.setStatus("Autofarm: select a field")
        task.wait(3)
        return
    end

    local continue = function()
        return Runner.shouldContinue(job)
    end

    if not Fields.contains(field, Player.position(), -2) then
        Runner.setStatus("Travelling to " .. field)
        local center = Fields.center(field)
        -- another field can be wanted on the way (Field Choice ended a try at the hive, a quest is done): then there at once
        local nextLook = 0
        local function wanted()
            if os.clock() >= nextLook then
                nextLook = os.clock() + 0.25
                if Autofarm.currentField() ~= field then
                    return false
                end
            end
            return continue()
        end
        local arrived, reason
        if Config.get("combat.avoidmobs") and #MobAvoidance.threats(field, true) > 0 then
            -- a mob there: to the middle, never into it
            arrived, reason = MobAvoidance.flyToMiddle(field, wanted, field)
        else
            arrived, reason = Movement.to(center + Vector3.new(0, 3, 0), {
                tolerance = 8,
                shouldContinue = wanted,
                label = field,
            })
        end
        if not arrived then
            if reason == "sent back by the game" or reason == "zone locked" then
                -- The game ejects players from bee zones they have not
                -- unlocked; retrying at once would just loop.
                Runner.setStatus("Can't reach " .. field .. ": the game sends you back (need more bees?)")
                local resume = os.clock() + 15
                while os.clock() < resume and continue() do
                    task.wait(0.5)
                end
            end
            return
        end
        Face.applyShiftLock() -- [Atlas] on reaching the field
    end

    -- A bug already in the field is dealt with before anything else is set up there.
    if MobAvoidance.threat(field) then
        Runner.setStatus("Field mobs: fighting in " .. field)
        MobAvoidance.fight(field, continue)
        if Autofarm.currentField() ~= field then
            return
        end
    end

    -- The Ant Challenge asks for a sprinkler even when Auto Sprinkler is off.
    if (Config.get("autofarm.autosprinkler") or field == "Ant Field") and Sprinklers.needsPlacement(field) then
        Runner.setStatus("Placing sprinklers in " .. field)
        Sprinklers.place(field, continue)
    end

    if Config.get("autofarm.stand") == true then
        local ok, err = pcall(standFarm, job, field)
        Stand.release()
        if not ok then
            error(err, 0)
        end
        return
    end

    Runner.setStatus("Farming " .. field)
    local ok, err = pcall(function()
        local moveMode = Config.get("autofarm.movement")
        local kinds = targetKinds()
        local route = patternTargets(field)
        local flow = moveMode == "Walk" and #route > 1 -- (a pattern of one point is stood on)
        for _, target in ipairs(route) do
            if not continue() or Autofarm.currentField() ~= field then
                return
            end
            if not collectTargets(job, field) then
                return
            end
            if MobAvoidance.threat(field) then -- collectTargets looks only when something is to be collected
                Movement.rest()
                Runner.setStatus("Field mobs: fighting in " .. field)
                MobAvoidance.fight(field, continue)
                if Autofarm.currentField() ~= field then
                    return
                end
                Runner.setStatus("Farming " .. field)
            end
            local key = pointKey(target)
            local skip = (unreachable[key] or 0) > os.clock() -- stuck lately: on to the next point
            if not skip then
                -- Walk toward the pattern point, but break off as soon as a
                -- target shows up so it is picked up before it despawns.
                local nextLook = 0
                local reached, why = Movement.to(target, {
                    mode = moveMode,
                    avoid = false, -- inside the field: open ground, no route planning per hop
                    fallbackTween = false, -- never fly a short hop (see UNREACHABLE_SECONDS)
                    tolerance = flow and POINT_THROUGH or 3,
                    timeout = 5,
                    flow = flow,
                    bounds = function(point)
                        return Fields.clamp(field, point, RUN_OUT)
                    end,
                    shouldContinue = function()
                        if not continue() or MobAvoidance.threat(field) then
                            return false
                        end
                        if os.clock() >= nextLook then
                            nextLook = os.clock() + RECHECK_INTERVAL
                            if FastTween.find(field) then
                                return false
                            end
                            local here = Player.position()
                            if #kinds > 0 and here and Tokens.nearest(kinds, field, here, nil, motion()) then
                                return false
                            end
                        end
                        return true
                    end,
                })
                if not reached and why == "stuck" then
                    unreachable[key] = os.clock() + UNREACHABLE_SECONDS
                    Logger.info(("Autofarm: (%d, %d) could not be reached, skipped for %d min"):format(target.X, target.Z, UNREACHABLE_SECONDS // 60))
                end
            end
        end
    end)
    if not (ok and continue() and Autofarm.currentField() == field) then
        Movement.rest() -- (else the next run goes on where this one ended)
    end
    if not ok then
        error(err, 0)
    end
end

function Autofarm.init()
    Runner.register({
        Name = "Autofarm",
        Priority = 10,
        TripPauseMax = 0, -- waits by itself (see Autofarm.run)
        Ready = function()
            return FarmState.farming()
        end,
        Run = Autofarm.run,
    })
    TaskManager:Loop("autofarm.fieldtrial", 1, FieldTrial.step)

    -- Precise targets (Farm Precise, Precise Convert) are read from the world: the Crosshair parts
    -- and their colours (Tokens.preciseOpen / purpleTargets). The hook on LocalFX.ClientRun that read
    -- the game's effect events (Game/PreciseTargets, Game/Effects) is NOT installed any more: every
    -- kicked run so far had it on, and the long clean runs (precise off 2 h 44 min, Precise Mark only
    -- 1 h 31 min) did not.
    PreciseTargets.setEnabled(false)

    -- Finish Precise Groups follows its setting at once; switching it off lets go of a locked group.
    Binder.watch("autofarm.precisegroup", function(finish)
        Tokens.finishGroups = finish == true
        if not Tokens.finishGroups then
            Tokens.unlockGroup()
        end
    end)

    -- Ignore Honey Tokens follows its setting at once (not only on the next scan).
    Binder.watch("autofarm.ignorehoneytokens", function(ignore)
        Tokens.ignoreHoney = ignore == true
    end)

    -- Leaves are found with events on workspace.Flowers, only while needed.
    Binder.toggle("autofarm.farmleaves", Tokens.watchLeaves, Tokens.unwatchLeaves)

    -- Place the sprinklers again when the field changes.
    Config.onChanged("autofarm.field1", function()
        Sprinklers.reset()
    end)
    Config.onChanged("autofarm.enabled", function(enabled)
        if not enabled and not FarmState.override() then
            local current = Runner.current()
            if current and (current.Name == "Autofarm" or current.Name == "Converting") then
                Movement.stop()
            end
        end
    end)
end

return Autofarm
