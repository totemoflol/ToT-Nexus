--[[
    Game/OffScreen.lua
    Takes something of the game off this screen for a while and gives it back exactly as it was. Nothing is
    deleted or moved, so the game's own scripts keep working with it.

        local show = OffScreen.hide(instance)           -- it, everything in it and whatever the game puts into it meanwhile
        local show = OffScreen.hide(instance, wanted)   -- of all that only the objects wanted(object) is true for
        local show = OffScreen.hide(instance, wanted, true) -- a big one: spread over frames
        local show = OffScreen.hideAll(list)            -- things that stay as they are: nothing is watched
        show()                                          -- as it was; what two have hidden is back when both have shown it
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Slice = require("Core/Slice")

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
    if object:IsA("GuiObject") then
        return false -- its screen is hidden as a whole
    elseif object:IsA("LayerCollector") then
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

function OffScreen.hide(instance, wanted, gently)
    local mine = {} -- object -> true
    local over = false
    local function add(object)
        if not over and not mine[object] and (not wanted or wanted(object)) then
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
    local function sweep(slice)
        for _, object in ipairs(instance:GetDescendants()) do
            if over then
                return
            end
            if not slice or object:IsDescendantOf(instance) then -- it may be gone since the last frame
                add(object)
            end
            if slice then
                slice()
            end
        end
    end
    if gently then
        task.spawn(sweep, Slice.new())
    else
        sweep()
    end
    return function()
        if over then
            return
        end
        over = true
        added:Disconnect()
        removing:Disconnect()
        for object in pairs(mine) do
            remove(object)
        end
    end
end

function OffScreen.hideAll(list)
    local mine = {}
    for _, instance in ipairs(list) do
        for _, object in ipairs({ instance, table.unpack(instance:GetDescendants()) }) do
            if take(object) then
                table.insert(mine, object)
            end
        end
    end
    return function()
        for _, object in ipairs(mine) do
            give(object)
        end
        table.clear(mine)
    end
end

return OffScreen
