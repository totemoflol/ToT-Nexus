--[[
    Features/Quests/QuestFeeding.lua
    Quests > Farm Quests > Feed Bees (autoquest.feedbees, off by default: it uses up treats and fruit). Two kinds
    of quest tasks:

        "Raise 8 Bees to Level 8."    (Mother Bear) Treats to the bees that lack the least for that level
        "Feed 25 Blueberries ..."     that many, to such a bee, else to the one that is replaced last. Fruit
                                      that is not there is farmed first, in the field that drops it

    Bees are never fed for anything but a quest.

    Read live 2026-12-24: stats.Honeycomb.x5.y4 = { Bond, Lvl, Type ... }, Bond counted from the first day;
    BeeStats.LvlToTotalBond(8) = 80,000, and a Treat gives 10. A Treat costs 100 honey at first and 100 more
    with each one bought, 10,000 at most. Missing ones are bought only when all the task still takes fits in
    autoquest.treatlimit (0: never), Keep Honey is left alone.

    Only food of FOOD: a Star Treat and an Atomic Treat count as food too, and would be gone for good; a
    Neonberry and a Bitterberry change the bee.

    Quest farming (Features/Quests/QuestFarming) reads the quests and hands a task over with
    QuestFeeding.want; the Runner job here goes to the hive and feeds, with the call the game's own egg
    menu uses: ConstructHiveCellFromEgg(x, y, item, amount, false).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Backoff = require("Core/Backoff")
local Config = require("Configuration/ConfigManager")
local Data = require("Game/Data")
local Env = require("Core/Env")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local HivePlan = require("Game/HivePlan")
local Logger = require("Core/Logger")
local Materials = require("Features/Progression/Materials")
local Player = require("Game/Player")
local QuestData = require("Game/QuestData")
local Remotes = require("Game/Remotes")
local Runner = require("Features/Runner")
local Shop = require("Game/Shop")
local Trip = require("Features/Trip")
local Util = require("Core/Util")

local QuestFeeding = {}

local TREAT, TREAT_BOND = "Treat", 10
local FOOD = { Treat = true, SunflowerSeed = true, Strawberry = true, Blueberry = true, Pineapple = true, MoonCharm = true, GingerbreadBear = true }
local SPENT = "autoquest.treatspent" -- "quest/task" -> honey, this account's own
local ANSWER_SECONDS = 6 -- a feeding shows by then
local PER_VISIT = 15 -- bees fed in one go

QuestFeeding.needs = {} -- item -> true: quests are short of it (Features/Toys/Dispensers)

local tries = Backoff.new(120, 1800) -- tasks whose feeding or purchase did not work
local wanted = nil -- what `plan` found last
local busy = false

local function keyOf(quest, questTask)
    return quest.Name .. "/" .. questTask.Index
end

function QuestFeeding.isFood(item)
    local _, info = GameModules.item(item)
    return info ~= nil and tonumber(info.TreatValue) ~= nil
end

-- The bees with their bond: { { x, y, type, level, bond } }.
local function bees()
    local stats = GameModules.stats()
    local list = {}
    for x, column in pairs(stats and type(stats.Honeycomb) == "table" and stats.Honeycomb or {}) do
        for y, bee in pairs(type(column) == "table" and column or {}) do
            local cellX, cellY = tonumber(string.match(tostring(x), "%d+")), tonumber(string.match(tostring(y), "%d+"))
            if type(bee) == "table" and cellX and cellY and tonumber(bee.Lvl) then
                table.insert(list, { x = cellX, y = cellY, type = tostring(bee.Type), level = bee.Lvl, bond = tonumber(bee.Bond) or 0 })
            end
        end
    end
    return list
end

local function bondFor(level)
    local module = GameModules.get("BeeStats")
    if not (module and type(module.LvlToTotalBond) == "function") then
        return nil
    end
    local ok, bond = Env.gameCall(module.LvlToTotalBond, level)
    return ok and tonumber(bond) or nil
end

-- The bees below `level`, the closest first: { bee fields, treats = what it takes }; and how many are there.
local function below(level)
    local total, list, there = bondFor(level), {}, 0
    if not total then
        return nil
    end
    for _, bee in ipairs(bees()) do
        if bee.level >= level then
            there += 1
        else
            bee.treats = math.max(math.ceil((total - bee.bond) / TREAT_BOND), 1)
            table.insert(list, bee)
        end
    end
    table.sort(list, function(a, b)
        if a.treats ~= b.treats then
            return a.treats < b.treats
        end
        return a.y * 10 + a.x < b.y * 10 + b.x
    end)
    return list, there
end

local function isLevelTask(questTask)
    return questTask.Type == "Have Bees" and tonumber(questTask.Level) ~= nil
end

-- Who gets what a quest wants fed: a bee an open level task needs, else the one that is replaced last.
local function hungry()
    local givers = Config.get("autoquest.npcs")
    for _, quest in ipairs(QuestData.active() or {}) do
        for _, questTask in ipairs((quest.NPC == nil or givers[quest.NPC]) and quest.Tasks or {}) do
            local list = isLevelTask(questTask) and not questTask.Done and below(questTask.Level)
            if list and list[1] then
                return list[1]
            end
        end
    end
    local best, bestRank
    for _, cell in ipairs(Hive.cells()) do
        if not cell.locked and not Hive.isEmptyType(cell.type) then
            local rank = HivePlan.rank(cell.type, Data.rarityOf) + (cell.gifted and 100 or 0)
            if not best or rank > bestRank then
                best, bestRank = cell, rank
            end
        end
    end
    return best
end

-- Treats that are missing: whether and for how much they can be had. `all`: what the whole task still takes
-- beyond those that are there; `now`: for the next feeding.
local function shopFor(key, all, now)
    QuestFeeding.needs[TREAT] = true
    local limit = tonumber(Config.get("autoquest.treatlimit")) or 0
    if limit <= 0 then
        return nil, ("%s Treats short (Buy Treats For is 0)"):format(Util.formatNumber(now))
    end
    local spent = tonumber((Config.get(SPENT) or {})[key]) or 0
    local whole, cost = Shop.cost(TREAT, all), Shop.cost(TREAT, now)
    if not (whole and cost) then
        return nil, "the shop does not sell Treats"
    elseif spent + whole > limit then
        return nil, ("Treats for %s honey are missing, more than Buy Treats For allows"):format(Util.formatNumber(whole))
    elseif Player.honey() - (tonumber(Config.get("progression.keephoney")) or 0) < cost then
        return nil, ("saving %s honey for Treats"):format(Util.formatNumber(cost))
    end
    return { amount = now }
end

local function raise(quest, questTask)
    local need = questTask.Need or questTask.Amount or 1
    local list, there = below(questTask.Level)
    if not list then
        return nil, "the game's levels cannot be read"
    elseif there >= need then
        return nil, "all are there, the quest has not counted them yet"
    elseif there + #list < need then
        return nil, ("it wants %d bees, you have %d"):format(need, there + #list)
    end
    local all = 0
    for index = 1, need - there do
        all += list[index].treats
    end
    local bee, have = list[1], GameModules.itemCount(TREAT)
    local feed = { item = TREAT, amount = bee.treats, x = bee.x, y = bee.y, type = bee.type, level = questTask.Level, bond = bee.bond }
    if have < bee.treats then
        local buy, why = shopFor(keyOf(quest, questTask), all - have, bee.treats - have)
        if not buy then
            return nil, why
        end
        feed.buy = buy.amount
    end
    return feed
end

local function give(quest, questTask)
    local item = GameModules.item(questTask.Item)
    if not FOOD[item] then
        return nil, "left to you: it changes a bee, or is gone for good"
    end
    local amount = math.max(math.ceil((questTask.Need or questTask.Amount or 0) - (questTask.Have or 0)), 1)
    local have = GameModules.itemCount(item)
    local feed = { item = item, amount = amount, have = questTask.Have or 0 }
    if have < amount then
        local field = Materials.TOKENS[item] and Materials.fieldOfToken(Materials.TOKENS[item])
        if item == TREAT then
            local buy, why = shopFor(keyOf(quest, questTask), amount - have, amount - have)
            if not buy then
                return nil, why
            end
            feed.buy = buy.amount
        elseif field then
            return nil, nil, { field = field, token = Materials.TOKENS[item] }
        else
            QuestFeeding.needs[item] = true
            return nil, ("you have %s of %s"):format(Util.formatNumber(have), Util.formatNumber(amount))
        end
    end
    local bee = hungry()
    if not bee then
        return nil, "no bee to feed"
    end
    feed.x, feed.y, feed.type = bee.x, bee.y, bee.type
    return feed
end

--[[
    What to do for a task that wants bees fed: { key, item, amount, x, y, type, buy = Treats to buy first }; or nil
    and why not; or nil, nil, { field, token } when the fruit has to be farmed first.
]]
function QuestFeeding.plan(quest, questTask)
    local key = keyOf(quest, questTask)
    if tries:Waiting(key) then
        return nil, "feeding did not count, tried again later"
    end
    local feed, why, farm = (isLevelTask(questTask) and raise or give)(quest, questTask)
    if feed then
        feed.key, feed.quest, feed.index = key, quest.Name, questTask.Index
    end
    return feed, why, farm
end

-- From quest farming: the task to do next, nil for none.
function QuestFeeding.want(feed)
    wanted = feed
end

-- The same task as it stands now: its quest and itself, nil when it is done or gone.
local function taskOf(feed)
    for _, quest in ipairs(QuestData.active() or {}) do
        local questTask = quest.Name == feed.quest and quest.Tasks[feed.index]
        if questTask and not questTask.Done then
            return quest, questTask
        end
    end
    return nil
end

local function counted(feed)
    if feed.level then
        for _, bee in ipairs(bees()) do
            if bee.x == feed.x and bee.y == feed.y then
                return bee.bond > feed.bond or bee.level >= feed.level
            end
        end
        return false
    end
    local _, questTask = taskOf(feed)
    return questTask == nil or (questTask.Have or 0) > feed.have
end

local function buy(feed)
    local came, paid = Shop.buy(TREAT, feed.buy)
    if came < 1 then
        return false, paid
    end
    local spent, active = {}, {}
    for _, quest in ipairs(QuestData.active() or {}) do -- quests that are over are forgotten
        for _, questTask in ipairs(quest.Tasks) do
            active[keyOf(quest, questTask)] = true
        end
    end
    for key, honey in pairs(Config.get(SPENT) or {}) do
        spent[key] = active[key] and honey or nil
    end
    spent[feed.key] = (tonumber(spent[feed.key]) or 0) + paid
    Config.set(SPENT, spent)
    Logger.info(("Quest feeding: bought %d Treats for %s honey"):format(came, Util.formatNumber(paid)))
    return true
end

local function visit(job)
    local first = wanted
    local arrived, why = Trip.go(job, Player.hivePosition(), "the hive to feed bees", 8)
    if not arrived then
        if why ~= "cancelled" then
            tries:Fail(first.key)
        end
        return
    end
    for _ = 1, PER_VISIT do
        local quest, questTask = taskOf(first)
        local feed = quest and QuestFeeding.plan(quest, questTask)
        if not feed or not Runner.shouldContinue(job) then
            return
        end
        local ok, problem = true, nil
        if feed.buy then
            ok, problem = buy(feed)
        end
        if ok then
            Runner.setStatus(("Feeding %s %s"):format(Util.formatNumber(feed.amount), feed.item))
            ok, problem = Remotes.event("ConstructHiveCellFromEgg", feed.x, feed.y, feed.item, feed.amount, false)
            ok = ok and Util.waitFor(function()
                return counted(feed)
            end, ANSWER_SECONDS, 0.3)
        end
        if not ok then
            Logger.warn(("[Quest FAIL] feeding for %s did not count (%s), trying again in %s"):format(feed.quest,
                type(problem) == "string" and problem or "no change", Util.formatDuration(tries:Fail(feed.key))))
            return
        end
        tries:Clear(feed.key)
        Logger.success(("[Quest OK] fed %d %s to the %s at %d,%d%s"):format(feed.amount, feed.item, (feed.type:gsub("Bee$", "")) .. " Bee", feed.x, feed.y,
            feed.level and (" for level %d"):format(feed.level) or ""))
        task.wait(0.5)
    end
end

function QuestFeeding.init()
    Config.onChanged("autoquest.treatlimit", function()
        tries:Reset()
    end)
    Runner.register({
        Name = "Quest feeding",
        Priority = 84, -- just above the quest givers (83): fed, the quest can be turned in
        TripPauseMax = 0, -- waits by itself (tries)
        Ready = function()
            return busy or wanted ~= nil and Hive.owned() ~= nil and not tries:Waiting(wanted.key)
        end,
        Run = function(job)
            busy = true
            local ok, problem = pcall(visit, job)
            busy, wanted = false, nil -- quest farming looks again in a few seconds
            if not ok then
                Logger.warn("Quest feeding: " .. tostring(problem))
            end
        end,
    })
end

return QuestFeeding
