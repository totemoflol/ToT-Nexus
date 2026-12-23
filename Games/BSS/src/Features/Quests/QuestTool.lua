--[[
    Features/Quests/QuestTool.lua
    Quests > Use Old Tool: wears another collector you own (Quest Collector) while Quest
    Farming farms a field, and puts the usual one back when it stops.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local TaskManager = require("Core/TaskManager")
local Logger = require("Core/Logger")
local Binder = require("Features/Binder")
local Runner = require("Features/Runner")
local FarmState = require("Features/Farming/FarmState")
local GameModules = require("Game/GameModules")
local Remotes = require("Game/Remotes")

local QuestTool = {}

local usual = nil -- the collector to put back
local owned = {}
local nextTry = 0

-- The collectors you own; the list is refreshed in the background (a menu may not read
-- the game's modules itself).
function QuestTool.owned()
    local list = { "None" }
    for _, name in ipairs(owned) do
        table.insert(list, name)
    end
    return list
end

local function readOwned()
    local stats = GameModules.stats()
    local list = {}
    for _, name in pairs(stats and type(stats.Collectors) == "table" and stats.Collectors or {}) do
        if type(name) == "string" then
            table.insert(list, name)
        end
    end
    table.sort(list)
    owned = list
    return stats and stats.EquippedCollector
end

local function putBack()
    if usual then
        local name = usual
        usual = nil
        Remotes.equip(name, "Collector")
        Logger.info("Quest collector: back to " .. name)
    end
end

local function step()
    local wanted = Config.get("autoquest.questtool")
    local _, source = FarmState.override()
    local job = Runner.current()
    local worn = readOwned()
    if source ~= "quest" or wanted == "None" or not table.find(owned, wanted) then
        putBack()
    elseif job and job.Name == "Autofarm" and worn and worn ~= wanted and os.clock() >= nextTry then
        nextTry = os.clock() + 15
        usual = usual or worn
        Remotes.equip(wanted, "Collector")
        Logger.info("Quest collector: " .. wanted .. " for the quest")
    end
end

function QuestTool.init()
    TaskManager:Loop("questtool.list", 60, readOwned)
    Binder.toggle("autoquest.oldtool", function()
        nextTry = 0
        TaskManager:Loop("autoquest.oldtool", 2, step)
    end, function()
        TaskManager:Cancel("autoquest.oldtool")
        putBack()
    end)
end

return QuestTool
