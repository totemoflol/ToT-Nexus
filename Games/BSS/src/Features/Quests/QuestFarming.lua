--[[
    Features/Quests/QuestFarming.lua
    Farms what the active quests ask for (Atlas quest-directed autofarm).

    Every few seconds it reads the active quests (Game/QuestData.lua) from
    the selected quest givers and picks the first unfinished task this
    feature handles:
        Collect Pollen / Collect Goo   farm the task's field, or the best
                                       field of the task's colour; with Goo
                                       Method "Gumdrops" a Gumdrops is dropped
                                       about every 2.5 s while the character
                                       stands in the field of a Collect Goo task
                                       ("Passive" only farms and relies on gummy
                                       gear and bees)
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
local Safety = require("Features/Farming/Safety")
local Data = require("Game/Data")
local Bugs = require("Game/Bugs")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local Player = require("Game/Player")
local QuestData = require("Game/QuestData")
local GameModules = require("Game/GameModules")
local Remotes = require("Game/Remotes")
local Runner = require("Features/Runner")

local QuestFarming = {}

local OVERRIDE_PRIORITY = 20
local ANT_MIN_BEES = 15 -- the Ant Challenge needs 15 bees
local GUMDROP_INTERVAL = 2.5 -- seconds between two Gumdrops while a Collect Goo task is farmed
local GUMDROP_LOOP = 0.5 -- how often the drop check runs
local FIELD_MARGIN = 3 -- studs outside the field edge that still count as "in the field"
local current = nil -- { quest, task, action, field, label }
local wants = { memorymatch = false, puffshrooms = false, ants = false, windshrine = false }
local lastProblem = nil
local lastGumdrop = -math.huge
local warnedEmpty = nil -- label of the task the "out of Gumdrops" warning was given for

-- A field behind a bee gate only sends a smaller hive back.
local function enterable(name, bees)
    local info = Data.FieldInfo[name]
    return (not info or info.bees <= bees) and not Safety.avoided(name)
end

local function colorField(color, bees)
    local key = color == "White" and "whitefield" or color == "Red" and "redfield" or color == "Blue" and "bluefield"
    local chosen = key and Config.get("autoquest." .. key)
    if chosen and chosen ~= "Auto" and Fields.zone(chosen) and enterable(chosen, bees) then
        return chosen
    end
    return Safety.bestField(color, bees)
end

local function validField(name)
    return Fields.farmable(name) and name or nil
end

local function sameColor(a, b)
    return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.03
end

-- The enterable field with the most Bloom plants dropping petals of `color` (a PetalTypes name;
-- unknown names count every bloom). Each plant's "Petal" part has the petal colour.
local function bloomField(color, bees)
    local types = GameModules.get("PetalTypes")
    local wanted = types and type(color) == "string" and types[color] and types[color].Color or nil
    local happenings = workspace:FindFirstChild("Happenings")
    local plants = happenings and happenings:FindFirstChild("PoppablePlants")
    local fields = Fields.names()
    local best, bestCount, count = nil, 0, {}
    for _, plant in ipairs(plants and plants:GetChildren() or {}) do
        local petal = plant:FindFirstChild("Petal")
        if petal and petal:IsA("BasePart") and (not wanted or sameColor(petal.Color, wanted)) then
            for _, field in ipairs(fields) do
                if Fields.contains(field, petal.Position, 8) and enterable(field, bees) then
                    count[field] = (count[field] or 0) + 1
                    if count[field] > bestCount then
                        best, bestCount = field, count[field]
                    end
                    break
                end
            end
        end
    end
    return best
end

-- Rage tokens come out while bees fight: an enterable field with a bug ready, weakest bugs
-- first so the fight is one the hive can win.
local function rageField(bees)
    for index = #Bugs.Types, 1, -1 do
        local typeName = Bugs.Types[index]
        for _, field in ipairs(Data.MonsterFields[typeName] or {}) do
            if Fields.zone(field) and enterable(field, bees) then
                for _, spawner in ipairs(Bugs.spawners(typeName)) do
                    if Fields.contains(field, spawner.Position, 20) and Bugs.isReady(spawner) then
                        return field
                    end
                end
            end
        end
    end
    return nil
end

-- Where a mob a task asks for is up now. Between two spawns there is nothing to do for the task:
-- waiting in its field for half an hour is worth less than any quest pays.
local function mobField(monster, bees)
    for prefix, fields in pairs(Data.MonsterFields) do
        if string.find(monster, prefix, 1, true) then
            local spawners = Bugs.spawners(prefix)
            for _, field in ipairs(fields) do
                if Fields.zone(field) and enterable(field, bees) then
                    for _, spawner in ipairs(spawners) do
                        if Fields.contains(field, spawner.Position, 20) and Bugs.isReady(spawner) then
                            return field
                        end
                    end
                end
            end
        end
    end
    return nil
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
        local field = validField(questTask.Zone)
        if field and not enterable(field, bees) then
            return nil -- needs more bees: work on another task meanwhile
        end
        field = field or colorField(questTask.Color, bees)
        if field then
            return { action = "field", field = field, goo = taskType == "Collect Goo" }
        end
    elseif taskType == "Defeat Monsters" and Config.get("autoquest.mobs") then
        local field = mobField(tostring(questTask.MonsterType or ""), bees)
        if field then
            return { action = "field", field = field }
        end
    elseif taskType == "Collect Tokens" and questTask.Tag == "Rage" and Config.get("autoquest.ragetokens") then
        local field = rageField(bees)
        if field then
            return { action = "field", field = field, rage = true }
        end
    elseif taskType == "Have Total" and type(questTask.Tag) == "table" and questTask.Tag[1] == "Petals"
        and Config.get("autoquest.blooms") then
        -- { "Petals", "Caught", colour } or { "Petals", "Caught", "InByColor", field, colour }
        local field, color = nil, questTask.Tag[3]
        if color == "InByColor" then
            field = validField(questTask.Tag[4])
            if not (field and enterable(field, bees)) then
                return nil
            end
        else
            field = bloomField(color, bees)
        end
        if field then
            return { action = "field", field = field, blooms = true }
        end
    elseif taskType == "Collect Tokens" and questTask.Tag == "Duped Ability" and Config.get("autoquest.dupedtokens") then
        return { action = "duped" } -- duped tokens turn up in whatever field is farmed
    elseif taskType == "Donate To Wind Shrine" and Config.get("autoquest.windshrine") then
        return { action = "windshrine" }
    elseif taskType == "Collect Tokens" and Config.get("autoquest.tokens") then
        local field = validField(questTask.Zone)
        if field and enterable(field, bees) then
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
    local tag = questTask.Tag
    if type(tag) == "table" then
        tag = tag[1] == "Petals" and (tostring(tag[3] == "InByColor" and tag[5] or tag[3]) .. " petals") or nil
    end
    local detail = questTask.Zone or questTask.Color or questTask.MonsterType or tag or ""
    local percent = math.floor((questTask.Progress or 0) * 100)
    return ("%s: %s %s (%d%%)"):format(quest.Name, tostring(questTask.Type), tostring(detail), percent)
end

-- Picks the first unfinished task we can work on. A Duped Ability task is worked on
-- alongside it (plan.duped), since it needs no field of its own.
function QuestFarming.pick()
    local quests, problem = QuestData.active()
    if not quests then
        return nil, problem
    end
    local givers = Config.get("autoquest.npcs")
    local bees = Hive.beeCount()
    local chosen, duped = nil, nil
    for _, quest in ipairs(quests) do
        if quest.NPC == nil or givers[quest.NPC] then
            for _, questTask in ipairs(quest.Tasks) do
                if not questTask.Done then
                    local plan = QuestFarming.actionFor(questTask, bees)
                    if plan then
                        plan.label = describe(quest, questTask)
                        plan.quest = quest.Name
                        if plan.action == "duped" then
                            duped = duped or plan
                        else
                            chosen = chosen or plan
                        end
                    end
                end
            end
        end
    end
    local plan = chosen or duped
    if not plan then
        return nil, "no quest task to farm"
    end
    plan.duped = duped ~= nil
    return plan
end

local function apply(plan)
    wants.memorymatch = plan ~= nil and plan.action == "memorymatch"
    wants.puffshrooms = plan ~= nil and plan.action == "puffshrooms"
    wants.ants = plan ~= nil and plan.action == "ants"
    wants.windshrine = plan ~= nil and plan.action == "windshrine"
    table.clear(FarmState.questKinds)
    table.clear(FarmState.questTokens)
    if plan and plan.blooms then
        FarmState.questKinds.blooms = true
        FarmState.questKinds.petals = true
    end
    if plan and plan.rage then
        FarmState.questKinds.tokens = true
        FarmState.questTokens.Rage = true
    end
    if plan and plan.duped then
        FarmState.questKinds.duped = true
    end
    if plan and plan.action == "field" then
        FarmState.setOverride("quest", plan.field, OVERRIDE_PRIORITY, plan.label)
    else
        FarmState.clearOverride("quest")
    end
    -- The label ends in the task's percentage: that alone is no news.
    local function name(of)
        return of and (of.label:gsub("%s*%(%d+%%%)", ""))
    end
    local changed = name(plan) ~= name(current)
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

-- Goo Method: "Gumdrops" or "Passive" (anything else counts as Passive).
local function gooMethod()
    return Config.get("autoquest.goomethod") == "Gumdrops" and "Gumdrops" or "Passive"
end

local function gumdropCount()
    return (GameModules.itemCount("Gumdrops"))
end

-- True while the task being farmed is a Collect Goo task and the method is Gumdrops.
function QuestFarming.dropsGumdrops()
    return current ~= nil and current.goo == true and gooMethod() == "Gumdrops"
end

-- Drops a Gumdrops when the Collect Goo task is being farmed in its field. Passive, a
-- finished task, another job (converting, a boss), a character outside the field or an
-- empty inventory all mean nothing is used.
function QuestFarming.dropStep()
    if not QuestFarming.dropsGumdrops() or os.clock() - lastGumdrop < GUMDROP_INTERVAL then
        return false
    end
    local job = Runner.current()
    if not (job and job.Name == "Autofarm") or not Fields.contains(current.field, Player.position(), FIELD_MARGIN) then
        return false
    end
    if gumdropCount() <= 0 then
        if warnedEmpty ~= current.label then
            warnedEmpty = current.label
            Logger.warn("Goo Comes From is Gumdrops but you have none: farming " .. current.label .. " passively")
        end
        return false
    end
    -- read the quests again so that a Gumdrops is not wasted on a task that was just completed
    QuestFarming.update()
    if not QuestFarming.dropsGumdrops() then
        return false
    end
    lastGumdrop = os.clock()
    local ok, err = Remotes.useItem("Gumdrops")
    if not ok then
        Logger.warn("Could not drop Gumdrops: " .. tostring(err))
        return false
    end
    Logger.debug("Dropped Gumdrops (" .. current.label .. ")")
    return true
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
        if current.goo then
            if gooMethod() == "Gumdrops" then
                local left = gumdropCount()
                return current.label .. (left > 0 and (" - Gumdrops: " .. left .. " left") or " - no Gumdrops, passive")
            end
            return current.label .. " - passive"
        end
        return current.label
    end
    return "Nothing to farm (" .. tostring(lastProblem or "waiting") .. ")"
end

function QuestFarming.init()
    Binder.toggle("autoquest.farm", function()
        Logger.info("Quest farming started")
        TaskManager:Loop("questfarming", 5, QuestFarming.update)
        TaskManager:Loop("questfarming.gumdrops", GUMDROP_LOOP, QuestFarming.dropStep)
    end, function()
        TaskManager:Cancel("questfarming")
        TaskManager:Cancel("questfarming.gumdrops")
        apply(nil)
    end)
end

return QuestFarming
