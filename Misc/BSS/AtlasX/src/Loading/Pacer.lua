--[[
    Loading/Pacer.lua
    Startup frame pacer and "loading finished" latch.

    Ported from the Pass 5 load-spread edition (atlasPaceUiBuild and the
    atlasStartupComplete watcher):

      * Every UI creation calls Pacer.step(). While Atlas X is still
        loading, every OPS_PER_FRAME-th call yields one frame, so a single
        frame never builds more than a handful of controls (no freeze on
        execute, no CPU spike that makes the executor kill the script).
      * Pacer.complete() flips the latch: pacing stops (runtime UI building
        is instant) and config saving is unblocked.
      * A watchdog flips the latch after MAX_STARTUP_SECONDS no matter what,
        so saving can never stay blocked forever.
]]

local Pacer = {}

-- Knobs (same meaning as the Pass 5 knobs).
Pacer.OPS_PER_FRAME = 6 -- raise to build faster, lower to pace harder
Pacer.TAB_STAGGER = 0.12 -- seconds between tabs (Pass 5 used 0.25)
Pacer.MAX_STARTUP_SECONDS = 60

local opsBuilt = 0
local startupComplete = false
local completeCallbacks = {}

function Pacer.step()
    opsBuilt += 1
    if not startupComplete and opsBuilt % Pacer.OPS_PER_FRAME == 0 then
        task.wait()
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
