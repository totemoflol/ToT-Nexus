--[[
    Features/OpenPace.lua
    Smart Pacing for the Ball Opener (Features/Opener.lua): learns how fast the game's server takes presses of one kind (gifts,
    or boxes) and times the presses to it. One object per kind.

    While nothing is known, the opener sends everything at once and repeats it (burst). Every accepted press (the gift or box is
    gone) is noted with how many others of the kind were pressed and still waiting at that moment:
    - two accepted within PARALLEL_GAP of each other while others waited: the server takes several at once, burst stays (and
      no learning for PARALLEL_HOLD seconds);
    - LEARN + 1 accepts in a row one at a time while others waited: the server takes them one by one. The interval is then the
      median gap x 0.9, and the opener sends ONE press of the kind per interval, to the item pressed longest ago. Repeating every
      item while the server is busy only queues up behind it, or restarts its wait.
    In paced mode the interval follows the answers like a dimmer: a paced press taken within CONFIRM seconds makes it 5%
    shorter, two that were not make it 25% longer (an item can be out of the server's reach, so one miss says little).
    Several taken together in paced mode means the limit is gone: back to burst.

        local pace = OpenPace.new("gifts")
        pace:interval() -> seconds or nil (burst)     pace:due(now)    pace:sent(now)
        pace:accepted(now, waiting, wasPaced)    pace:missed(now)    pace:rate(now) -> accepted a second (last RATE_WINDOW s)
]]

local OpenPace = {}
OpenPace.__index = OpenPace

OpenPace.CONFIRM = 1.0 -- s a paced press may take to be answered
local PARALLEL_GAP = 0.06 -- s: two accepts closer than this were taken together
local PARALLEL_HOLD = 60 -- s without learning after several were taken together
local LEARN = 3 -- gaps needed to call it one at a time
local FORGET_GAP = 5 -- s: an accept this long after the last starts the learning again
local MIN_INTERVAL, MAX_INTERVAL = 0.05, 3
local RATE_WINDOW = 5 -- s

function OpenPace.new(label)
    return setmetatable({
        label = label,
        every = nil, -- s between presses while paced, nil = burst
        nextAt = 0,
        seen = {}, -- accept times while learning
        parallelUntil = 0,
        misses = 0,
        taken = {}, -- accept times for the rate
    }, OpenPace)
end

function OpenPace:interval()
    return self.every
end

function OpenPace:due(now)
    if not self.every then
        return true
    end
    if now - self.nextAt > self.every then
        self.nextAt = now -- idle for a while: no catching up in a burst
    end
    return now >= self.nextAt
end

function OpenPace:sent(now)
    if self.every then
        self.nextAt = math.max(self.nextAt, now) + self.every
    end
end

function OpenPace:rate(now)
    local taken = self.taken
    while taken[1] and now - taken[1] > RATE_WINDOW do
        table.remove(taken, 1)
    end
    return #taken / RATE_WINDOW
end

-- A press of this kind was taken by the server. `waiting` = other items of the kind pressed and still there; `wasPaced` = it
-- was a paced press still within CONFIRM. Returns a line for the log when the mode changed.
function OpenPace:accepted(now, waiting, wasPaced)
    table.insert(self.taken, now)
    local seen = self.seen
    local last = seen[#seen]
    if self.every then
        if last and now - last < PARALLEL_GAP then
            self.every = nil
            self.parallelUntil = now + PARALLEL_HOLD
            table.clear(seen)
            return ("the game takes several %s at once again: all are pressed together"):format(self.label)
        end
        table.clear(seen)
        table.insert(seen, now)
        if wasPaced then
            self.every = math.max(MIN_INTERVAL, self.every * 0.95)
            self.misses = 0
        end
        return nil
    end
    if now < self.parallelUntil then
        return nil
    end
    if waiting < 1 or (last and now - last > FORGET_GAP) then
        table.clear(seen) -- nothing else was waiting: says nothing about a limit
        if waiting >= 1 then
            table.insert(seen, now)
        end
        return nil
    end
    if last and now - last < PARALLEL_GAP then
        self.parallelUntil = now + PARALLEL_HOLD
        table.clear(seen)
        return nil
    end
    table.insert(seen, now)
    if #seen <= LEARN then
        return nil
    end
    local gaps = {}
    for at = 2, #seen do
        table.insert(gaps, seen[at] - seen[at - 1])
    end
    table.sort(gaps)
    local every = math.clamp(gaps[math.ceil(#gaps / 2)] * 0.9, MIN_INTERVAL, MAX_INTERVAL)
    self.every = every
    self.nextAt = now
    self.misses = 0
    table.clear(seen)
    table.insert(seen, now)
    return ("the game takes %s one at a time, about one every %.2f s: presses are timed to that now"):format(self.label, every)
end

-- A paced press was not taken within CONFIRM.
function OpenPace:missed(_now)
    if not self.every then
        return
    end
    self.misses += 1
    if self.misses >= 2 then
        self.misses = 0
        self.every = math.min(MAX_INTERVAL, self.every * 1.25)
    end
end

return OpenPace
