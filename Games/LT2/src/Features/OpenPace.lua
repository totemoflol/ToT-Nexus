--[[
    Features/OpenPace.lua
    Smart Pacing for the Ball Opener (Features/Opener.lua): finds out how the game's server takes presses of one kind (gifts, or
    boxes) and how the opener should press. One object per kind; what it learns lasts for the session.

    The server's code cannot be seen. Four kinds of server were tried offline (Research/BSS/tools/sim, test `lumber`), and each
    wants another way of pressing:
      takes all at once      press everything, again every REPEAT seconds (the old way)
      queues every press     press each item once; a repeat only waits in the line, so none while the server is still taking
      drops presses meanwhile   presses are lost: a steady stream of single presses (one every STREAM s, to the item pressed
                             longest ago), so one is there the moment the server is free
      every press restarts its wait   spam keeps it locked for ever: one press per interval, longer while nothing is taken,
                             a little shorter after each taken press
    How it finds out: every new item is pressed once and nothing is repeated ("probe"). Two taken within PARALLEL_GAP of each other
    = all at once. Two more taken one by one with no repeat = a queue. No second one within PROBE_WAIT of the last = the server drops
    them: stream. A stream that gets nothing taken for STALL seconds = the wait restarts: spaced presses.

        local pace = OpenPace.new("gifts")
        pace:mode() -> "probe" | "parallel" | "queue" | "stream" | "spaced"
        pace:update(now, waiting)           timers; returns a line for the log when the mode changed
        pace:accepted(now, waiting, paced)  an item of this kind was taken; returns a log line or nil
        pace:missed(now)                    a spaced press was not taken within CONFIRM
        pace:due(now) / pace:sent(now)      for stream and spaced: one press per turn
        pace:repeatAfter(now) -> seconds after which an item may be pressed again, or nil = not now
        pace:rate(now) -> taken a second (last RATE_WINDOW s)    pace:interval() -> seconds between presses (stream / spaced)
]]

local OpenPace = {}
OpenPace.__index = OpenPace

OpenPace.CONFIRM = 1.0 -- s a spaced press may take to be answered at most (less once the answers' time is known: confirm())
local REPEAT = 0.15 -- s between two presses of one item when the server takes all at once
local STREAM = 0.04 -- s between two single presses in the stream
local PARALLEL_GAP = 0.06 -- s: two taken closer than this were taken together
local PROBE_WAIT = 0.8 -- s without a second item taken before the probe calls it "drops presses"
local STALL = 1.6 -- s of streaming with nothing taken before it calls it "the wait restarts"
local QUEUE_STALL = 2 -- s at least with nothing taken before a queue's items are pressed again (more for a slow queue)
local SPACED_START, SPACED_MAX = 0.5, 4
local RATE_WINDOW = 5 -- s
local lastAny = nil -- os.clock() anything of any kind was last taken: a server busy with the other kind is not idle
-- Spaced presses of both kinds share one interval and one clock: where both are spaced the server's wait is most likely one for
-- both, and each press restarts it for the other kind too (two intervals of their own pulled against each other, offline).
local SPACE = { every = SPACED_START, next = 0, kinds = {} }

local LINES = {
    parallel = "the game takes several %s at once: all are pressed together",
    queue = "the game takes %s one by one and keeps every press in a line: each is pressed once, no repeats while it works",
    stream = "the game takes one of the %s at a time and drops the presses meanwhile: single presses in a steady stream",
    spaced = "the game takes no %s while they are pressed often: presses are spaced out (%.2f s) and moved closer while they are taken",
}

function OpenPace.new(label)
    return setmetatable({
        label = label,
        state = "probe",
        since = nil, -- os.clock() the probe started (its first press)
        taken = {}, -- accept times (rate)
        lastTaken = nil,
        probeTaken = {},
        gaps = {}, -- recent gaps between accepts while one at a time
        nextAt = 0,
        misses = 0,
        answers = {}, -- seconds from a press to its item being gone
    }, OpenPace)
end

function OpenPace:mode()
    return self.state
end

function OpenPace:interval()
    if self.state == "stream" then
        return STREAM
    elseif self.state == "spaced" then
        return SPACE.every
    end
    return nil
end

local function median(list)
    if #list == 0 then
        return nil
    end
    local sorted = table.clone(list)
    table.sort(sorted)
    return sorted[math.ceil(#sorted / 2)]
end

function OpenPace:switch(state, now)
    SPACE.kinds[self] = nil
    if state == "spaced" then
        SPACE.every = SPACED_START -- afresh: the stream that held the server's wait open has stopped
        SPACE.kinds[self] = true
    end
    self.state = state
    self.nextAt = now
    self.misses = 0
    return LINES[state] and LINES[state]:format(self.label, SPACE.every) or nil
end

function OpenPace:sent(now)
    if self.state == "probe" and not self.since then
        self.since = now
    end
    if self.state == "stream" then
        self.nextAt = math.max(self.nextAt, now - STREAM) + STREAM -- a late frame does not push the turns back
    elseif self.state == "spaced" then
        SPACE.next = now + SPACE.every
    end
end

-- How long a spaced press may take to be answered: 2.5 x the usual answer, 0.25 to CONFIRM seconds.
function OpenPace:confirm()
    local usual = median(self.answers)
    return usual and math.clamp(usual * 2.5, 0.25, OpenPace.CONFIRM) or OpenPace.CONFIRM
end

function OpenPace:answered(seconds)
    table.insert(self.answers, seconds)
    if #self.answers > 12 then
        table.remove(self.answers, 1)
    end
end

function OpenPace:due(now)
    if self.state == "spaced" then
        return now >= SPACE.next
    end
    return now >= self.nextAt
end

-- After how long an item that is still there may be pressed again (nil: not now).
function OpenPace:repeatAfter(now)
    if self.state == "parallel" then
        return REPEAT
    elseif self.state == "queue" then
        local wait = math.max(QUEUE_STALL, (median(self.gaps) or 0) * 4)
        local last = math.max(self.lastTaken or -math.huge, lastAny or -math.huge)
        if now - last < wait then
            return nil -- it is still working through the line
        end
        return wait
    end
    return nil -- probe: once each; stream and spaced press one at a time by themselves
end

function OpenPace:rate(now)
    local taken = self.taken
    while taken[1] and now - taken[1] > RATE_WINDOW do
        table.remove(taken, 1)
    end
    return #taken / RATE_WINDOW
end

function OpenPace:accepted(now, waiting, paced)
    table.insert(self.taken, now)
    local last = self.lastTaken
    self.lastTaken = now
    lastAny = now
    if last and now - last < PARALLEL_GAP and waiting >= 1 and self.state ~= "parallel" then
        return self:switch("parallel", now)
    end
    if last and now - last >= PARALLEL_GAP and now - last < 30 then
        table.insert(self.gaps, now - last)
        if #self.gaps > 12 then
            table.remove(self.gaps, 1)
        end
    end
    if self.state == "probe" then
        table.insert(self.probeTaken, now)
        if #self.probeTaken >= 3 then
            return self:switch("queue", now) -- three taken one by one, no repeat sent: the presses wait in a line
        end
    elseif self.state == "spaced" and paced then
        SPACE.every = math.max(STREAM, SPACE.every * 0.92)
        self.misses = 0
    elseif self.state == "stream" then
        self.misses = 0
    end
    return nil
end

function OpenPace:missed(_now)
    if self.state == "spaced" then
        SPACE.every = math.min(SPACED_MAX, SPACE.every * 1.5)
    end
end

-- Timers. `waiting` = items of this kind pressed and still there.
function OpenPace:update(now, waiting)
    if waiting < 1 then
        return nil
    end
    local quiet = now - (self.lastTaken or self.since or now)
    local idle = math.min(quiet, now - (lastAny or self.since or now)) -- nothing of any kind taken: the server is not busy
    local othersSpaced = next(SPACE.kinds) ~= nil and not SPACE.kinds[self]
    if self.state == "probe" and self.since then
        if #self.probeTaken >= 2 and quiet >= PROBE_WAIT * 2 then
            return self:switch("queue", now) -- two taken, then a long wait: a slow line
        elseif #self.probeTaken < 2 and now - self.since >= PROBE_WAIT and idle >= PROBE_WAIT then
            return self:switch(othersSpaced and "spaced" or "stream", now) -- the other kind found a wait that presses restart
        end
    elseif self.state == "stream" then
        self.streamSince = self.streamSince or now
        if othersSpaced and quiet >= PROBE_WAIT then
            return self:switch("spaced", now)
        elseif idle >= STALL and now - self.streamSince >= STALL then
            return self:switch("spaced", now)
        end
    elseif self.state == "queue" then
        self.streamSince = nil
    end
    if self.state ~= "stream" then
        self.streamSince = nil
    end
    return nil
end

return OpenPace
