--[[
    Features/Farming/FieldTrial.lua
    Which field really pays. Game/FieldScore only knows the flowers and the bees. It does not know how long
    the hive takes to turn a bag into honey, how far the hive is, or how much honey flames make in the field:
    on a red hive of 50 bees it put the Pepper Patch far above the Rose Field, and the Rose Field made 40%
    more honey (8.05M against 5.71M a second, measured in turns, 2026-12-24).

    So Field Choice hands over the fields it thinks best, and the first few are farmed in turn, three times
    each for a few minutes: one try says little, on that hive the Rose Field made 11.0M, 10.1M and 3.1M, the
    Pepper Patch 4.4M, 3.1M and 9.6M a second (a star that runs, a trip to the hive). The one that brings in
    the most honey stays, and is measured on: when it turns out worse than another one, that one is next.
    A field nobody farmed for a day is tried again, and all of them once more when the hive has changed.

        local field, try, tries = FieldTrial.choose(ranked, hive)      -- the last two while it is trying
        FieldTrial.ended()           true once after a try has ended: time to choose
        FieldTrial.rate(field)       honey a second there, or nil while that is not known
        FieldTrial.stop()            the player chooses the field

    What counts: the time Autofarm has for itself in that field, with the trips to the hive and the time
    there. Quests, badges, machines on the map and boosted fields do not. A bag that is fuller at the end than
    at the beginning counts as honey, less the time the hive needs for it. Kept for each account in
    cache/fieldtrial-<player>.json.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")
local FileSystem = require("Core/FileSystem")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local FarmState = require("Features/Farming/FarmState")
local Stats = require("Features/Home/Stats")
local Runner = require("Features/Runner")
local Boosts = require("Game/Boosts")
local Player = require("Game/Player")

local FieldTrial = {}

FieldTrial.LEAST, FieldTrial.MOST = 150, 300 -- s: a try ends with a trip to the hive after the first, at the second in any case
FieldTrial.MEMORY = 1800 -- s of farming a field is judged by

local FIELDS = 3 -- how many are tried
local TRIES = 3 -- how often each
local WORTH_A_TRY = 0.15 -- of the best score: a field below that is not
local BETTER = 1.1 -- a field has to pay this much more than the one that is farmed: no going back and forth
local AGAIN = 86400 -- s until a field nobody farmed is tried again
local NEW_BEES, NEW_LEVELS = 5, 0.1 -- a hive that has changed: bees more or less, share of all levels
local OLD_HIVE = 0.25 -- what counts of a field's time with the hive before

local state = nil -- { hive = { bees, levels, tool }, results = { [field] = { tries, seconds, honey, at } } }
local going = {} -- field -> { seconds, honey, bag }: the try that is not finished
local current = nil -- the field that is measured; nil between two tries
local farmed = nil -- the one choose() named last
local last = nil -- the look before: { at, honey, pollen, converting }
local made = { seconds = 0, honey = 0, pollen = 0 } -- in the trips to the hive so far
local over = false -- a try has ended since choose() was asked last

local function path()
    return Info.Folder .. "/cache/fieldtrial-" .. Player.get().Name .. ".json"
end

local function load()
    local ok, text = FileSystem.read(path())
    local stored = ok and Util.jsonDecode(text) or nil
    state = { results = {} }
    if type(stored) ~= "table" or type(stored.hive) ~= "table" or type(stored.results) ~= "table" then
        return
    end
    state.hive = stored.hive
    for field, entry in pairs(stored.results) do
        local result = {}
        for _, key in ipairs({ "tries", "seconds", "honey", "at" }) do
            result[key] = type(entry) == "table" and tonumber(entry[key]) or nil
        end
        if result.tries and result.seconds and result.seconds > 0 and result.honey and result.at then
            state.results[field] = result
        end
    end
end

local function changed(old, new)
    local levels = tonumber(old.levels) or 0
    return math.abs((tonumber(old.bees) or 0) - new.bees) >= NEW_BEES
        or math.abs(levels - new.levels) > math.max(levels, 1) * NEW_LEVELS or old.tool ~= new.tool
end

-- What is known of a field, or nil when it is too old.
local function known(field)
    local result = state and state.results[field]
    local age = result and os.time() - result.at
    return result and age >= 0 and age < AGAIN and result or nil
end

function FieldTrial.rate(field)
    local result = known(field)
    return result and result.tries >= TRIES and result.honey / result.seconds or nil
end

-- ranked: { { field = "Rose Field", score = 12 }, ... }, best first, only fields that can be farmed now.
-- hive: { bees = 50, levels = 750, tool = "Dark Scythe" }.
function FieldTrial.choose(ranked, hive)
    if not state then
        load()
    end
    if not state.hive or changed(state.hive, hive) then
        state.hive = hive
        for _, result in pairs(state.results) do
            result.tries = math.min(result.tries, TRIES - 1)
            result.seconds *= OLD_HIVE
            result.honey *= OLD_HIVE
        end
        going, current, farmed, last = {}, nil, nil, nil
    end
    local fields = {}
    for index, entry in ipairs(ranked) do
        if index <= FIELDS and entry.score >= ranked[1].score * WORTH_A_TRY then
            table.insert(fields, entry.field)
        end
    end
    local next, fewest, done = nil, TRIES, 0
    local best, most = nil, 0
    for _, field in ipairs(fields) do
        local result = known(field)
        local tries = math.min(result and result.tries or 0, TRIES)
        done += tries
        if tries < fewest then
            next, fewest = field, tries
        end
        local rate = (FieldTrial.rate(field) or 0) * (field == farmed and BETTER or 1)
        if rate > most then
            best, most = field, rate
        end
    end
    if #fields < 2 then
        next, best = nil, fields[1]
    elseif next and going[current] and table.find(fields, current) then
        next = current -- a try that has begun is finished first
    end
    farmed = next or best
    if farmed ~= current then
        current, last = farmed, nil
    end
    if next then
        return next, done + 1, #fields * TRIES
    end
    return best
end

function FieldTrial.ended()
    local answer = over
    over = false
    return answer
end

function FieldTrial.stop()
    current, farmed, last = nil, nil, nil
end

-- The end of a try: added to what is known of the field.
local function finish(field, try, pollen)
    -- what is left in the bag, against the beginning (it can be less): honey, but the hive needs time for it
    local left = pollen - try.bag
    local worth, slowness = 1, 0
    if made.pollen > 0 then
        worth, slowness = made.honey / made.pollen, made.seconds / made.pollen
    end
    local honey = math.max(try.honey + left * worth, 0)
    local seconds = math.max(try.seconds + left * slowness, try.seconds / 4, 1)
    going[field] = nil

    local result = known(field) or { tries = 0, seconds = 0, honey = 0 }
    local keep = math.min(FieldTrial.MEMORY / math.max(result.seconds, 1), 1)
    result.tries += 1
    result.seconds = result.seconds * keep + seconds
    result.honey = result.honey * keep + honey
    result.at = os.time()
    state.results[field] = result
    FileSystem.write(path(), Util.jsonEncode(state), false)
    if result.tries <= TRIES then
        Logger.info(("Field Choice: %s made %s honey a second in %d s"):format(field, Util.formatNumber(honey / seconds), try.seconds))
    end
end

-- Every second (started by Autofarm).
function FieldTrial.step()
    local job = Runner.current()
    local converting = job ~= nil and job.Name == "Converting"
    if not current or not (converting or job and job.Name == "Autofarm") or Runner.isPaused()
        or FarmState.override() ~= nil or Boosts.fields()[current] then
        last = nil
        return
    end
    local now, honey, pollen = os.clock(), Stats.honeyEarned(), Player.pollen()
    local try = going[current]
    if not try then
        try = { seconds = 0, honey = 0, bag = pollen }
        going[current] = try
    end
    local backFromHive = false
    if last then
        local seconds, gained = now - last.at, honey - last.honey
        try.seconds += seconds
        try.honey += gained
        if last.converting then
            made.seconds += seconds
            made.honey += gained
            made.pollen += math.max(last.pollen - pollen, 0)
            backFromHive = not converting
        end
    end
    last = { at = now, honey = honey, pollen = pollen, converting = converting }
    if try.seconds >= FieldTrial.LEAST and backFromHive or try.seconds >= FieldTrial.MOST and not converting then
        finish(current, try, pollen)
        current, last, over = nil, nil, true -- the next look of Field Choice says how it goes on
    end
end

return FieldTrial
