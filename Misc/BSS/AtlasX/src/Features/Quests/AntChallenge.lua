--[[
    Features/Quests/AntChallenge.lua
    The Ant Challenge (Combat > Ant Challenge: Auto Ant Challenge, Use Ant Pass)
    and the Auto Quest > Farm Ants visit.

    The Ant Field cannot be farmed in the normal way: it is the arena of the
    Ant Challenge toy (workspace.Toys["Ant Challenge"], platform near
    (91, 30, 545); Requirements: 1 "AntPass" item, not during a Robo Bear
    Challenge round; Cooldown 20 s; a Busy value is true while it is played).
    What Atlas does (handler 129, pass5-named.lua 29713-30500) and Atlas X does:

      Auto Challenge  (ant.enabled)  with 20 or more bees, an Ant Pass and the toy not
                      busy: go to the platform, press Activate (the game spends the pass
                      and puts the character in the arena), then farm the Ant Field like
                      any field. The owner's description: avoid the ants, farm there, and
                      plant a sprinkler (a Supreme Saturator or any sprinkler).
      Use Ant Pass    (ant.antpass)  with no Ant Pass and 20 or more bees, buy one at the
                      Ant Pass Dispenser (it costs Tickets, Atlas looks at it when it has
                      fewer than 10 passes).

    While the challenge runs: Autofarm is pointed at "Ant Field" through FarmState
    (Fields.allowAnt lets it farm there), a sprinkler is placed even when Auto Sprinkler is
    off (Autofarm.run), the trip to the hive is held back (FarmState.setNoConvert: leaving
    the arena ends the challenge), Mob Avoidance jumps away from chasing ants, and Stingers
    can be used (fight name "Ant Challenge" in the whitelists). The challenge ends when the
    toy's Busy turns false, the character is out of the arena for 10 s, or after 10 minutes.

    The farm-ants quest visit (Auto Quest > Farm Ants) is kept: when a quest task asks for the
    Ant Field and the challenge is not on, the character goes to the platform and waits a few
    seconds, every 5 minutes.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Runner = require("Features/Runner")
local FarmState = require("Features/Farming/FarmState")
local FightItems = require("Features/Combat/FightItems")
local Fields = require("Game/Fields")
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
local WATCH = "antchallenge.watch"

local playing = false
local starting = false -- from pressing Activate until the character stands in the arena
local enteredAt, outsideSince = 0, nil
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
    local stats = GameModules.stats()
    return stats and type(stats.Eggs) == "table" and tonumber(stats.Eggs[item]) or 0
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

-- `starting` keeps the job "ready" after the pass is spent: the Runner asks the job itself
-- whether it should go on (Runner.shouldContinue), and without a pass canPlay() is false.
function AntChallenge.ready()
    return starting or AntChallenge.canPlay() or AntChallenge.canBuy() or questVisit()
end

-- Back to normal: farming goes back to the chosen field and converting is allowed again.
local function stop(reason)
    if not playing then
        return
    end
    playing = false
    Fields.allowAnt(false)
    FarmState.clearOverride("antchallenge")
    FarmState.setNoConvert("antchallenge", false)
    FightItems.finish()
    TaskManager:Cancel(WATCH)
    nextPlay = os.clock() + AFTER_CHALLENGE
    Logger.info("Ant Challenge: over (" .. reason .. ")")
end

local function watchStep()
    if not playing then
        return false
    end
    local now = os.clock()
    local position = Player.position()
    local inside = position ~= nil and Fields.contains(ANT_FIELD, position, 8)
    if inside then
        outsideSince = nil
    else
        outsideSince = outsideSince or now
    end
    if outsideSince and now - outsideSince >= OUTSIDE_LIMIT then
        stop("left the arena")
    elseif now - enteredAt >= GRACE and not busy() then
        stop("the toy is free again")
    elseif now - enteredAt >= MAX_CHALLENGE then
        stop("time limit")
    end
    return true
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
    local deadline = os.clock() + ENTER_WAIT
    local entered = false
    while os.clock() < deadline and continue() do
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
    Logger.info("Ant Challenge: started, farming the Ant Field")
    playing = true
    enteredAt, outsideSince = os.clock(), nil
    Fields.allowAnt(true)
    FarmState.setNoConvert("antchallenge", true)
    FarmState.setOverride("antchallenge", ANT_FIELD, 60, "Ant Challenge")
    FightItems.begin("Ant Challenge", MAX_CHALLENGE)
    TaskManager:Loop(WATCH, 1, watchStep)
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

function AntChallenge.isPlaying()
    return playing
end

function AntChallenge.init()
    Runner.register({
        Name = "Ant Challenge",
        Priority = PRIORITY,
        Ready = AntChallenge.ready,
        Run = AntChallenge.run,
    })
end

return AntChallenge
