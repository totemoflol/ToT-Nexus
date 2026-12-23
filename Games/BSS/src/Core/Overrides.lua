--[[
    Core/Overrides.lua
    Properties of the game that more than one feature changes (Anti Lag and
    Lite Mode both touch the graphics quality, shadows, fog and water).

        Overrides.set("lite", Lighting, "GlobalShadows", false)
        Overrides.release("lite")

    The game's own value is remembered once, by the first feature that changes
    it, and comes back when the last one lets go, whatever the order they are
    switched off in. While a property is held, a new value the game writes is
    kept as the one to go back to, and the held value is written again.
]]

local Overrides = {}

local entries = {} -- { object, property, original, held = { { owner, value } ... } }, the last held value wins
local watchers = {} -- object -> its Changed connection

local function read(object, property)
    return pcall(function()
        return object[property]
    end)
end

local function write(object, property, value)
    return (pcall(function()
        object[property] = value
    end))
end

local function find(object, property)
    for index, entry in ipairs(entries) do
        if entry.object == object and entry.property == property then
            return entry, index
        end
    end
    return nil
end

-- The game wrote to a held property: remember its value and hold ours again.
local function onChanged(object, property)
    local entry = find(object, property)
    if not entry then
        return
    end
    local wanted = entry.held[#entry.held].value
    local ok, current = read(object, property)
    if ok and current ~= wanted then
        entry.original = current
        write(object, property, wanted)
    end
end

local function watch(object)
    if watchers[object] then
        return
    end
    pcall(function()
        watchers[object] = object.Changed:Connect(function(property)
            onChanged(object, property)
        end)
    end)
end

local function unwatch(object)
    for _, entry in ipairs(entries) do
        if entry.object == object then
            return
        end
    end
    if watchers[object] then
        watchers[object]:Disconnect()
        watchers[object] = nil
    end
end

-- Holds `object[property]` at `value` for `owner`. False when the game or the executor does not allow it.
function Overrides.set(owner, object, property, value)
    local entry = find(object, property)
    if not entry then
        local ok, original = read(object, property)
        if not ok then
            return false
        end
        entry = { object = object, property = property, original = original, held = {} }
    end
    if not write(object, property, value) then
        return false
    end
    if #entry.held == 0 then
        table.insert(entries, entry)
    end
    for index, held in ipairs(entry.held) do
        if held.owner == owner then
            table.remove(entry.held, index)
            break
        end
    end
    -- As the game keeps it: a number it stores less exactly (0.1) reads back a little different.
    local ok, stored = read(object, property)
    table.insert(entry.held, { owner = owner, value = if ok then stored else value })
    watch(object)
    return true
end

-- The game's own value of a held property (nil when nobody holds it).
function Overrides.original(object, property)
    local entry = find(object, property)
    return entry and entry.original
end

-- Lets go of everything `owner` holds.
function Overrides.release(owner)
    for index = #entries, 1, -1 do
        local entry = entries[index]
        for position, held in ipairs(entry.held) do
            if held.owner == owner then
                table.remove(entry.held, position)
                local top = entry.held[#entry.held]
                if not top then
                    table.remove(entries, index)
                    unwatch(entry.object)
                end
                write(entry.object, entry.property, if top then top.value else entry.original)
                break
            end
        end
    end
end

return Overrides
