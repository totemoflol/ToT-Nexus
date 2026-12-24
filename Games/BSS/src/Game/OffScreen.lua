--[[
    Game/OffScreen.lua
    Takes something of the game off this screen for a while and gives it back exactly as it was. Nothing is
    deleted or moved, so the game's own scripts keep working with it.

        OffScreen.hide(instance)     -- it and everything in it; counted: hidden twice, it has to be shown twice
        OffScreen.renew(instance)    -- what the game has put into it since then as well
        OffScreen.show(instance)
]]

local OffScreen = {}

-- everything drawn that has a LocalTransparencyModifier
local FADING = { "BasePart", "Decal", "ParticleEmitter", "Trail", "Beam", "Fire", "Smoke", "Sparkles" }

local hidden = {} -- instance -> { Count = 1, Before = { [object] = what it was } }

local function take(object, before)
    if before[object] ~= nil then
        return
    end
    if object:IsA("LayerCollector") then
        before[object] = object.Enabled
        object.Enabled = false
        return
    end
    for _, class in ipairs(FADING) do
        if object:IsA(class) then
            before[object] = object.LocalTransparencyModifier
            object.LocalTransparencyModifier = 1
            return
        end
    end
end

function OffScreen.renew(instance)
    local entry = hidden[instance]
    if entry then
        take(instance, entry.Before)
        for _, object in ipairs(instance:GetDescendants()) do
            take(object, entry.Before)
        end
    end
end

function OffScreen.hide(instance)
    local entry = hidden[instance] or { Count = 0, Before = {} }
    hidden[instance] = entry
    entry.Count += 1
    OffScreen.renew(instance)
end

function OffScreen.show(instance)
    local entry = hidden[instance]
    if not entry then
        return
    end
    entry.Count -= 1
    if entry.Count > 0 then
        return
    end
    hidden[instance] = nil
    for object, value in pairs(entry.Before) do
        if object:IsA("LayerCollector") then
            object.Enabled = value
        else
            object.LocalTransparencyModifier = value
        end
    end
end

return OffScreen
