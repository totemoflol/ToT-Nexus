--[[
    Features/Hive/BasicBees.lua
    Part of Auto Progression: no plain Basic Bees in the hive, and later one
    Gifted Basic Bee (Game/BasicPlan.lua decides what to do next).

      progression.nobasic          a Royal Jelly on every plain Basic Bee
      progression.giftedbasic      roll one cell until it holds a Gifted Basic
      progression.giftedbasicbees  ...with at least this many bees

    Royal Jelly and eggs already owned are used first. Royal Jelly for the
    Basic Bees is bought when the honey is there (keeping Keep Honey).
    The Gifted Basic roll takes hundreds of tries on average, at about 10M
    honey each: it leaves ROLL_STOP honey (or Keep Honey, if that is more) and
    begins, also after it had to stop, with ROLL_SPEND on top of that. With a
    line of 10M an account of 35 bees spent everything it earned on it. The Royal Jelly
    for it is bought: the owned ones are what crafting needs.

    It is a Runner job: it goes to the hive, does a batch and hands back.
    It does nothing while Auto Build Hive is on (the plan decides then).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local HiveBuilder = require("Features/Hive/HiveBuilder")
local BasicPlan = require("Game/BasicPlan")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local BasicBees = {}

local ROYAL_JELLY, BASIC = "RoyalJelly", "Basic"
local ROLL_STOP = 10e9 -- honey the Gifted Basic roll leaves alone
local ROLL_SPEND = 10e9 -- ...and what must be there on top of that before it begins
local STEP_WAIT = 0.7 -- seconds between two uses
local MAX_PER_BATCH = 60
local CHECK_EVERY = 10
local RETRY_PAUSE = 180 -- after a use the game did not accept
local NEAR_HIVE = 12

local nextAt, lastCheck = 0, -math.huge
-- The action found by ready(). It stays set while the job runs: Runner.shouldContinue asks
-- ready() again during the run, and a cleared one cancelled the trip to the hive at once.
local pending = nil
local rollCell = nil
local startedRolling = false

local function keepHoney()
    return math.max(tonumber(Config.get("progression.keephoney")) or 0, 0)
end

local function options()
    local rolling = Config.get("progression.giftedbasic") == true
        and Player.honey() >= math.max(keepHoney(), ROLL_STOP) + (startedRolling and 0 or ROLL_SPEND)
        and Hive.beeCount() >= (tonumber(Config.get("progression.giftedbasicbees")) or 35)
    return {
        replace = Config.get("progression.nobasic") == true,
        gifted = rolling,
        rarityOf = Data.rarityOf,
        rollCell = rollCell,
    }
end

-- true when the item is owned, or can be bought now within what the step may spend
local function canGet(item, rolling)
    if GameModules.itemCount(item) >= 1 then
        return true
    end
    local price = GameModules.price(item, "Eggs")
    if not price or #price.materials > 0 then
        return false
    end
    local keep = rolling and math.max(keepHoney(), ROLL_STOP) or keepHoney()
    return Player.honey() - price.honey >= keep
end

local function possible()
    local choice = options()
    startedRolling = startedRolling and choice.gifted
    local action = BasicPlan.next(Hive.cells(), choice)
    if not action then
        return nil
    end
    local item = action.kind == "jelly" and ROYAL_JELLY or BASIC
    if not canGet(item, action.rolling) then
        -- spent: no single tries at the line, it saves up again
        startedRolling = false
        return nil
    end
    action.item = item
    return action
end

local function nearHive()
    local position, hive = Player.position(), Player.hivePosition()
    if not (position and hive) then
        return true
    end
    return (Vector3.new(position.X, 0, position.Z) - Vector3.new(hive.X, 0, hive.Z)).Magnitude <= NEAR_HIVE
end

local function goToHive(job)
    if nearHive() then
        return true
    end
    local target = Player.hivePosition()
    if not target then
        return false
    end
    Runner.setStatus("Basic bees: going to the hive")
    Movement.to(target, {
        tolerance = 8,
        label = "Basic bees",
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    return nearHive()
end

local function use(action)
    local owned = GameModules.itemCount(action.item)
    if owned < 1 or (action.rolling and action.item == ROYAL_JELLY) then
        local bought, why = HiveBuilder.buy(action.item)
        if not bought and owned < 1 then
            return false, why
        end
    end
    local before = Hive.cellAt(action.x, action.y)
    local ok, err = Remotes.event("ConstructHiveCellFromEgg", action.x, action.y, action.item, 1, false)
    if not ok then
        return false, tostring(err)
    end
    local changed = Util.waitFor(function()
        local now = Hive.cellAt(action.x, action.y)
        return now ~= nil and before ~= nil and (now.type ~= before.type or now.gifted ~= before.gifted)
    end, 3, 0.2)
    -- an egg can give the same bee again (not on a Basic Bee); a jelly on a Basic Bee must change it
    if not changed and action.kind == "jelly" then
        return false, "the Royal Jelly changed nothing"
    end
    local now = Hive.cellAt(action.x, action.y)
    Logger.info(("Basic bees: %s on %d,%d: %s -> %s%s"):format(
        action.kind == "jelly" and "Royal Jelly" or "Basic egg", action.x, action.y,
        before and before.type or "?", now and now.type or "?", now and now.gifted and " (gifted)" or ""))
    return true
end

local function enabled()
    return Config.get("progression.enabled") == true and Config.get("hive.autobuild") ~= true
        and not HiveBuilder.rolling() -- it replaces the weakest bees itself
end

local function ready()
    if not enabled() or Hive.owned() == nil or os.clock() < nextAt then
        return false
    end
    if os.clock() - lastCheck >= CHECK_EVERY then
        lastCheck = os.clock()
        pending = Hive.ready() and possible() or nil
    end
    return pending ~= nil
end

local function batch(job)
    for _ = 1, MAX_PER_BATCH do
        if not Runner.shouldContinue(job) or not enabled() then
            return
        end
        local action = possible()
        if not action then
            break
        end
        if not goToHive(job) then
            break
        end
        Runner.setStatus(action.rolling and "Basic bees: rolling for a Gifted Basic Bee"
            or "Basic bees: Royal Jelly on a Basic Bee")
        local ok, why = use(action)
        if not ok then
            Logger.warn("Basic bees: " .. tostring(why))
            nextAt = os.clock() + RETRY_PAUSE
            return
        end
        if action.rolling then
            startedRolling = true
            rollCell = { x = action.x, y = action.y }
            if BasicPlan.hasGiftedBasic(Hive.cells()) then
                Logger.success("Basic bees: got a Gifted Basic Bee")
                rollCell, startedRolling = nil, false
                break
            end
        end
        task.wait(STEP_WAIT)
    end
end

local function run(job)
    batch(job)
    pending = nil
    lastCheck = os.clock() - CHECK_EVERY + 2 -- look again shortly
end

-- One line for the Progression section ("" when there is nothing to say).
function BasicBees.status()
    if not enabled() then
        return ""
    end
    local plain = 0
    for _, cell in ipairs(Hive.cells()) do
        if not cell.locked and cell.type == "BasicBee" and not cell.gifted then
            plain += 1
        end
    end
    local parts = {}
    if plain > 0 and Config.get("progression.nobasic") == true then
        table.insert(parts, ("%d Basic Bees to change"):format(plain))
    end
    if startedRolling then
        table.insert(parts, "rolling for a Gifted Basic")
    end
    return table.concat(parts, ", ")
end

function BasicBees.init()
    Runner.register({
        Name = "Basic bees",
        Priority = 78, -- below the hive builder (79), above the hunter (70). No StuckWatch: it stands at the hive on purpose
        Ready = ready,
        Run = run,
    })
    for _, flag in ipairs({ "progression.enabled", "progression.nobasic", "progression.giftedbasic", "progression.giftedbasicbees" }) do
        Config.onChanged(flag, function()
            nextAt, lastCheck, pending = 0, -math.huge, nil
        end)
    end
end

return BasicBees
