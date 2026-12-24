--[[
    Features/Quests/QuestFeeding.lua
    Quests > Feed Bees (autoquest.feedbees): "Use Items" tasks that ask for food ("Feed 10 Treats to your
    Bees"). At the hive the missing amount goes to one bee, with the call the game's own egg menu uses:
        ConstructHiveCellFromEgg(x, y, item, amount, false)
    Only plain food: a Royal Jelly would change the bee, and a Neonberry or Bitterberry can mutate it.
    It is fed to the bee that is replaced last (gifted first, then the rarest).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Backoff = require("Core/Backoff")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local Trip = require("Features/Trip")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local HivePlan = require("Game/HivePlan")
local Player = require("Game/Player")
local QuestData = require("Game/QuestData")
local Remotes = require("Game/Remotes")

local QuestFeeding = {}

local FOOD = { Treat = true, SunflowerSeed = true, Strawberry = true, Blueberry = true, Pineapple = true }
local LOOK_SECONDS = 15
local ANSWER_SECONDS = 6 -- the task's count has moved by then
local tries = Backoff.new(120, 1800) -- quest name and item
local lookAt, found, busy = 0, nil, false

-- The first food a selected giver's quest still asks for and that is there in full: { quest, item, amount, key }.
function QuestFeeding.due()
    local givers = Config.get("autoquest.npcs") or {}
    for _, quest in ipairs(QuestData.active() or {}) do
        if quest.NPC == nil or givers[quest.NPC] then
            for _, questTask in ipairs(quest.Tasks) do
                local item = tostring(questTask.Item)
                local amount = tonumber(questTask.Amount)
                if questTask.Type == "Use Items" and FOOD[item] and amount and not questTask.Done then
                    local left = math.ceil(amount * (1 - questTask.Progress) - 0.001)
                    local key = quest.Name .. "/" .. item
                    if left > 0 and GameModules.itemCount(item) >= left and not tries:Waiting(key) then
                        return { quest = quest.Name, item = item, amount = left, index = questTask.Index, key = key }
                    end
                end
            end
        end
    end
    return nil
end

local function chooseBee()
    local best, bestRank
    for _, cell in ipairs(Hive.cells()) do
        if not cell.locked and cell.type ~= "" and cell.type ~= "Empty" then
            local rank = HivePlan.rank(cell.type, Data.rarityOf) + (cell.gifted and 100 or 0)
            if not best or rank > bestRank then
                best, bestRank = cell, rank
            end
        end
    end
    return best
end

local function progressOf(due)
    for _, quest in ipairs(QuestData.active() or {}) do
        if quest.Name == due.quest then
            local questTask = quest.Tasks[due.index]
            return questTask and questTask.Progress or 1
        end
    end
    return 1 -- turned in
end

local function feed(job)
    local due = QuestFeeding.due()
    local target = due and Player.hivePosition()
    if not target then
        return
    end
    local arrived, why = Trip.go(job, target, "the hive to feed a bee", 8)
    if not arrived then
        if why ~= "cancelled" then
            tries:Fail(due.key)
        end
        return
    end
    due = QuestFeeding.due() -- something may have been used up on the way
    local cell = due and chooseBee()
    if not cell then
        return
    end
    local before = progressOf(due)
    local ok, err = Remotes.event("ConstructHiveCellFromEgg", cell.x, cell.y, due.item, due.amount, false)
    local counted = ok and Util.waitFor(function()
        return progressOf(due) > before
    end, ANSWER_SECONDS, 0.3)
    if counted then
        tries:Clear(due.key)
        Logger.success(("[Quest OK] fed %d %s to the %s for %s"):format(due.amount, due.item, (cell.type:gsub("Bee$", " Bee")), due.quest))
    else
        Logger.warn(("[Quest FAIL] feeding %s for %s did not count (%s); trying again in %d min"):format(due.item, due.quest,
            tostring(err or "no change"), tries:Fail(due.key) // 60))
    end
end

local function ready()
    if busy then
        return true
    end
    if not (Config.get("autoquest.enabled") == true and Config.get("autoquest.farm") == true and Config.get("autoquest.feedbees") == true) then
        found = nil
        return false
    end
    if os.clock() >= lookAt then
        lookAt = os.clock() + LOOK_SECONDS
        found = Hive.owned() and QuestFeeding.due() or nil
    end
    return found ~= nil
end

function QuestFeeding.init()
    Runner.register({
        Name = "Quest feeding",
        Priority = 84, -- just above the quest givers (83): fed, the quest can be turned in
        TripPauseMax = 0, -- waits by itself (tries)
        Ready = ready,
        Run = function(job)
            busy = true
            local ok, err = pcall(feed, job)
            busy, found, lookAt = false, nil, os.clock() + 2
            if not ok then
                Logger.warn("Quest feeding: " .. tostring(err))
                lookAt = os.clock() + 60
            end
        end,
    })
end

return QuestFeeding
