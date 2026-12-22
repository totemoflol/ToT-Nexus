--[[
    Features/Runner.lua
    Priority job runner: Atlas X's version of the Atlas "master autofarm
    dispatcher".

    Features that need to MOVE the character (farming, converting, toys,
    planters, combat) register a job. The runner always runs the
    highest-priority job that is ready, so only one feature controls the
    character at a time. A running job calls `Runner.shouldContinue(job)`
    between steps and returns when a higher-priority job becomes ready
    (for example Autofarm yields to Convert when the bag is full).

    Job fields:
        Name      shown in the status bar
        Priority  higher runs first
        Ready()   returns true when the job wants to run (its own switch included)
        Run(job)  does the work; may yield; should return reasonably often
        StuckWatch  optional: a trip job. If three runs in a row last 15 s or
                  more without the character moving 5 studs, the job is
                  paused for 5 minutes (so a trip that cannot happen never
                  keeps the character away from farming)
        TripPauseMax  optional: longest pause (seconds, default 600) after runs
                  that ended because the place could not be reached. Such a job
                  is paused for 20 s, then 40, 80 ..., so that one locked field
                  or unreachable monster never keeps the others waiting.
                  0 = never paused (the job has its own waiting rules)

    Features that do NOT move the character (item use, hive rolling,
    webhook ...) run as TaskManager loops instead.

    Stop Everything (Atlas runtimeFlags.stop, pass5 handlers 16, 45 and 53)
    is a pause switch: while it is on no job runs, the character stops and
    Binder stops every automation loop. Settings are not changed, so
    turning it off carries on where things were.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local TaskManager = require("Core/TaskManager")
local Logger = require("Core/Logger")
local Movement = require("Game/Movement")
local Player = require("Game/Player")

local Runner = {}

local jobs = {}
local running = false
local currentJob = nil
local statusText = "Idle"
local statusListeners = {}
local paused = false
local pauseListeners = {}

function Runner.register(job)
    assert(type(job.Name) == "string", "job needs a Name")
    assert(type(job.Ready) == "function" and type(job.Run) == "function", "job needs Ready and Run")
    job.Priority = job.Priority or 0
    table.insert(jobs, job)
    table.sort(jobs, function(a, b)
        return a.Priority > b.Priority
    end)
    return job
end

function Runner.jobs()
    return jobs
end

-- Pauses `job` for `seconds` (it is not asked to run until then).
function Runner.pause(job, seconds)
    job.PausedUntil = os.clock() + seconds
end

local STUCK_RUN_SECONDS = 15
local STUCK_DISTANCE = 5
local STUCK_RUNS = 3
local STUCK_PAUSE = 300
local stuckRuns = {} -- job -> consecutive runs without movement
local TRIP_PAUSE = 20
local TRIP_PAUSE_MAX = 600
local tripFails = {} -- job -> runs in a row that ended with a failed trip

local function isReady(job)
    if job.PausedUntil and os.clock() < job.PausedUntil then
        return false
    end
    local ok, result = pcall(job.Ready)
    if not ok then
        Logger.debug("Ready() failed for " .. job.Name .. ": " .. tostring(result))
        return false
    end
    return result == true
end

local function pickJob()
    if paused then
        return nil
    end
    for _, job in ipairs(jobs) do
        if isReady(job) then
            return job
        end
    end
    return nil
end

-- A run whose last trip failed (locked zone, sent back, no way there) pauses the job for a while.
local function checkTrip(job, tripBefore)
    local trip = Movement.lastTrip
    if trip == nil or trip == tripBefore or job.TripPauseMax == 0 then
        return
    end
    if trip.ok then
        tripFails[job] = nil
        return
    end
    local fails = (tripFails[job] or 0) + 1
    tripFails[job] = fails
    local seconds = math.min(TRIP_PAUSE * 2 ^ (fails - 1), job.TripPauseMax or TRIP_PAUSE_MAX)
    Runner.pause(job, seconds)
    Logger.info(("%s: could not get there (%s); next try in %d s"):format(job.Name, tostring(trip.reason), seconds))
end

-- Status text (Home tab, top bar).
function Runner.setStatus(text)
    text = tostring(text)
    if text == statusText then
        return
    end
    statusText = text
    for _, listener in ipairs(statusListeners) do
        task.spawn(listener, statusText)
    end
end

function Runner.status()
    return statusText
end

function Runner.onStatus(listener)
    table.insert(statusListeners, listener)
    return function()
        local index = table.find(statusListeners, listener)
        if index then
            table.remove(statusListeners, index)
        end
    end
end

function Runner.current()
    return currentJob
end

-- Called by running jobs between steps.
-- Jobs are asked "ready?" through this cache: walking loops call
-- Runner.shouldContinue every frame, and each call used to run every
-- higher-priority job's Ready() (each reading many settings). A job's
-- readiness does not change faster than READY_TTL, so the answer is reused.
local READY_TTL = 0.1
local readyAt = {} -- job -> os.clock() of the cached answer
local readyValue = {}

local function isReadyCached(job)
    local now = os.clock()
    local at = readyAt[job]
    if at and now - at < READY_TTL then
        return readyValue[job]
    end
    local value = isReady(job)
    readyAt[job], readyValue[job] = now, value
    return value
end

function Runner.shouldContinue(job)
    if not running or currentJob ~= job or paused then
        return false
    end
    if not Player.alive() then
        return false
    end
    for _, other in ipairs(jobs) do
        if other == job then
            return isReadyCached(job)
        end
        if isReadyCached(other) then
            return false -- a higher-priority job wants the character
        end
    end
    return true
end

local function loop()
    while running do
        if not Player.alive() then
            Runner.setStatus("Waiting for character")
            Player.waitForCharacter(30)
            task.wait(1)
        end
        local job = pickJob()
        if job then
            currentJob = job
            Runner.setStatus(job.Name)
            local started = os.clock()
            local startPosition = job.StuckWatch and Player.position() or nil
            local tripBefore = Movement.lastTrip
            local ok, err = xpcall(job.Run, debug.traceback, job)
            currentJob = nil
            table.clear(readyAt) -- what this run changed (a wait, a finished task) counts for the next job at once
            if startPosition then
                local endPosition = Player.position()
                local moved = endPosition and (endPosition - startPosition).Magnitude or math.huge
                if os.clock() - started >= STUCK_RUN_SECONDS and moved < STUCK_DISTANCE then
                    stuckRuns[job] = (stuckRuns[job] or 0) + 1
                    if stuckRuns[job] >= STUCK_RUNS then
                        stuckRuns[job] = nil
                        Runner.pause(job, STUCK_PAUSE)
                        Logger.warn(("%s ran %d times in a row without the character moving; paused for %d s"):format(job.Name, STUCK_RUNS, STUCK_PAUSE))
                    end
                else
                    stuckRuns[job] = nil
                end
            end
            checkTrip(job, tripBefore)
            if not ok then
                Logger.error(job.Name .. " failed: " .. tostring(err))
                task.wait(2)
            elseif os.clock() - started < 0.2 then
                task.wait(0.5) -- job returned instantly; avoid a busy loop
            end
        else
            Runner.setStatus(paused and "Stopped" or "Idle")
            task.wait(0.5)
        end
        task.wait()
    end
end

function Runner.start()
    if running then
        return
    end
    running = true
    TaskManager:Spawn("runner", loop)
end

function Runner.stop()
    running = false
    currentJob = nil
    TaskManager:Cancel("runner")
    Movement.stop()
    Runner.setStatus("Stopped")
end

-- Atlas "Stop Everything": pauses everything while on (no job runs, the
-- character stops, automation loops stop) without changing any setting;
-- turning it off resumes. Features can also call it, as Atlas's own
-- features set the switch while they need the character.
function Runner.setPaused(value)
    value = value == true
    if paused == value then
        return
    end
    paused = value
    if value then
        Movement.stop()
        Runner.setStatus("Stopped")
        Logger.warn("Stop Everything: paused")
    else
        Runner.setStatus("Idle")
        Logger.info("Stop Everything: resumed")
    end
    for _, listener in ipairs(pauseListeners) do
        task.spawn(listener, value)
    end
end

function Runner.isPaused()
    return paused
end

-- listener(paused) runs whenever Stop Everything changes.
function Runner.onPause(listener)
    table.insert(pauseListeners, listener)
end

return Runner
