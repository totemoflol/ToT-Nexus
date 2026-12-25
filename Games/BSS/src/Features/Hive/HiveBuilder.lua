--[[
    Features/Hive/HiveBuilder.lua
    Auto Build Hive (Hive tab): makes the hive match the plan over time.

    The plan (Game/HivePlan.lua) is a "Cell Pattern" (a bee for chosen cells) or "Bee Counts" (how
    many of each bee). A pattern is followed cell by cell only with Follow Exact Positions (hive.strict);
    otherwise Tadpole, Precise, Precise, Precise is met by a Tadpole in any one of those cells. Each step is one of
        hatch   a Basic egg into an empty cell that the plan needs filled
                ConstructHiveCellFromEgg(x, y, "Basic", 1, false)
        roll    Royal Jelly on a cell until it holds a bee the plan wants
                ConstructHiveCellFromEgg(x, y, "RoyalJelly", 1, false)   (the call Atlas and the Bee Roller use)
    It works in short batches as a Runner job, so the farmer goes back to farming in between and the
    hive is built "over time".

    Two plans can be built, the first that applies:
        the Hive tab's grid, while Auto Build is on (hive.autobuild)
        the hive stage Auto Progression has reached (progression.buildhive), which never changes the grid

    Budget: hive.rjbudget is the most Royal Jelly the builder may use in total; hive.rjused counts
    what it has used (Reset on the Hive tab). With Buy Royal Jelly on it buys more when it has none,
    but ONLY when the game's own price list (ItemPackages.GetCost) offers "RoyalJelly" for honey or
    for items you hold; otherwise it uses the Royal Jelly you already have. It never opens a Robux
    purchase. Basic eggs are bought for honey when Buy Basic Eggs is on.

    Safety: a bee that is gifted, or of the rarity chosen in "Protect Bees From" or above, is never
    replaced; an unknown (event) bee counts as precious. The game's "are you sure?" prompts for rolling
    legendary / mythic bees are switched off first, the same as the Bee Roller does.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Binder = require("Features/Binder")
local Runner = require("Features/Runner")
local AutoProgression = require("Features/Progression/AutoProgression")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local HiveComps = require("Game/HiveComps")
local HivePlan = require("Game/HivePlan")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local HiveBuilder = {}

local MAX_PER_BATCH = 25 -- actions before the farmer gets the character back
local STEP_WAIT = 1.0 -- seconds between two actions
local BATCH_PAUSE = 25 -- seconds the builder waits after a batch
local DONE_PAUSE = 120 -- when the plan is met (the hive may change)
local BLOCKED_PAUSE = 180 -- when it cannot go on (protected bee, no eggs, budget used)
local NEAR_HIVE = 12 -- studs from the hive before it acts
local CHECK_EVERY = 5 -- seconds between two looks at the hive when it is not running
local ROYAL_JELLY = "RoyalJelly"
local BASIC = "Basic"

local statusText = "Off"
local nextAt = 0
local lastCheck, lastAction = -math.huge, nil
local promptsOff = false

function HiveBuilder.status()
    return statusText
end

local function setStatus(text)
    statusText = text
    Runner.setStatus("Hive builder: " .. text)
end

-- ---------------------------------------------------------------------------
-- the plan and the next action

-- mode, cells, counts of a route's hive stage.
function HiveBuilder.stagePlan(stage)
    if type(stage.Cells) == "table" then
        return HivePlan.MODE_PATTERN, stage.Cells, HivePlan.counts(stage.Cells)
    end
    local comp = HiveComps.get(stage.Data)
    return HivePlan.MODE_COUNTS, {}, comp and comp.bees or {}
end

local function currentStage()
    return Config.get("hive.autobuild") ~= true and AutoProgression.hiveStage() or nil
end

local function planParts()
    local stage = currentStage()
    if stage then
        return HiveBuilder.stagePlan(stage)
    end
    return Config.get("hive.planmode"), Config.get("hive.plancells") or {}, Config.get("hive.plancounts") or {}
end

local function context()
    return {
        rank = function(beeType)
            return HivePlan.rank(beeType, Data.rarityOf)
        end,
        protectRank = HivePlan.protectRank(Config.get("hive.protect")),
        protectGifted = true,
        strict = Config.get("hive.strict") == true and currentStage() == nil,
    }
end

function HiveBuilder.nextAction()
    local mode, planCells, planCounts = planParts()
    if next(planCells) == nil and next(planCounts) == nil then
        return { kind = "blocked", reason = "the plan is empty" }
    end
    local ctx = context()
    local action = HivePlan.nextAction(Hive.cells(), mode, planCells, planCounts, ctx)
    local why = action.kind == "hatch" and HiveBuilder.noEgg()
    if why then
        -- no egg for the empty cells now: go on with the bees that are there
        ctx.canHatch = false
        action = HivePlan.nextAction(Hive.cells(), mode, planCells, planCounts, ctx)
        if action.kind ~= "roll" then
            return { kind = "blocked", reason = why }
        end
    end
    return action
end

-- ---------------------------------------------------------------------------
-- stock, prices, budget

local itemCount = GameModules.itemCount

function HiveBuilder.royalJellyLeft()
    local budget = tonumber(Config.get("hive.rjbudget")) or 0
    local used = tonumber(Config.get("hive.rjused")) or 0
    return math.max(budget - used, 0)
end

-- true when `price` ({ honey, materials = { { Type, Amount } } }) can be paid now. A stage of the
-- route keeps to Auto Progression's Keep Honey.
local function affordable(price)
    local keep = currentStage() and tonumber(Config.get("progression.keephoney")) or 0
    if Player.honey() - keep < price.honey then
        return false
    end
    for _, material in ipairs(price.materials) do
        if itemCount(material.Type) < material.Amount then
            return false
        end
    end
    return true
end

-- Why no Basic egg can be had now, or nil.
function HiveBuilder.noEgg()
    if itemCount(BASIC) >= 1 then
        return nil
    elseif Config.get("hive.buybasic") ~= true then
        return "no Basic eggs (Buy Basic Eggs is off)"
    end
    local price = GameModules.price(BASIC, "Eggs")
    if not price then
        return "no Basic eggs, and the shop has none"
    end
    return not affordable(price) and ("saving for a Basic egg (%s honey)"):format(Util.formatNumber(price.honey)) or nil
end

local function waitForCount(name, above, seconds)
    return Util.waitFor(function()
        return itemCount(name) > above
    end, seconds, 0.25)
end

-- Buys one `item` when the game lists a price for it and it can be paid. Returns true when the count went up.
local function buy(item)
    local price = GameModules.price(item, "Eggs")
    if not price then
        return false, "the game does not sell " .. item .. " for in-game currency"
    end
    if not affordable(price) then
        return false, "cannot pay for " .. item .. " yet"
    end
    local before = itemCount(item)
    local ok, err = Remotes.purchase(item, "Eggs", 1)
    if not ok then
        return false, "the purchase failed: " .. tostring(err)
    end
    if waitForCount(item, before, 3) then
        return true
    end
    return false, "the purchase was not received"
end

local function disablePrompts()
    if promptsOff then
        return
    end
    promptsOff = true
    for _, setting in ipairs({ "RollToLegendary", "RollToMythic", "RollToMutation", "RollToGifted" }) do
        Remotes.setPlayerSetting(setting, false)
    end
end

-- ---------------------------------------------------------------------------
-- steps. Each returns "ok" (did something), or "stop", pause, text

local function hatch(action)
    if itemCount(BASIC) < 1 then
        if Config.get("hive.buybasic") ~= true then
            return "stop", BLOCKED_PAUSE, "no Basic eggs (Buy Basic Eggs is off)"
        end
        local bought, why = buy(BASIC)
        if not bought then
            return "stop", BLOCKED_PAUSE, "no Basic eggs: " .. tostring(why)
        end
    end
    setStatus(("hatching a Basic egg at %d,%d"):format(action.x, action.y))
    local ok, err = Remotes.event("ConstructHiveCellFromEgg", action.x, action.y, BASIC, 1, false)
    if not ok then
        return "stop", BLOCKED_PAUSE, "hatching failed: " .. tostring(err)
    end
    local filled = Util.waitFor(function()
        local now = Hive.cellAt(action.x, action.y)
        return now ~= nil and not Hive.isEmptyType(now.type)
    end, 4, 0.25)
    if not filled then
        return "stop", BLOCKED_PAUSE, ("the egg at %d,%d did not hatch"):format(action.x, action.y)
    end
    Logger.success(("Hive builder: hatched a Basic egg at %d,%d"):format(action.x, action.y))
    return "ok"
end

local function roll(action)
    if HiveBuilder.royalJellyLeft() < 1 then
        local budget = tonumber(Config.get("hive.rjbudget")) or 0
        if budget <= 0 then
            return "stop", BLOCKED_PAUSE, "the Royal Jelly budget is 0 (set one in Hive > Auto Build)"
        end
        return "stop", BLOCKED_PAUSE, ("the Royal Jelly budget is used up (%d of %d)"):format(
            tonumber(Config.get("hive.rjused")) or 0,
            budget
        )
    end
    if itemCount(ROYAL_JELLY) < 1 then
        if Config.get("hive.buyrj") ~= true then
            return "stop", BLOCKED_PAUSE, "no Royal Jelly (Buy Royal Jelly is off)"
        end
        local bought, why = buy(ROYAL_JELLY)
        if not bought then
            return "stop", BLOCKED_PAUSE, "no Royal Jelly: " .. tostring(why)
        end
        Logger.info("Hive builder: bought a Royal Jelly")
    end
    disablePrompts()
    local before = Hive.cellAt(action.x, action.y)
    local jellyBefore = itemCount(ROYAL_JELLY)
    setStatus(("Royal Jelly on %d,%d (%d left in the budget)"):format(action.x, action.y, HiveBuilder.royalJellyLeft()))
    local ok, err = Remotes.event("ConstructHiveCellFromEgg", action.x, action.y, ROYAL_JELLY, 1, false)
    if not ok then
        return "stop", BLOCKED_PAUSE, "Royal Jelly failed: " .. tostring(err)
    end
    -- wait for the cell to change (a new bee, or the gifted flag)
    Util.waitFor(function()
        local now = Hive.cellAt(action.x, action.y)
        return now ~= nil and before ~= nil and (now.type ~= before.type or now.gifted ~= before.gifted)
    end, 3, 0.2)
    local spent = math.max(jellyBefore - itemCount(ROYAL_JELLY), 0)
    if spent < 1 then
        spent = 1 -- the count has not caught up yet: the call went through, so it counts as one
    end
    Config.set("hive.rjused", (tonumber(Config.get("hive.rjused")) or 0) + spent)
    local now = Hive.cellAt(action.x, action.y)
    Logger.info(
        ("Hive builder: Royal Jelly on %d,%d: %s -> %s (%d used)"):format(
            action.x,
            action.y,
            before and before.type or "?",
            now and now.type or "?",
            tonumber(Config.get("hive.rjused")) or 0
        )
    )
    return "ok"
end

-- ---------------------------------------------------------------------------
-- the Runner job

HiveBuilder.buy = buy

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
    setStatus("going to the hive")
    Movement.to(target, {
        tolerance = 8,
        label = "Hive builder",
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    return nearHive()
end

local function enabled()
    return Config.get("hive.autobuild") == true or currentStage() ~= nil
end
HiveBuilder.enabled = enabled

-- true while Royal Jelly is being used towards a plan
function HiveBuilder.rolling()
    return enabled() and lastAction ~= nil and lastAction.kind == "roll"
end

-- Why no Royal Jelly can be used now (looked at before the trip to the hive), or nil.
local function noJelly()
    if HiveBuilder.royalJellyLeft() < 1 then
        return (tonumber(Config.get("hive.rjbudget")) or 0) <= 0 and "set a Royal Jelly Budget to let it roll bees"
            or "the Royal Jelly budget is used up"
    elseif itemCount(ROYAL_JELLY) < 1 and Config.get("hive.buyrj") ~= true then
        return "no Royal Jelly (Buy Royal Jelly is off)"
    end
    return nil
end

local function ready()
    if not enabled() or Hive.owned() == nil or os.clock() < nextAt then
        return false
    end
    if os.clock() - lastCheck >= CHECK_EVERY then
        lastCheck = os.clock()
        if not Hive.ready() then
            lastAction = nil
            return false
        end
        lastAction = HiveBuilder.nextAction()
        local why = lastAction.kind == "roll" and noJelly()
        if why then
            lastAction = { kind = "blocked", reason = why }
        end
        if lastAction.kind == "done" then
            statusText = "the hive matches the plan"
            nextAt = os.clock() + DONE_PAUSE
        elseif lastAction.kind == "blocked" then
            statusText = "waiting: " .. tostring(lastAction.reason)
            nextAt = os.clock() + BLOCKED_PAUSE
        end
    end
    return lastAction ~= nil and (lastAction.kind == "hatch" or lastAction.kind == "roll")
end

local function run(job)
    for _ = 1, MAX_PER_BATCH do
        if not Runner.shouldContinue(job) then
            return
        end
        local action = HiveBuilder.nextAction()
        if action.kind == "done" then
            setStatus("the hive matches the plan")
            Logger.success("Hive builder: the hive matches the plan")
            nextAt = os.clock() + DONE_PAUSE
            lastAction = action
            return
        end
        if action.kind == "blocked" then
            setStatus("waiting: " .. tostring(action.reason))
            Logger.info("Hive builder: " .. tostring(action.reason))
            nextAt = os.clock() + BLOCKED_PAUSE
            lastAction = action
            return
        end
        if not goToHive(job) then
            return
        end
        local result, pause, why
        if action.kind == "hatch" then
            result, pause, why = hatch(action)
        else
            result, pause, why = roll(action)
        end
        if result ~= "ok" then
            setStatus("waiting: " .. tostring(why))
            Logger.warn("Hive builder: " .. tostring(why))
            nextAt = os.clock() + (pause or BLOCKED_PAUSE)
            lastAction = nil
            return
        end
        task.wait(STEP_WAIT)
    end
    setStatus("next batch soon")
    nextAt = os.clock() + BATCH_PAUSE
    lastAction = nil
end

function HiveBuilder.resetUsed()
    Config.set("hive.rjused", 0)
    nextAt = 0
    lastCheck = -math.huge
end

function HiveBuilder.init()
    Runner.register({
        Name = "Hive builder",
        Priority = 79, -- below the planters (80), above the hunter (70). No StuckWatch: it stands at the hive on purpose
        Ready = ready,
        Run = run,
    })
    Binder.toggle("hive.autobuild", function()
        statusText = "starting"
        nextAt = 0
        lastCheck = -math.huge
        promptsOff = false
    end, function()
        statusText = "Off"
    end)
    -- a changed plan or setting is looked at again at once
    for _, flag in ipairs({ "hive.planmode", "hive.plancells", "hive.plancounts", "hive.strict", "hive.protect", "hive.rjbudget", "hive.buyrj", "progression.route", "progression.buildhive", "progression.enabled" }) do
        Config.onChanged(flag, function()
            nextAt = 0
            lastCheck = -math.huge
        end)
    end
end

return HiveBuilder
