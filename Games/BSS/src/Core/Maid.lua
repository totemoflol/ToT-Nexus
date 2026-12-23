--[[
    Core/Maid.lua
    Collects things that must be cleaned up on unload: connections, instances,
    threads and cleanup functions. `Maid:Clean()` releases everything.
]]

local Maid = {}
Maid.__index = Maid

function Maid.new()
    return setmetatable({ _items = {} }, Maid)
end

-- Adds an item and returns it (so `local gui = maid:Give(Instance.new(...))` works).
function Maid:Give(item)
    table.insert(self._items, item)
    return item
end

local function release(item)
    local itemType = typeof(item)
    if itemType == "RBXScriptConnection" then
        item:Disconnect()
    elseif itemType == "Instance" then
        item:Destroy()
    elseif itemType == "thread" then
        if coroutine.status(item) ~= "dead" and item ~= coroutine.running() then
            task.cancel(item)
        end
    elseif itemType == "function" then
        item()
    elseif itemType == "table" then
        if type(item.Disconnect) == "function" then
            item:Disconnect()
        elseif type(item.Destroy) == "function" then
            item:Destroy()
        elseif type(item.Clean) == "function" then
            item:Clean()
        end
    end
end

-- Releases every item in reverse order of insertion. Errors are swallowed so
-- one failing cleanup can never block the rest of the unload.
function Maid:Clean()
    local items = self._items
    self._items = {}
    for index = #items, 1, -1 do
        pcall(release, items[index])
    end
end

Maid.Destroy = Maid.Clean

return Maid
