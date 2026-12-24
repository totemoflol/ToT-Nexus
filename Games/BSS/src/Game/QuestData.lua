--[[
    Game/QuestData.lua
    The player's active quests and how far each task is done.

    Same source as Atlas's quest farming (recovered handler 101):
        stats.Quests.Active          list of { Name = questName, ... }
        Quests:Get(questName)        { Name, NPC, Tasks = { { Type, Zone, Color, MonsterType, Tag, Amount } } }
                                     (Tasks can be a function of the stats: the Sticker-Seeker's quest)
        Quests:Progress(name, stats) { [taskIndex] = { fraction, ... } }
    Task types Atlas handled: "Collect Pollen", "Collect Goo",
    "Defeat Monsters", "Collect Tokens", "Match Pairs", "... Puffshrooms",
    "Donate To Wind Shrine".
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local GameModules = require("Game/GameModules")

local QuestData = {}

local function fraction(entry)
    if type(entry) == "number" then
        return entry
    end
    if type(entry) == "table" and type(entry[1]) == "number" then
        return entry[1]
    end
    return 0
end

local function tasksOf(quest, stats)
    local tasks = quest.Tasks
    if type(tasks) == "function" then
        local ok, made = Env.gameCall(tasks, stats)
        tasks = ok and made
    end
    return type(tasks) == "table" and tasks or {}
end

-- Returns a list of active quests, or nil and a reason when the game data
-- cannot be read. Each quest: { Name, Title, NPC, Tasks = { { Type, Zone, Color,
-- MonsterType, Tag, Item, Source, Level, Amount, Index, Progress (0-1), Have, Need, Done, Text } } }
-- Text is the game's own ("Collect 313,750,000 Pollen from the Mushroom Field."), only with `texts`.
function QuestData.active(texts)
    local module = GameModules.get("Quests")
    if not module then
        return nil, "Quests module unavailable"
    end
    local stats = GameModules.stats()
    local questStats = stats and stats.Quests
    if type(questStats) ~= "table" or type(questStats.Active) ~= "table" then
        return nil, "quest stats unavailable"
    end

    local quests = {}
    for _, active in ipairs(questStats.Active) do
        local name = type(active) == "table" and active.Name or active
        local okQuest, quest = GameModules.call(module, "Get", name)
        if okQuest and type(quest) == "table" and not quest.Hidden then
            local _, progress = GameModules.call(module, "Progress", name, stats)
            progress = type(progress) == "table" and progress or {}
            local tasks = {}
            for index, questTask in ipairs(tasksOf(quest, stats)) do
                local entry = progress[index]
                local done = fraction(entry)
                local text = nil
                if texts then
                    local ok, made = Env.gameCall(module.GetTaskDescription, stats, questTask)
                    text = ok and type(made) == "string" and made or nil
                end
                table.insert(tasks, {
                    Index = index,
                    Type = questTask.Type,
                    Zone = questTask.Zone,
                    Color = questTask.Color,
                    MonsterType = questTask.MonsterType,
                    Tag = questTask.Tag,
                    Item = questTask.Item,
                    Source = questTask.Source, -- "Planter": only what planters give counts
                    NectarType = questTask.NectarType,
                    Level = tonumber(questTask.Level), -- "Have Bees": the level they are to have
                    Amount = tonumber(questTask.Amount),
                    Text = text,
                    Have = type(entry) == "table" and tonumber(entry[2]) or nil,
                    Need = type(entry) == "table" and tonumber(entry[3]) or tonumber(questTask.Amount),
                    Progress = done,
                    Done = done >= 1,
                })
            end
            table.insert(quests, {
                Name = quest.Name or name,
                Title = type(quest.DisplayName) == "string" and quest.DisplayName or quest.Name or name,
                NPC = quest.NPC,
                Tasks = tasks,
            })
        end
    end
    return quests
end

return QuestData
