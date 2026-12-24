--[[
    Features/Progression/Grind.lua
    Farm Missing Materials (Progression tab): farms what the goal of Auto Progression is short of
    (AutoProgression.task: the same one View Progress and Next Goal show). While the switch and Auto
    Progression are on:
        fields      Autofarm is sent where the most needed ingredient drops that can be put to use now
                    (Materials.toFetch). Quests, badges and sprouts go first (their overrides are
                    stronger). A goal that only needs honey is saved for in the route's own field:
                    nothing sends the farmer away.
        tokens      what the goal is short of is picked first; while honey is saved, what the next item
        dispensers  after it needs. The dispensers that give it are claimed even when they are not ticked
    What neither gives (Stingers, vials ...) is only listed, with where it comes from
    (Features/Progression/Materials.lua).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local AutoProgression = require("Features/Progression/AutoProgression")
local Materials = require("Features/Progression/Materials")
local FarmState = require("Features/Farming/FarmState")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")

local Grind = {}

local SOURCE = "grind"
local PRIORITY = 12 -- above Farm Best Field (10), below badges (15) and quests (20)
local INTERVAL = 10

-- The needed ingredients' dispensers (read by Features/Toys/Dispensers; a plain table, so the Toys
-- tab can be built without touching a game module).
Grind.dispensers = {}

local current = nil -- the ingredient being farmed

local function on()
    return Config.get("progression.enabled") == true and Config.get("progression.grind") == true
end

local function clear()
    FarmState.clearOverride(SOURCE)
    table.clear(FarmState.grindTokens)
    table.clear(Grind.dispensers)
    current = nil
end

local function step()
    if not on() then
        return clear()
    end
    local stats = GameModules.stats()
    if type(stats) ~= "table" then
        return -- not to be read just now: as it was
    end
    local goal = AutoProgression.task()
    local cost = goal and AutoProgression.goalCost(goal)
    local rows = cost and cost.rows or {}
    local gather = rows
    if #rows == 0 then
        local after = Materials.pick(AutoProgression.shortItems(), stats)
        gather = after and Materials.rows(after.materials, stats) or {}
    end
    table.clear(FarmState.grindTokens)
    table.clear(Grind.dispensers)
    for _, row in ipairs(gather) do
        local dispenser, token = Materials.DISPENSERS[row.material], Materials.TOKENS[row.material]
        if dispenser then
            Grind.dispensers[dispenser] = true
        end
        if token then
            FarmState.grindTokens[token] = true
        end
    end
    local fetch = #rows > 0 and Materials.toFetch(cost.materials, stats, cost.craft) or {}
    local pick
    for _, row in ipairs(rows) do
        -- the ingredient being farmed is finished before the next one is started
        if row.field and fetch[row.material] and (not pick or row.material == current) then
            pick = row
        end
    end
    if not pick then
        current = nil
        return FarmState.clearOverride(SOURCE)
    end
    if pick.material ~= current then
        current = pick.material
        Logger.info(("Auto Progression: farming %s in %s for the %s"):format(pick.material, pick.field, Data.itemLabel(goal.item)))
    end
    FarmState.setOverride(SOURCE, pick.field, PRIORITY, ("%s for the %s"):format(pick.material, Data.itemLabel(goal.item)))
end

function Grind.init()
    Binder.toggle("progression.grind", function()
        TaskManager:Loop("progression.grind", INTERVAL, step)
    end, function()
        TaskManager:Cancel("progression.grind")
        clear()
    end)
end

return Grind
