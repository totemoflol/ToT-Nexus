--[[
    Game/OffScreen.lua
    Takes something of the game off this screen for a while and gives it back exactly as it was. Nothing is
    deleted or moved, so the game's own scripts keep working with it.

        local show = OffScreen.hide(instance)           -- it, everything in it and whatever the game puts into it meanwhile
        local show = OffScreen.hide(instance, wanted)   -- of all that only the objects wanted(object) is true for
        show()                                          -- as it was; what two have hidden is back when both have shown it
]]

local OffScreen = {}

-- everything drawn that has a LocalTransparencyModifier
local FADING = { "BasePart", "Decal", "ParticleEmitter", "Trail", "Beam", "Fire", "Smoke", "Sparkles" }

local hidden = {} -- object -> { Count = how many hide it, Property, Before = what it was }

local function take(object)
    local entry = hidden[object]
    if entry then
        entry.Count += 1
        return true
    end
    local property, value = nil, nil
    if object:IsA("LayerCollector") then
        property, value = "Enabled", false
    else
        for _, class in ipairs(FADING) do
            if object:IsA(class) then
                property, value = "LocalTransparencyModifier", 1
                break
            end
        end
    end
    if not property then
        return false
    end
    hidden[object] = { Count = 1, Property = property, Before = object[property] }
    object[property] = value
    return true
end

local function give(object)
    local entry = hidden[object]
    entry.Count -= 1
    if entry.Count == 0 then
        hidden[object] = nil
        object[entry.Property] = entry.Before
    end
end

function OffScreen.hide(instance, wanted)
    local mine = {} -- object -> true
    local function add(object)
        if not mine[object] and (not wanted or wanted(object)) then
            mine[object] = take(object) or nil
        end
    end
    local function remove(object)
        if mine[object] then
            mine[object] = nil
            give(object)
        end
    end
    local added = instance.DescendantAdded:Connect(add) -- a boosted bee gets new sparkles all the time
    local removing = instance.DescendantRemoving:Connect(remove) -- the game may want it somewhere else
    add(instance)
    for _, object in ipairs(instance:GetDescendants()) do
        add(object)
    end
    return function()
        added:Disconnect()
        removing:Disconnect()
        for object in pairs(mine) do
            remove(object)
        end
    end
end

return OffScreen
