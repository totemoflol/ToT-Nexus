--[[
    Features/Home/Balance.lua
    Home > Balance: are the hive's bees converting as fast as you collect?

    Once a second the bag (pollen) and the honey count are sampled and kept for the
    last WINDOW seconds, split by whether Atlas X was converting (Convert.isConverting).
    The RATES are the last RATE_WINDOW (3) seconds only, per second, so a sudden burst
    (a token, a coconut, a Precise shot) shows at once instead of being averaged away:
      collecting   pollen gained per second
      converting   pollen lost per second
      honey        honey gained per second
    The share of the longer window spent converting ("at the hive") stays a 5-minute figure.

    The verdict:
      Balanced              the bag empties quickly enough: little of the time is spent at the hive
      Low conversion rate   the bag gained pollen over the last 3 seconds while converting (more
                            comes in than the hive converts) or more than LOW_SHARE of the last 5
                            minutes went to converting
      Bag full              the bag is full and nothing is converting (waiting, or another job)
    One cycle is a farm phase until the bag is full and a convert phase until it is empty, so with
    collecting rate c and converting rate v the share of time at the hive is c / (c + v): above
    LOW_SHARE the hive's conversion is the limit on honey per hour (more convert rate, from bees,
    masks, Bubble Bloat and the like, or a smaller bag, would pay off).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Player = require("Game/Player")
local Util = require("Core/Util")
local TaskManager = require("Core/TaskManager")
local Convert = require("Features/Farming/Convert")

local Balance = {}

local WINDOW = 300 -- seconds looked at
local SAMPLE_INTERVAL = 1
local RATE_WINDOW = 3 -- seconds the rates are calculated over
local MIN_SECONDS = 5 -- samples needed before a verdict
local MIN_CONVERT_SECONDS = 15 -- converting time needed before the share counts
local LOW_SHARE = 0.4 -- more than this share of the time at the hive is too much
local FULL_PERCENT = 99
local FULL_WAIT = 20 -- seconds of a full bag without converting before "Bag full"

local samples = {} -- { at, gain, loss, converting, honey }
local lastPollen, lastHoney = nil, nil
local fullSince = nil

local function sample()
    local now = os.clock()
    local pollen, honey = Player.pollen(), Player.honey()
    if type(pollen) ~= "number" or type(honey) ~= "number" then
        return
    end
    local converting = Convert.isConverting() == true
    if lastPollen ~= nil then
        local change = pollen - lastPollen
        table.insert(samples, {
            at = now,
            gain = change > 0 and change or 0,
            loss = change < 0 and -change or 0,
            converting = converting,
            honey = (lastHoney and honey > lastHoney) and (honey - lastHoney) or 0,
        })
        while samples[1] and now - samples[1].at > WINDOW do
            table.remove(samples, 1)
        end
    end
    lastPollen, lastHoney = pollen, honey
    if Player.pollenPercent() >= FULL_PERCENT and not converting then
        fullSince = fullSince or now
    else
        fullSince = nil
    end
end
Balance.sample = sample

function Balance.reset()
    table.clear(samples)
    lastPollen, lastHoney, fullSince = nil, nil, nil
end

-- The newest RATE_WINDOW samples (one per second, the newest first); none older than twice the window,
-- so a pause (Stop Everything, a stalled client) does not stretch them.
local function recent()
    local list = {}
    local from = os.clock() - RATE_WINDOW * 2
    for index = #samples, 1, -1 do
        if #list >= RATE_WINDOW or samples[index].at < from then
            break
        end
        table.insert(list, samples[index])
    end
    return list
end

-- Converting during the last RATE_WINDOW seconds and the bag gained pollen over them.
local function fillingWhileConverting()
    local last = recent()
    if #last < RATE_WINDOW then
        return false
    end
    local net = 0
    for _, entry in ipairs(last) do
        if not entry.converting then
            return false
        end
        net += entry.gain - entry.loss
    end
    return net > 0
end

local function perSecond(amount, seconds)
    return seconds > 0 and amount / seconds or 0
end

-- { verdict = "Balanced" | "Low conversion rate" | "Bag full" | "Measuring ...", detail = {lines} }
function Balance.status()
    -- the share of the whole window spent converting
    local convertSeconds, farmSeconds = 0, 0
    for _, entry in ipairs(samples) do
        if entry.converting then
            convertSeconds += 1
        else
            farmSeconds += 1
        end
    end
    local total = convertSeconds + farmSeconds
    local share = total > 0 and convertSeconds / total or 0
    -- the rates: only the last RATE_WINDOW seconds
    local gain, loss, honey = 0, 0, 0
    local last = recent()
    for _, entry in ipairs(last) do
        gain += entry.gain
        loss += entry.loss
        honey += entry.honey
    end
    local seconds = #last
    local detail = {
        ("Collecting: %s pollen / s (last %d s)"):format(Util.formatNumber(perSecond(gain, seconds)), RATE_WINDOW),
        ("Converting: %s pollen / s (last %d s)"):format(Util.formatNumber(perSecond(loss, seconds)), RATE_WINDOW),
        ("Honey: %s / s (last %d s)"):format(Util.formatNumber(perSecond(honey, seconds)), RATE_WINDOW),
        ("At the hive: %d%% of the last 5 min"):format(math.floor(share * 100 + 0.5)),
    }
    if total < MIN_SECONDS then
        return { verdict = "Measuring ...", detail = detail }
    end
    if fullSince and os.clock() - fullSince >= FULL_WAIT then
        return { verdict = "Bag full", detail = detail }
    end
    if fillingWhileConverting() then
        table.insert(detail, 1, "The bag gained pollen over the last 3 s while converting")
        return { verdict = "Low conversion rate", detail = detail }
    end
    if convertSeconds >= MIN_CONVERT_SECONDS and share > LOW_SHARE then
        table.insert(detail, 1, ("More than %d%% of the last 5 minutes went to converting"):format(math.floor(LOW_SHARE * 100)))
        return { verdict = "Low conversion rate", detail = detail }
    end
    return { verdict = "Balanced", detail = detail }
end

TaskManager:Loop("home.balance", SAMPLE_INTERVAL, sample)

return Balance
