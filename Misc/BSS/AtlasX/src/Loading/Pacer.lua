--[[
    Loading/Pacer.lua
    Startup frame pacer and "loading finished" latch.

      * Every UI creation calls Pacer.step(), every feature start Pacer.breathe(). While Atlas X is
        still loading, a call waits for the next frame once this frame has used its share of CPU
        time: a fifth of what a frame takes on this device, 4 to 16 ms. A fast device keeps its
        frame rate, a slow one (13 FPS: 77 ms a frame) does not wait dozens of frames for work of
        a few milliseconds, and neither freezes or makes the executor kill the script.
      * Pacer.complete() flips the latch: pacing stops (runtime UI building is instant) and config
        saving is unblocked.
      * A watchdog flips the latch after MAX_STARTUP_SECONDS no matter what, so saving can never
        stay blocked forever.
]]

local Pacer = {}

-- Knobs.
Pacer.FRAME_SHARE = 0.2 -- of a frame's time that may go into loading
Pacer.MIN_BUDGET, Pacer.MAX_BUDGET = 0.004, 0.016 -- seconds
Pacer.MAX_OPS_PER_FRAME = 60 -- hard cap, for devices whose clock is too coarse to measure with
Pacer.TAB_STAGGER = 0.03 -- seconds between background tabs (the open tab and the features come first)
Pacer.MAX_STARTUP_SECONDS = 60

local opsBuilt = 0
local opsThisFrame = 0
local budget = Pacer.MIN_BUDGET
local frameStartedAt = nil
local startupComplete = false
local completeCallbacks = {}

-- Waits for the next frame when this one has done its share.
function Pacer.breathe()
    if startupComplete then
        return
    end
    local now = os.clock()
    if frameStartedAt == nil then
        frameStartedAt = now
    end
    opsThisFrame += 1
    if now - frameStartedAt >= budget or opsThisFrame >= Pacer.MAX_OPS_PER_FRAME then
        local frame = task.wait()
        budget = math.clamp((tonumber(frame) or 0) * Pacer.FRAME_SHARE, Pacer.MIN_BUDGET, Pacer.MAX_BUDGET)
        opsThisFrame = 0
        frameStartedAt = os.clock()
    end
end

function Pacer.step()
    opsBuilt += 1
    Pacer.breathe()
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
