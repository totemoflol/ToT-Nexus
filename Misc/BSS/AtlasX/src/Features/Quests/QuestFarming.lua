--[[
    Features/Quests/QuestFarming.lua
    Farms what the active quests ask for (Atlas quest-directed autofarm).

    Every few seconds it reads the active quests (Game/QuestData.lua) from
    the selected quest givers and picks the first unfinished task this
    feature handles:
        Collect Pollen / Collect Goo   farm the task's field, or the best
                                       field of the task's colour
        Defeat Monsters                farm the field where that monster spawns
        Collect Tokens (with a field)  farm that field
        Match Pairs                    play a Memory Match (Toys/MemoryMatch)
        ... Puffshrooms                hunt puffshrooms (Combat/Puffshrooms)
    Fields are sent to Autofarm through FarmState, so converting, sprinklers
    and token collection work as usual. Turning quests in is Auto Quest's
    job (Quests tab, same quest givers).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local FarmState = require("Features/Farming/FarmState")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local QuestData = require("Game/QuestData")

local QuestFarming = {}

local OVERRIDE_PRIORITY = 20
local ANT_MIN_BEES = 15 -- the Ant Challenge needs 15 bees
local current = nil -- { quest, task, action, field, label }
local wants = { memorymatch = false, puffshrooms = false, ants = false }
local lastProblem = nil

local function colorField(color, bees)
    local key = color == "White" and "whitefield" or color == "Red" and "redfield" or color == "Blue" and "bluefield"
    local chosen = key and Config.get("autoquest." .. key)
    if chosen and chosen ~= "Auto" and Fields.zone(chosen) then
        return chosen
    end
    return Data.bestField(color, bees) or Data.bestField(nil, bees)
end

local function validField(name)
    return Fields.farmable(name) and name or nil
end

-- What to do for one task, or nil when this feature does not handle it.
function QuestFarming.actionFor(questTask, bees)
    local taskType = tostring(questTask.Type or "")
    -- The Ant Field cannot be farmed (it is entered by playing the Ant Challenge): a
    -- task for it only sends the character to the Ant Challenge platform, once in a while
    -- (Features/Quests/AntChallenge.lua), and never to Autofarm.
    if questTask.Zone == "Ant Field" then
        if Config.get("autoquest.ants") and bees >= ANT_MIN_BEES then
            return { action = "ants" }
        end
        return nil
    end
    if (taskType == "Collect Pollen" and Config.get("autoquest.pollen"))
        or (taskType == "Collect Goo" and Config.get("autoquest.goo")) then
        local field = validField(questTask.Zone) or colorField(questTask.Color, bees)
        if field then
            return { action = "field", field = field }
        end
    elseif taskType == "Defeat Monsters" and Config.get("autoquest.mobs") then
        local monster = tostring(questTask.MonsterType or "")
        for prefix, fields in pairs(Data.MonsterFields) do
            if string.find(monster, prefix, 1, true) then
                for _, field in ipairs(fields) do
                    local info = Data.FieldInfo[field]
                    if Fields.zone(field) and (not info or info.bees <= bees) then
                        return { action = "field", field = field }
                    end
                end
            end
        end
    elseif taskType == "Collect Tokens" and Config.get("autoquest.tokens") then
        local field = validField(questTask.Zone)
        if field then
            return { action = "field", field = field }
        end
    elseif taskType == "Match Pairs" and Config.get("autoquest.memorymatch") then
        return { action = "memorymatch" }
    elseif string.find(taskType, "Puffshroom", 1, true) and Config.get("autoquest.puffshrooms") then
        return { action = "puffshrooms" }
    end
    return nil
end

local function describe(quest, questTask)
    local detail = questTask.Zone or questTask.Color or questTask.MonsterType or ""
    local percent = math.floor((questTask.Progress or 0) * 100)
    return ("%s: %s %s (%d%%)"):format(quest.Name, tostring(questTask.Type), tostring(detail), percent)
end

-- Picks the first unfinished task we can work on.
function QuestFarming.pick()
    local quests, problem = QuestData.active()
    if not quests then
        return nil, problem
    end
    local givers = Config.get("autoquest.npcs")
    local bees = Hive.beeCount()
    for _, quest in ipairs(quests) do
        if quest.NPC == nil or givers[quest.NPC] then
            for _, questTask in ipairs(quest.Tasks) do
                if not questTask.Done then
                    local plan = QuestFarming.actionFor(questTask, bees)
                    if plan then
                        plan.label = describe(quest, questTask)
                        plan.quest = quest.Name
                        return plan
                    end
                end
            end
        end
    end
    return nil, "no quest task to farm"
end

local function apply(plan)
    wants.memorymatch = plan ~= nil and plan.action == "memorymatch"
    wants.puffshrooms = plan ~= nil and plan.action == "puffshrooms"
    wants.ants = plan ~= nil and plan.action == "ants"
    if plan and plan.action == "field" then
        FarmState.setOverride("quest", plan.field, OVERRIDE_PRIORITY, plan.label)
    else
        FarmState.clearOverride("quest")
    end
    local changed = (plan and plan.label) ~= (current and current.label)
    current = plan
    if changed and plan then
        Logger.info("Quest farming: " .. plan.label .. (plan.field and (" -> " .. plan.field) or ""))
    end
end

function QuestFarming.update()
    local plan, problem = QuestFarming.pick()
    apply(plan)
    if not plan and problem ~= lastProblem then
        lastProblem = problem
        if problem == "Quests module unavailable" or problem == "quest stats unavailable" then
            Logger.warn("Quest farming: " .. problem .. " (the game's quest data could not be read)")
        else
            Logger.debug("Quest farming: " .. tostring(problem))
        end
    elseif plan then
        lastProblem = nil
    end
end

-- Used by Memory Match and Puffshrooms to see whether a quest needs them.
function QuestFarming.wants(kind)
    return Config.get("autoquest.farm") == true and wants[kind] == true
end

-- Text for the Quests tab.
function QuestFarming.status()
    if not Config.get("autoquest.farm") then
        return "Quest farming is off"
    end
    if current then
        return current.label
    end
    return "Nothing to farm (" .. tostring(lastProblem or "waiting") .. ")"
end

function QuestFarming.init()
    Binder.toggle("autoquest.farm", function()
        Logger.info("Quest farming started")
        TaskManager:Loop("questfarming", 5, QuestFarming.update)
    end, function()
        TaskManager:Cancel("questfarming")
        apply(nil)
    end)
end

return QuestFarming
