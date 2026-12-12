--!nonstrict
--=============================================================================
-- Atlas startup UI pacer (Pass 5 "load spread"), as a standalone module
--
-- Source: pass5-loadspread.lua.txt lines 53-95 (atlasTabsBuiltSoFar,
-- atlasUiOpsBuilt, atlasStartupComplete, atlasPaceUiBuild, watcher thread),
-- the tab stagger at the top of atlasVmHandlers[236] (lines 43232-43240) and
-- the config-write guard at the top of handler 263 (line 46332).
--
-- Behaviour is unchanged; the module only turns the file-level locals into
-- one pacer object and makes `wait`/`clock` injectable so it can be tested
-- offline. Defaults are task.wait and os.clock, as in Pass 5.
--
--   local Pacer = require(...)
--   local pacer = Pacer.new()
--   pacer.startWatcher()                   -- task.spawn(watcher), as Pass 5
--   Factories.setUiBuildHook(pacer.pace)   -- every UI element = one op
--   pacer.beforeTabBuild()                 -- at the start of each tab build
--   if pacer.isComplete() then writefile(...) end   -- config-write guard
--
-- NOTE: this pacing exists only in Pass 5. The working V3 build does not
-- contain it (recovery-work/docs/03 and 04, R3/R4).
--=============================================================================

local Pacer = {}

local OPS_PER_FRAME = 6 -- every 6th UI op yields one frame while loading
local TAB_STAGGER_SECONDS = 0.25 -- delay before every tab after the first
local FIRST_OP_POLL_SECONDS = 0.2
local QUIET_SECONDS = 3 -- no new op for this long (and >= 1 tab) = loaded
local FALLBACK_SECONDS = 60 -- loaded anyway this long after the first op

function Pacer.new(options)
    options = options or {}
    local wait = options.wait or task.wait
    local clock = options.clock or os.clock

    local tabsBuilt = 0
    local uiOpsBuilt = 0
    local startupComplete = false
    local firstOpClock = nil

    local pacer = {}

    -- Counts one UI build operation. While the window is still loading, every
    -- 6th operation yields one frame; afterwards it is a plain counter.
    function pacer.pace()
        uiOpsBuilt = uiOpsBuilt + 1

        if not startupComplete and uiOpsBuilt % OPS_PER_FRAME == 0 then
            wait()
        end
    end

    -- Tab stagger: the first tab (Home) builds at once, later tabs wait first.
    -- The tab itself counts as one UI op.
    function pacer.beforeTabBuild()
        if tabsBuilt > 0 then
            wait(TAB_STAGGER_SECONDS)
        end

        tabsBuilt = tabsBuilt + 1
        pacer.pace()
    end

    -- Records a built tab without the stagger (for callers that stagger
    -- themselves, and for tests).
    function pacer.tabBuilt()
        tabsBuilt = tabsBuilt + 1
    end

    function pacer.isComplete()
        return startupComplete
    end

    -- One iteration of the Pass 5 watcher loop. Phase 1 polls until the first
    -- UI op; phase 2 latches completion after a quiet period with at least
    -- one tab built, or after the absolute fallback.
    function pacer.runWatcherStep()
        if startupComplete then
            return
        end

        if not firstOpClock then
            wait(FIRST_OP_POLL_SECONDS)

            if uiOpsBuilt > 0 then
                firstOpClock = clock()
            end

            return
        end

        local opsSnapshot = uiOpsBuilt
        wait(QUIET_SECONDS)

        if (tabsBuilt > 0 and uiOpsBuilt == opsSnapshot) or clock() - firstOpClock > FALLBACK_SECONDS then
            startupComplete = true
        end
    end

    -- The Pass 5 watcher thread.
    function pacer.startWatcher()
        return task.spawn(function()
            while not startupComplete do
                pacer.runWatcherStep()
            end
        end)
    end

    return pacer
end

return Pacer
