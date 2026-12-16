--[[
    Features/Home/Balance.lua
    Home > Balance: are the hive's bees converting as fast as you collect?

    Once a second the bag (pollen) and the honey count are sampled and kept for the
    last WINDOW seconds. Two rates are measured, each over the last RATE_WINDOW (3)
    seconds, so a sudden burst (a token, a coconut, a Precise shot) shows at once
    instead of being averaged away:
      collecting   pollen gained per second while farming in the field
      converting   pollen lost per second while the bag is being converted
                   (the hive's conversion speed; honey made per second is read beside it)
    Collecting only moves while you farm and converting only while you are at the hive, so each
    keeps its LAST measured value (up to HOLD seconds) while the other phase runs. Both are on
    screen at all times and the verdict compares them: pollen coming in faster than the hive
    converts it is too much.

    The verdict:
      Balanced              the hive converts at least as fast as the field fills the bag
      Low conversion rate   collecting is faster than converting, or the bag gained pollen over
                            the last 3 seconds while converting
      Bag full              the bag is full and nothing is converting (waiting, or another job)
    The share of the last 5 minutes spent at the hive is shown as extra information (with
    collecting c and converting v the share of one cycle at the hive is c / (c + v)).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Player = require("Game/Player")
local Util = require("Core/Util")
local TaskManager = require("Core/TaskManager")
local Convert = require("Features/Farming/Convert")
local Runner = require("Features/Runner")

local Balance = {}

local WINDOW = 300 -- seconds looked at
local SAMPLE_INTERVAL = 1
local RATE_WINDOW = 3 -- seconds the rates are calculated over
local HOLD = 1800 -- seconds a rate is kept while its phase is not running
local MIN_SECONDS = 5 -- samples needed before a verdict
local FULL_PERCENT = 99
local FULL_WAIT = 20 -- seconds of a full bag without converting before "Bag full"

local samples = {} -- { at, gain, loss, converting, honey, percent, left, farming }
local lastPollen, lastHoney = nil, nil
local fullSince = nil
local collectRate = nil -- { rate, at }: pollen per second gained while farming
local convertRate = nil -- { rate, honey, at }: pollen per second converted, honey per second made

-- True while Autofarm is working in the field (not walking there, not converting).
local function farmingNow()
    local job = Runner.current()
    if not (job and job.Name == "Autofarm") then
        return false
    end
    local status = Runner.status()
    return status:find("^Farming") ~= nil or status:find("^Precise Convert") ~= nil
end

-- The newest `count` samples that match, newest first; none older than maxAge seconds, so a
-- pause (Stop Everything, a stalled client) does not stretch them.
local function newest(match, count, maxAge)
    local list = {}
    local from = os.clock() - maxAge
    for index = #samples, 1, -1 do
        local entry = samples[index]
        if #list >= count or entry.at < from then
            break
        end
        if match(entry) then
            table.insert(list, entry)
        end
    end
    return list
end

local function isFarming(entry)
    return entry.farming and not entry.converting and entry.percent < FULL_PERCENT
end

-- A second of real conversion: pollen went down and the bag is not empty yet (the second in
-- which it empties is only partly converting).
local function isConverting(entry)
    return entry.loss > 0 and entry.left > 0
end

local function updateRates(now)
    local farm = newest(isFarming, RATE_WINDOW, RATE_WINDOW * 2)
    if #farm >= RATE_WINDOW then
        local gain = 0
        for _, entry in ipairs(farm) do
            gain += entry.gain
        end
        collectRate = { rate = gain / #farm, at = now }
    end
    local convert = newest(isConverting, RATE_WINDOW, RATE_WINDOW * 2)
    if #convert > 0 then
        local loss, honey = 0, 0
        for _, entry in ipairs(convert) do
            loss += entry.loss
            honey += entry.honey
        end
        convertRate = { rate = loss / #convert, honey = honey / #convert, at = now }
    end
end

local function sample()
    local now = os.clock()
    local pollen, honey = Player.pollen(), Player.honey()
    if type(pollen) ~= "number" or type(honey) ~= "number" then
        return
    end
    local converting = Convert.isConverting() == true
    local percent = Player.pollenPercent()
    if lastPollen ~= nil then
        local change = pollen - lastPollen
        table.insert(samples, {
            at = now,
            gain = change > 0 and change or 0,
            loss = change < 0 and -change or 0,
            converting = converting,
            honey = (lastHoney and honey > lastHoney) and (honey - lastHoney) or 0,
            percent = percent,
            left = pollen,
            farming = farmingNow(),
        })
        while samples[1] and now - samples[1].at > WINDOW do
            table.remove(samples, 1)
        end
        updateRates(now)
    end
    lastPollen, lastHoney = pollen, honey
    if percent >= FULL_PERCENT and not converting then
        fullSince = fullSince or now
    else
        fullSince = nil
    end
end
Balance.sample = sample

function Balance.reset()
    table.clear(samples)
    lastPollen, lastHoney, fullSince = nil, nil, nil
    collectRate, convertRate = nil, nil
end

-- Converting during the last RATE_WINDOW seconds and the bag gained pollen over them.
local function fillingWhileConverting()
    local last = newest(function()
        return true
    end, RATE_WINDOW, RATE_WINDOW * 2)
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

-- The held rate when it is not older than HOLD seconds.
local function fresh(rate)
    if rate and os.clock() - rate.at <= HOLD then
        return rate
    end
    return nil
end

-- { verdict = "Balanced" | "Low conversion rate" | "Bag full" | "Measuring ...", detail = {lines} }
function Balance.status()
    -- the share of the whole window spent converting
    local convertSeconds = 0
    for _, entry in ipairs(samples) do
        if entry.converting then
            convertSeconds += 1
        end
    end
    local total = #samples
    local share = total > 0 and convertSeconds / total or 0
    local collect, convert = fresh(collectRate), fresh(convertRate)
    local detail = {
        collect and ("Collecting: %s pollen / s (last %d s in the field)"):format(Util.formatNumber(collect.rate), RATE_WINDOW)
            or "Collecting: measuring ... (needs a few seconds in the field)",
        convert and ("Converting: %s pollen / s (last %d s at the hive)"):format(Util.formatNumber(convert.rate), RATE_WINDOW)
            or "Converting: measuring ... (needs one conversion)",
        convert and ("Honey: %s / s while converting"):format(Util.formatNumber(convert.honey))
            or "Honey: measuring ...",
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
    if collect and convert then
        if collect.rate > convert.rate then
            table.insert(
                detail,
                1,
                ("Pollen comes in faster than the hive converts it (%s vs %s per second)"):format(
                    Util.formatNumber(collect.rate),
                    Util.formatNumber(convert.rate)
                )
            )
            return { verdict = "Low conversion rate", detail = detail }
        end
        return { verdict = "Balanced", detail = detail }
    end
    return { verdict = "Measuring ...", detail = detail }
end

TaskManager:Loop("home.balance", SAMPLE_INTERVAL, sample)

return Balance
