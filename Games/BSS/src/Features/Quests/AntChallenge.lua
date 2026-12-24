--[[
    Features/Quests/AntChallenge.lua
    The Ant Challenge (Combat > Ant Challenge: Auto Ant Challenge, Use Ant Pass)
    and the Auto Quest > Farm Ants visit.

    The Ant Field cannot be farmed in the normal way: it is the arena of the
    Ant Challenge toy (workspace.Toys["Ant Challenge"], platform near
    (91, 30, 545); Requirements: 1 "AntPass" item, not during a Robo Bear
    Challenge round; Cooldown 20 s; a Busy value is true while it is played).
    What Atlas does (handler 129, pass5-named.lua 29713-30500) and ToT Hub does:

      Auto Challenge  (ant.enabled)  with 20 or more bees, an Ant Pass and the toy not
                      busy: go to the platform, press Activate (the game spends the pass
                      and puts the character in the arena), then farm the Ant Field like
                      any field. The owner's description: avoid the ants, farm there, and
                      plant a sprinkler (a Supreme Saturator or any sprinkler).
      Use Ant Pass    (ant.antpass)  with no Ant Pass and 20 or more bees, buy one at the
                      Ant Pass Dispenser (it costs Tickets, Atlas looks at it when it has
                      fewer than 10 passes).

    While the challenge runs this job keeps the character (Autofarm does not run): a sprinkler is
    placed, then a loop every 0.1 s keeps it away from the ants and picks up safe tokens
    (Atlas handler 129 does the same with an "avoid" list: every Ant 15 studs, a Giant Ant 25,
    and the door lane that is open, 20; first run on 2026-12-16 died twice when only Mob
    Avoidance's jumping protected it). The arena is Toys["Ant Challenge"]: x 26-160, z 562-624,
    three door lanes at z 574 / 593 / 612 on both side walls (Walls.WallLeft/WallRight.Door1-3;
    a door whose BrickColor is "Really red" is shut). Pollen comes from the swinging collector
    (Auto Dig) while moving over the flowers. The trip to the hive is held back
    (FarmState.setNoConvert: leaving the arena ends the challenge) and Stingers can be used
    (fight name "Ant Challenge" in the whitelists). It ends when the toy's Busy turns false,
    the character died or left the arena for 10 s, or after 10 minutes.

    The farm-ants quest visit (Auto Quest > Farm Ants) is kept: when a quest task asks for the
    Ant Field and the challenge is not on, the character goes to the platform and waits a few
    seconds, every 5 minutes.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Pace = require("Core/Pace")
local Runner = require("Features/Runner")
local FarmState = require("Features/Farming/FarmState")
local FightItems = require("Features/Combat/FightItems")
local Fields = require("Game/Fields")
local Monsters = require("Game/Monsters")
local Input = require("Game/Input")
local Tokens = require("Game/Tokens")
local Sprinklers = require("Features/Farming/Sprinklers")
local Movement = require("Game/Movement")
local Toys = require("Game/Toys")
local Player = require("Game/Player")
local Hive = require("Game/Hive")
local GameModules = require("Game/GameModules")
local QuestFarming = require("Features/Quests/QuestFarming")

local AntChallenge = {}

local PRIORITY = 66 -- below bosses (68), above puffshrooms (65)
local ANT_FIELD = "Ant Field"
local TOY = "Ant Challenge"
local DISPENSER = "Ant Pass Dispenser"
local MIN_BEES = 20 -- Atlas: 20 or more bees
local ENTER_WAIT = 8 -- seconds to find the character inside the arena after Activate
local MAX_CHALLENGE = 600
local OUTSIDE_LIMIT = 10 -- seconds outside the arena that end the challenge
local GRACE = 6 -- seconds after entering during which a false Busy is not trusted
local AFTER_CHALLENGE = 25 -- toy cooldown 20 s plus a little
local BUY_RETRY = 1800
local STAY_SECONDS = 6 -- quest visit
local REVISIT_SECONDS = 300
local ARRIVE_TOLERANCE = 8
local LANE_X1, LANE_X2 = 26, 160 -- x range between the two side walls (where the doors are)
local ANT_RADIUS, GIANT_RADIUS = 15, 25 -- Atlas's avoid radii
local EDGE = 6 -- studs kept from the arena's edge
local SPAWN_STRIP = 28 -- studs from a side wall where ants appear: scored as dangerous
local TICK = 0.1
local SPRINKLER_PATIENCE = 20 -- seconds to wait for a safe moment to place it

local playing = false
local starting = false -- from pressing Activate until the character stands in the arena
local nextPlay, nextBuy, nextVisit = 0, 0, 0

-- Bees in the hive, read at most every 30 s (it walks every hive cell).
local beeCache, beeCacheAt = 0, -math.huge

local function beeCount()
    if os.clock() - beeCacheAt > 30 then
        beeCache, beeCacheAt = Hive.beeCount(), os.clock()
    end
    return beeCache
end

local function count(item)
    return (GameModules.itemCount(item))
end

local function busy()
    local toy = Toys.get(TOY)
    local value = toy and toy:FindFirstChild("Busy")
    return value ~= nil and value.Value == true
end

function AntChallenge.canPlay()
    return Config.get("ant.enabled") == true
        and not playing
        and os.clock() >= nextPlay
        and Toys.exists(TOY)
        and not busy()
        and count("AntPass") >= 1
        and beeCount() >= MIN_BEES
end

function AntChallenge.canBuy()
    if Config.get("ant.antpass") ~= true or playing or os.clock() < nextBuy or count("AntPass") >= 1 then
        return false
    end
    local dispenser = Toys.get(DISPENSER)
    local cost = dispenser and dispenser:FindFirstChild("CostAmount")
    return dispenser ~= nil and count("Ticket") >= (cost and cost.Value or 1) and beeCount() >= MIN_BEES
end

local function questVisit()
    return not playing and os.clock() >= nextVisit and QuestFarming.wants("ants") and Toys.exists(TOY)
end

-- `starting` / `playing` keep the job "ready" after the pass is spent: the Runner asks the job itself
-- whether it should go on (Runner.shouldContinue), and without a pass canPlay() is false.
function AntChallenge.ready()
    return starting or playing or AntChallenge.canPlay() or AntChallenge.canBuy() or questVisit()
end

-- Back to normal: converting is allowed again and the toy's cooldown is waited out.
local function stop(reason)
    if not playing then
        return
    end
    playing = false
    Fields.allowAnt(false)
    FarmState.setNoConvert("antchallenge", false)
    FightItems.finish()
    nextPlay = os.clock() + AFTER_CHALLENGE
    Logger.info("Ant Challenge: over (" .. reason .. ")")
end

-- The lawnmowers: the challenge spawns them as children of the toy's Obstacles folder (Atlas watches
-- Obstacles.ChildRemoved; the folder is empty between challenges). They sweep along a lane, so each one
-- is avoided by its size plus a margin, and a second zone is put where it will be in about 0.7 s.
-- Not seen live (no lawnmower was looked at): the names and shapes are read from the folder.
local MOWER_MARGIN = 14
local MOWER_LOOKAHEAD = 0.7

local function addMowers(list)
    local toy = Toys.get(TOY)
    local folder = toy and toy:FindFirstChild("Obstacles")
    if not folder then
        return
    end
    for _, obstacle in ipairs(folder:GetChildren()) do
        local part = obstacle:IsA("BasePart") and obstacle
            or (obstacle:IsA("Model") and (obstacle.PrimaryPart or obstacle:FindFirstChildWhichIsA("BasePart", true)))
        if part then
            local size = obstacle:IsA("Model") and obstacle:GetExtentsSize() or part.Size
            local radius = math.max(size.X, size.Z) / 2 + MOWER_MARGIN
            local position = part.Position
            table.insert(list, { x = position.X, z = position.Z, r = radius })
            local velocity = part.AssemblyLinearVelocity
            if velocity.Magnitude > 4 then
                table.insert(list, { x = position.X + velocity.X * MOWER_LOOKAHEAD, z = position.Z + velocity.Z * MOWER_LOOKAHEAD, r = radius })
            end
        end
    end
end

-- What to stay away from: { x, z, r } for every ant and every lawnmower. (Atlas also avoids the door lanes whose door is not
-- "Really red"; measured on 2026-12-16 all six doors stay open for the whole challenge, so those lines
-- covered the whole arena and only pushed the character to the edges where the ants come in.)
local function threats()
    local list = {}
    for _, monster in ipairs(Monsters.all()) do
        if string.find(monster.Name, "Ant", 1, true) then
            local position = Monsters.position(monster)
            if position then
                table.insert(list, {
                    x = position.X,
                    z = position.Z,
                    r = string.find(monster.Name, "Giant", 1, true) and GIANT_RADIUS or ANT_RADIUS,
                })
            end
        end
    end
    addMowers(list)
    return list
end

-- How far (studs) the point is outside every danger zone; negative = inside one.
local function margin(x, z, list)
    local best = math.huge
    -- the ants walk in from both side walls: the strips next to them are the worst place to stand
    local fromWall = math.min(x - LANE_X1, LANE_X2 - x)
    if fromWall < SPAWN_STRIP then
        best = (fromWall - SPAWN_STRIP) * 0.5
    end
    for _, threat in ipairs(list) do
        local dx, dz = x - threat.x, z - threat.z
        local clearance = math.sqrt(dx * dx + dz * dz) - threat.r
        if clearance < best then
            best = clearance
        end
    end
    return best
end

local function arenaBounds()
    local zone = Fields.zone(ANT_FIELD)
    if not zone then
        return nil
    end
    local halfX, halfZ = zone.Size.X / 2 - EDGE, zone.Size.Z / 2 - EDGE
    return zone.Position.X - halfX, zone.Position.X + halfX, zone.Position.Z - halfZ, zone.Position.Z + halfZ
end

-- The safest point within reach of (x, z): the largest margin, the nearest of equals.
local function safestPoint(x, z, list, bounds)
    local minX, maxX, minZ, maxZ = table.unpack(bounds)
    local best, bestMargin, bestDistance = nil, -math.huge, 0
    for _, radius in ipairs({ 8, 16, 26, 40 }) do
        for step = 0, 15 do
            local angle = step * math.pi / 8
            local cx = math.clamp(x + math.cos(angle) * radius, minX, maxX)
            local cz = math.clamp(z + math.sin(angle) * radius, minZ, maxZ)
            local value = margin(cx, cz, list)
            local distance = math.sqrt((cx - x) ^ 2 + (cz - z) ^ 2)
            if value > bestMargin + 0.5 or (math.abs(value - bestMargin) <= 0.5 and distance < bestDistance) then
                best, bestMargin, bestDistance = Vector3.new(cx, 0, cz), value, distance
            end
        end
    end
    return best, bestMargin
end

-- The nearest token inside the arena with at least `clearance` studs to every danger.
local function safeToken(x, z, list, clearance)
    local best, bestDistance
    for _, part in ipairs(Tokens.Providers.tokens()) do
        local position = part.Position
        if Fields.contains(ANT_FIELD, position, 2) and margin(position.X, position.Z, list) >= clearance then
            local distance = math.sqrt((position.X - x) ^ 2 + (position.Z - z) ^ 2)
            if distance <= 70 and (not bestDistance or distance < bestDistance) then
                best, bestDistance = position, distance
            end
        end
    end
    return best
end

-- The challenge itself. Returns why it ended.
local function fightLoop(job)
    local bounds = { arenaBounds() }
    if #bounds < 4 then
        return "no arena"
    end
    local continue = function()
        return Runner.shouldContinue(job)
    end
    -- A sprinkler (the owner's rule), whatever Auto Sprinkler says, as soon as the spot is safe.
    local sprinklerDone = not Sprinklers.needsPlacement(ANT_FIELD)
    local started = os.clock()
    local lastJump = 0
    local outsideFrom = nil
    local list, listAt = {}, -math.huge
    while true do
        local now = os.clock()
        if not Player.alive() then
            return "the character died"
        end
        if not continue() then
            return "interrupted"
        end
        if now - started >= MAX_CHALLENGE then
            return "time limit"
        end
        if now - started >= GRACE and not busy() then
            return "the toy is free again"
        end
        local position = Player.position()
        local humanoid = Player.humanoid()
        if not position or not humanoid then
            return "no character"
        end
        if Fields.contains(ANT_FIELD, position, 8) then
            outsideFrom = nil
        else
            outsideFrom = outsideFrom or now
            if now - outsideFrom >= OUTSIDE_LIMIT then
                return "left the arena"
            end
        end

        if now - listAt >= TICK then
            list, listAt = threats(), now
        end
        local here = margin(position.X, position.Z, list)
        if here < 2 then
            -- inside a danger zone: run to the safest point nearby and jump
            Runner.setStatus("Ant Challenge: dodging")
            local point = safestPoint(position.X, position.Z, list, bounds)
            if point then
                humanoid:MoveTo(Vector3.new(point.X, position.Y, point.Z))
            end
            if now - lastJump > 0.5 then
                Input.jump()
                lastJump = now
            end
        else
            if not sprinklerDone and (here >= 6 or now - started > SPRINKLER_PATIENCE) then
                sprinklerDone = true
                Runner.setStatus("Ant Challenge: placing a sprinkler")
                Sprinklers.place(ANT_FIELD, continue)
            end
            Runner.setStatus("Ant Challenge: farming")
            local token = safeToken(position.X, position.Z, list, 4)
            if token then
                humanoid:MoveTo(Vector3.new(token.X, position.Y, token.Z))
            end
        end
        task.wait(TICK)
    end
end

local function play(job)
    local continue = function()
        return Runner.shouldContinue(job)
    end
    Runner.setStatus("Ant Challenge: going to the platform")
    starting = true
    local ok, reason, why = Toys.activate(TOY, continue)
    if not ok then
        starting = false
        if reason ~= "cancelled" then
            nextPlay = os.clock() + 120
            Logger.warn(("Ant Challenge: could not start it (%s %s)"):format(tostring(reason), tostring(why or "")))
        end
        return
    end
    -- The game spends the pass and moves the character into the arena.
    local deadline = Pace.clock() + ENTER_WAIT
    local entered = false
    while Pace.clock() < deadline and continue() do
        local position = Player.position()
        if position and Fields.contains(ANT_FIELD, position, 4) then
            entered = true
            break
        end
        task.wait(0.25)
    end
    starting = false
    if not entered then
        nextPlay = os.clock() + 120
        Logger.warn("Ant Challenge: the character did not get into the arena (no pass, or a Robo Bear round?)")
        return
    end
    Logger.info("Ant Challenge: started")
    playing = true
    Fields.allowAnt(true)
    FarmState.setNoConvert("antchallenge", true)
    FightItems.begin("Ant Challenge", MAX_CHALLENGE)
    local okLoop, result = pcall(fightLoop, job)
    stop(okLoop and result or ("error: " .. tostring(result)))
end

local function buyPass(job)
    Runner.setStatus("Ant Challenge: buying an Ant Pass")
    local ok, reason, why = Toys.activate(DISPENSER, function()
        return Runner.shouldContinue(job)
    end)
    if ok then
        Logger.info("Ant Challenge: used the Ant Pass Dispenser")
        nextBuy = os.clock() + 60
    elseif reason ~= "cancelled" then
        nextBuy = os.clock() + BUY_RETRY
        Logger.warn(("Ant Challenge: the Ant Pass Dispenser did not work (%s %s)"):format(tostring(reason), tostring(why or "")))
    end
end

-- Auto Quest > Farm Ants: only visit the platform (the challenge itself is Auto Ant Challenge).
local function visit(job)
    local position = Toys.platformPosition(TOY)
    if not position then
        nextVisit = os.clock() + 60
        return
    end
    local arrived, why = Movement.to(position, {
        mode = "Tween",
        tolerance = ARRIVE_TOLERANCE,
        label = TOY,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not arrived then
        if why ~= "cancelled" then
            nextVisit = os.clock() + 60
            Logger.warn("Ant Challenge: could not reach the platform (" .. tostring(why) .. ")")
        end
        return
    end
    Logger.info("Ant Challenge: at the platform (quest task for the Ant Field)")
    local until_ = os.clock() + STAY_SECONDS
    while os.clock() < until_ and Runner.shouldContinue(job) and Player.alive() do
        task.wait(0.5)
    end
    nextVisit = os.clock() + REVISIT_SECONDS
end

function AntChallenge.run(job)
    if AntChallenge.canPlay() then
        play(job)
    elseif AntChallenge.canBuy() then
        buyPass(job)
    elseif questVisit() then
        visit(job)
    end
end

AntChallenge.margin = margin -- exposed for the offline test
AntChallenge.safestPoint = safestPoint

function AntChallenge.isPlaying()
    return playing
end

function AntChallenge.init()
    Runner.register({
        Name = "Ant Challenge",
        TripPauseMax = 0, -- waits by itself (nextTry, nextBuy, nextVisit)
        Priority = PRIORITY,
        Ready = AntChallenge.ready,
        Run = AntChallenge.run,
    })
end

return AntChallenge
