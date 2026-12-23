--[[
    Core/Slice.lua
    Long planning work in pieces, so that it never holds up a frame:

        local slice = Slice.new(yieldFn)
        for ... do
            if not slice() then
                return nil, "cancelled"
            end
            ...
        end

    A call waits for the next frame once the work since the last wait has used its share: a quarter
    of what a frame takes on this device, `shortest` (4 ms) to 16 ms. A fast device keeps its frame
    rate, and on a slow one (13 FPS: 77 ms a frame) the character does not stand still for dozens
    of frames. `yieldFn` does the waiting (default task.wait); false from it calls the work off.
]]

local Slice = {}

local SHARE = 0.25
local SHORTEST, LONGEST = 0.004, 0.016 -- seconds

function Slice.new(yieldFn, shortest)
    shortest = shortest or SHORTEST
    local started, length = os.clock(), shortest
    return function()
        local now = os.clock()
        if now - started < length then
            return true
        end
        local go = true
        if yieldFn then
            go = yieldFn() ~= false
        else
            task.wait()
        end
        started = os.clock()
        length = math.clamp((started - now) * SHARE, shortest, LONGEST)
        return go
    end
end

return Slice
