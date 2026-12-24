--[[
    Game/OffScreen.lua
    Takes something of the game off this screen for a while and gives it back exactly as it was. Nothing is
    deleted or moved, so the game's own scripts keep working with it.

        OffScreen.hide(instance)     -- it, everything in it and whatever the game puts into it meanwhile;
                                     -- counted: hidden twice, it has to be shown twice
        OffScreen.show(instance)
]]

local OffScreen = {}

-- everything drawn that has a LocalTransparencyModifier
local FADING = { "BasePart", "Decal", "ParticleEmitter", "Trail", "Beam", "Fire", "Smoke", "Sparkles" }

local hidden = {} -- instance -> { Count = 1, Before = { [object] = what it was }, Added, Removing }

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

local function give(object, before)
    local value = before[object]
    if value == nil then
        return
    end
    before[object] = nil
    if object:IsA("LayerCollector") then
        object.Enabled = value
    else
        object.LocalTransparencyModifier = value
    end
end

function OffScreen.hide(instance)
    local entry = hidden[instance]
    if entry then
        entry.Count += 1
        return
    end
    local before = {}
    hidden[instance] = {
        Count = 1,
        Before = before,
        Added = instance.DescendantAdded:Connect(function(object) -- a boosted bee gets new sparkles all the time
            take(object, before)
        end),
        Removing = instance.DescendantRemoving:Connect(function(object) -- the game may want it somewhere else
            give(object, before)
        end),
    }
    take(instance, before)
    for _, object in ipairs(instance:GetDescendants()) do
        take(object, before)
    end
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
    entry.Added:Disconnect()
    entry.Removing:Disconnect()
    for object in pairs(entry.Before) do
        give(object, entry.Before)
    end
end

return OffScreen
