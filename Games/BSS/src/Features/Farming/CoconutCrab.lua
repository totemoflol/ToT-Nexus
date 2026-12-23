--[[
    Features/Farming/CoconutCrab.lua
    The Coconut Crab rule for Autofarm (Farming tab: under Field, shown while a
    farm field is the Coconut Field):

        Kill Coconut Crab ON    the crab is fought by Combat > Boss Killer when it
                                spawns (combat.killcrab, the same setting as the
                                Combat tab); nothing changes here.
        Kill Coconut Crab OFF   while the crab is up, Autofarm farms the Fallback
                                Field instead (autofarm.crabfallback; "Auto" = the
                                best white field the hive's bees allow) and goes
                                back to the Coconut Field when the crab is gone.

    The fallback is a FarmState override (source "crab"), so converting, sprinklers
    and tokens work as usual. It is only set while Autofarm is running (or another
    feature is farming): it never starts farming by itself.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local Bosses = require("Game/Bosses")
local FarmState = require("Features/Farming/FarmState")
local Autofarm = require("Features/Farming/Autofarm")

local CoconutCrab = {}

local SOURCE = "crab"
local COCONUT = "Coconut Field"
local OVERRIDE_PRIORITY = 30 -- above quests (20) and badges (15), below sprouts (40)
local CHECK_INTERVAL = 2 -- seconds

local active = false -- the fallback is set

-- The best white field (the Coconut Field is white) the bees allow, never the Coconut Field.
local function autoFallback()
    local bees = Hive.beeCount()
    local best, bestBees = nil, -1
    for _, field in ipairs(Data.Fields) do
        local info = Data.FieldInfo[field]
        if field ~= COCONUT and info and info.color == "White" and info.bees <= (bees or 0) and info.bees > bestBees and Fields.farmable(field) then
            best, bestBees = field, info.bees
        end
    end
    return best
end

-- The Fallback Field to farm now, or nil when there is none to go to.
function CoconutCrab.fallbackField()
    local chosen = Config.get("autofarm.crabfallback")
    if type(chosen) == "string" and chosen ~= "Auto" and chosen ~= COCONUT and Fields.farmable(chosen) then
        return chosen
    end
    return autoFallback()
end

local function crabUp()
    local boss = Bosses.byName("Coconut Crab")
    return boss ~= nil and Bosses.isUp(boss)
end

function CoconutCrab.update()
    -- Is the Coconut Field what Autofarm would farm (not counting this rule's own override)?
    local farming = Config.get("autofarm.enabled") == true or FarmState.override(SOURCE) ~= nil
    local wanted = farming and Config.get("combat.killcrab") ~= true and Autofarm.chosenField(SOURCE) == COCONUT and crabUp()
    local fallback = wanted and CoconutCrab.fallbackField() or nil
    if fallback then
        FarmState.setOverride(SOURCE, fallback, OVERRIDE_PRIORITY, "Coconut Crab is up")
        if not active then
            active = true
            Logger.info("Coconut Crab is up: farming " .. fallback .. " until it is gone")
        end
    elseif active then
        active = false
        FarmState.clearOverride(SOURCE)
        Logger.info("Coconut Crab rule: back to the chosen field")
    end
end

function CoconutCrab.init()
    TaskManager:Loop("coconutcrab", CHECK_INTERVAL, CoconutCrab.update)
end

return CoconutCrab
