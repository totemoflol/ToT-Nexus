--[[
    Loading/Pacer.lua
    Startup frame pacer and "loading finished" latch.

    Ported from the Pass 5 load-spread edition (atlasPaceUiBuild and the
    atlasStartupComplete watcher):

      * Every UI creation calls Pacer.step(). While Atlas X is still
        loading, a call yields one frame once the current frame has used
        FRAME_BUDGET seconds of CPU time or built MAX_OPS_PER_FRAME
        controls, whichever comes first. At least OPS_PER_FRAME controls
        are built per frame. Fast devices therefore build several times
        more per frame than the old fixed count, while slow devices still
        never spend long in one frame (no freeze on execute, no CPU spike
        that makes the executor kill the script).
      * Pacer.complete() flips the latch: pacing stops (runtime UI building
        is instant) and config saving is unblocked.
      * A watchdog flips the latch after MAX_STARTUP_SECONDS no matter what,
        so saving can never stay blocked forever.
]]

local Pacer = {}

-- Knobs.
Pacer.OPS_PER_FRAME = 6 -- minimum controls per frame (the old fixed count)
Pacer.MAX_OPS_PER_FRAME = 24 -- hard cap per frame, whatever the time budget says
Pacer.FRAME_BUDGET = 0.004 -- seconds of CPU time one frame may spend building UI
Pacer.TAB_STAGGER = 0.05 -- seconds between background tabs (Pass 5 used 0.25; the open tab and features come first)
Pacer.MAX_STARTUP_SECONDS = 60

local opsBuilt = 0
local opsThisFrame = 0
local frameStartedAt = nil
local startupComplete = false
local completeCallbacks = {}

local function frameIsFull()
    if opsThisFrame >= Pacer.MAX_OPS_PER_FRAME then
        return true
    end
    if opsThisFrame < Pacer.OPS_PER_FRAME then
        return false
    end
    return os.clock() - frameStartedAt >= Pacer.FRAME_BUDGET
end

function Pacer.step()
    opsBuilt += 1
    if startupComplete then
        return
    end
    if frameStartedAt == nil then
        frameStartedAt = os.clock()
    end
    opsThisFrame += 1
    if frameIsFull() then
        task.wait()
        opsThisFrame = 0
        frameStartedAt = os.clock()
    end
end

function Pacer.isComplete()
    return startupComplete
end

function Pacer.opsBuilt()
    return opsBuilt
end

function Pacer.onComplete(callback)
    if startupComplete then
        task.spawn(callback)
    else
        table.insert(completeCallbacks, callback)
    end
end

function Pacer.complete()
    if startupComplete then
        return
    end
    startupComplete = true
    local callbacks = completeCallbacks
    completeCallbacks = {}
    for _, callback in ipairs(callbacks) do
        task.spawn(callback)
    end
end

-- Starts the absolute fallback timer. Returns the watchdog thread.
function Pacer.startWatchdog()
    return task.delay(Pacer.MAX_STARTUP_SECONDS, function()
        if not startupComplete then
            warn("[Atlas X] Startup watchdog: forcing load completion")
            Pacer.complete()
        end
    end)
end

return Pacer
