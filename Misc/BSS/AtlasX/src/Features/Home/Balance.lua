--[[
    Features/Home/Balance.lua
    Home > Balance: are the hive's bees converting as fast as you collect?

    Once a second the bag (pollen) and the honey count are sampled for the last
    WINDOW seconds, split by whether Atlas X was converting (Convert.isConverting):
      collecting   pollen gained per minute while not converting
      converting   pollen lost per minute while converting
      at the hive  the share of the window spent converting
      honey        honey gained per minute

    The verdict:
      Balanced              the bag empties quickly enough: little of the time is spent at the hive
      Low conversion rate   the bag keeps filling while converting (more pollen comes in than the
                            hive converts) or more than LOW_SHARE of the time goes to converting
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
local MIN_SECONDS = 30 -- samples needed before a verdict
local MIN_CONVERT_SECONDS = 15 -- converting time needed before the share counts
local LOW_SHARE = 0.4 -- more than this share of the time at the hive is too much
local FILLING_SECONDS = 8 -- the bag rising for this long while converting is "filling up"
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

-- The bag has been rising for FILLING_SECONDS in a row while converting.
local function fillingWhileConverting()
    local count, rising = 0, 0
    for index = #samples, 1, -1 do
        local entry = samples[index]
        if not entry.converting then
            break
        end
        count += 1
        rising += entry.gain - entry.loss
        if count >= FILLING_SECONDS then
            return rising > 0
        end
    end
    return false
end

local function perMinute(amount, seconds)
    return seconds > 0 and amount / seconds * 60 or 0
end

-- { verdict = "Balanced" | "Low conversion rate" | "Bag full" | "Measuring ...", detail = {lines} }
function Balance.status()
    local convertSeconds, farmSeconds, gain, loss, honey = 0, 0, 0, 0, 0
    for _, entry in ipairs(samples) do
        honey += entry.honey
        if entry.converting then
            convertSeconds += 1
            loss += entry.loss
        else
            farmSeconds += 1
            gain += entry.gain
        end
    end
    local total = convertSeconds + farmSeconds
    local collectRate = perMinute(gain, farmSeconds)
    local convertRate = perMinute(loss, convertSeconds)
    local share = total > 0 and convertSeconds / total or 0
    local detail = {
        ("Collecting: %s pollen / min"):format(Util.formatNumber(collectRate)),
        convertSeconds >= MIN_CONVERT_SECONDS and ("Converting: %s pollen / min"):format(Util.formatNumber(convertRate)) or "Converting: not enough data yet",
        ("At the hive: %d%% of the time"):format(math.floor(share * 100 + 0.5)),
        ("Honey: %s / min"):format(Util.formatNumber(perMinute(honey, total))),
    }
    if total < MIN_SECONDS then
        return { verdict = "Measuring ...", detail = detail }
    end
    if fullSince and os.clock() - fullSince >= FULL_WAIT then
        return { verdict = "Bag full", detail = detail }
    end
    if fillingWhileConverting() then
        table.insert(detail, 1, "The bag is still filling while converting")
        return { verdict = "Low conversion rate", detail = detail }
    end
    if convertSeconds >= MIN_CONVERT_SECONDS and share > LOW_SHARE then
        table.insert(detail, 1, ("More than %d%% of the time goes to converting"):format(math.floor(LOW_SHARE * 100)))
        return { verdict = "Low conversion rate", detail = detail }
    end
    return { verdict = "Balanced", detail = detail }
end

TaskManager:Loop("home.balance", SAMPLE_INTERVAL, sample)

return Balance
