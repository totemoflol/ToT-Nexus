--[[
    Core/Backoff.lua
    Growing waits after something failed, kept per key (a planter slot, a
    monster, a puffshroom ...):

        local trips = Backoff.new(20, 600) -- first and longest wait in seconds
        trips:Fail(key)     -- it failed: returns the wait, 20, 40, 80 ... 600
        trips:Waiting(key)  -- true while that wait lasts
        trips:Clear(key)    -- it worked again
        trips:Reset()       -- forget every key

    A key may be an Instance; entries of destroyed instances are dropped.
]]

local Backoff = {}
Backoff.__index = Backoff

function Backoff.new(first, longest)
    return setmetatable({ first = first, longest = longest, entries = {} }, Backoff)
end

function Backoff:Fail(key)
    for other in pairs(self.entries) do
        if typeof(other) == "Instance" and other.Parent == nil then
            self.entries[other] = nil
        end
    end
    local entry = self.entries[key] or { count = 0 }
    entry.count += 1
    local seconds = math.min(self.first * 2 ^ (entry.count - 1), self.longest)
    entry.untilTime = os.clock() + seconds
    self.entries[key] = entry
    return seconds
end

function Backoff:Waiting(key)
    local entry = self.entries[key]
    return entry ~= nil and os.clock() < entry.untilTime
end

function Backoff:Clear(key)
    self.entries[key] = nil
end

function Backoff:Reset()
    table.clear(self.entries)
end

return Backoff
