--[[
    Features/Farming/FarmState.lua
    Lets other features steer Autofarm.

    Quest farming and Auto Progression call FarmState.setOverride(source,
    field, priority, reason) to send Autofarm to another field. The override
    with the highest priority wins. Clearing it hands the field choice back to
    the Farming tab. While any override is set, Autofarm and converting run
    even if the Autofarm switch itself is off.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")

local FarmState = {}

local overrides = {} -- source -> { field, priority, reason }

-- Set by Face Settings (Face Refresh): while true the collector does not
-- swing, so fresh flames are left alone.
FarmState.stopDig = false

function FarmState.setOverride(source, field, priority, reason)
    overrides[source] = { field = field, priority = priority or 0, reason = reason }
end

function FarmState.clearOverride(source)
    overrides[source] = nil
end

-- Returns field, source, reason of the strongest override (or nil). With
-- `exceptSource` that source is left out (a feature asking what the field would
-- be without its own override).
function FarmState.override(exceptSource)
    local best, bestSource
    for source, entry in pairs(overrides) do
        if source ~= exceptSource and (not best or entry.priority > best.priority) then
            best, bestSource = entry, source
        end
    end
    if best then
        return best.field, bestSource, best.reason
    end
    return nil
end

function FarmState.clearAll()
    overrides = {}
end

-- True when something wants pollen farmed (and therefore converted).
function FarmState.farming()
    return Config.get("autofarm.enabled") == true or FarmState.override() ~= nil
end

-- True when the bag should be converted when it fills up.
function FarmState.wantsConvert()
    return FarmState.farming() or Config.get("puffshrooms.enabled") == true
end

return FarmState
