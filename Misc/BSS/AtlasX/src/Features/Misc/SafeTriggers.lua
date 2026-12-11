--[[
    Features/Misc/SafeTriggers.lua
    Disables touch triggers that would interrupt automation (walking into
    the Diamond Mask Hall doors, the Retro Challenge portal or the 30 Bee
    Zone pit). Port of the Atlas native helper (native template 12797 /
    atlasDisableWorldTouchTriggers); Atlas X also restores them.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binder = require("Features/Binder")
local Logger = require("Core/Logger")

local SafeTriggers = {}

local changed = {}

local function triggerParts()
    local parts = {}
    local decorations = workspace:FindFirstChild("Decorations")
    local hall = decorations and decorations:FindFirstChild("Diamond Mask Hall")
    if hall then
        for _, child in ipairs(hall:GetChildren()) do
            if child:FindFirstChild("TouchInterest") then
                table.insert(parts, child)
            end
        end
    end
    local retro = workspace:FindFirstChild("RetroEvent")
    local portal = retro and retro:FindFirstChild("RetroChallengePortal")
    local trigger = portal and portal:FindFirstChild("Trigger")
    if trigger then
        table.insert(parts, trigger)
    end
    local zone = decorations and decorations:FindFirstChild("30BeeZone")
    local pit = zone and zone:FindFirstChild("Pit")
    if pit then
        table.insert(parts, pit)
    end
    return parts
end

function SafeTriggers.init()
    Binder.toggle("misc.safetriggers", function()
        for _, part in ipairs(triggerParts()) do
            if part:IsA("BasePart") and part.CanTouch then
                part.CanTouch = false
                table.insert(changed, part)
            end
        end
        Logger.info(("Disabled %d touch trigger(s)"):format(#changed))
    end, function()
        for _, part in ipairs(changed) do
            if part.Parent then
                part.CanTouch = true
            end
        end
        table.clear(changed)
    end, { automation = false })
end

return SafeTriggers
