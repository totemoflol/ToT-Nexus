--[[
    Features/Quests/AutoQuest.lua
    Turns in and accepts quests from the selected NPCs.

    Uses the quest-pool remotes: CompleteQuestFromPool (seen in the
    recovered Atlas remote hook) and GiveQuestFromPool (standard BSS name,
    not present in the recovered material - unverified). Turning in an
    unfinished quest is rejected by the server, so the loop is safe to run
    continuously. Farming what a quest asks for is Quest Farming
    (Features/Quests/QuestFarming.lua).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Remotes = require("Game/Remotes")

local AutoQuest = {}

function AutoQuest.cycle()
    local npcs = Util.setToList(Config.get("autoquest.npcs"))
    for _, npc in ipairs(npcs) do
        local okComplete = Remotes.event("CompleteQuestFromPool", npc)
        task.wait(0.4)
        local okGive = Remotes.event("GiveQuestFromPool", npc)
        task.wait(0.4)
        if not okComplete and not okGive then
            Logger.debug("Quest remotes unavailable for " .. npc)
        end
    end
end

function AutoQuest.init()
    Binder.toggle("autoquest.enabled", function()
        Logger.info("Auto Quest started")
        TaskManager:Loop("autoquest", function()
            return math.max(Config.get("autoquest.interval"), 5)
        end, AutoQuest.cycle)
    end, function()
        TaskManager:Cancel("autoquest")
    end)
end

return AutoQuest
