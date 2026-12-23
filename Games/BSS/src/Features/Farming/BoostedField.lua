--[[
    Features/Farming/BoostedField.lua
    Toys > Farm Boosted Field: while a field has a boost of yours, Autofarm works there.
    Fields in the Booster Field Blacklist, behind a bee gate or left for being dangerous
    are passed over. The strongest boost wins, then the one that lasts longest; the farmer
    does not leave a boosted field for an equally strong one.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local TaskManager = require("Core/TaskManager")
local Logger = require("Core/Logger")
local Binder = require("Features/Binder")
local FarmState = require("Features/Farming/FarmState")
local Safety = require("Features/Farming/Safety")
local Boosts = require("Game/Boosts")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")

local BoostedField = {}

local PRIORITY = 21 -- above quests (20) and badges (15): a boost is over in 15 minutes, they can wait
local MIN_LEFT = 20 -- seconds: not worth a trip for less
local current = nil

function BoostedField.choose(boosts, bees, blacklist)
    local best = nil
    for field, boost in pairs(boosts) do
        local info = Data.FieldInfo[field]
        if Fields.farmable(field) and not blacklist[field] and (not info or info.bees <= bees)
            and not Safety.avoided(field) and (field == current or boost.left >= MIN_LEFT) then
            local other = best and boosts[best]
            if not other or boost.value > other.value
                or (boost.value == other.value and best ~= current and (field == current or boost.left > other.left)) then
                best = field
            end
        end
    end
    return best
end

local function step()
    local field = nil
    if Config.get("autofarm.enabled") == true then -- it chooses the field, it does not start farming
        field = BoostedField.choose(Boosts.fields(), Hive.beeCount(), Config.get("toys.boosterblacklist") or {})
    end
    if field then
        FarmState.setOverride("boost", field, PRIORITY, "boosted")
    else
        FarmState.clearOverride("boost")
    end
    if field ~= current then
        current = field
        Logger.info(field and ("Boosted field: farming " .. field) or "Boosted field: the boost is over")
    end
end

function BoostedField.init()
    Binder.toggle("toys.farmboosted", function()
        TaskManager:Loop("toys.farmboosted", 3, step)
    end, function()
        TaskManager:Cancel("toys.farmboosted")
        current = nil
        FarmState.clearOverride("boost")
    end)
end

return BoostedField
