--[[
    Game/HivePlan.lua
    The hive plan of ToT Hub's Hive tab: what the hive should look like, how the hive compares to it,
    what to do next to make it so, and the text a plan is exported and imported as. No Roblox calls:
    it works on plain tables, so it can be checked offline.

    A hive is 5 columns (x 1-5) by 10 rows (y 1-10) of cells. A cell, as Game/Hive.cells() gives it:
        { x, y, type, locked, gifted }       type "" / "Empty" / "None" = no bee

    Two kinds of plan (hive.planmode):
        Cell Pattern      a bee type for chosen cells:  { ["3,4"] = "PreciseBee" }
        Bee Counts        how many of each bee type, anywhere:  { PreciseBee = 13 }
    Both are kept at the same time, so switching the mode loses nothing.

    A cell pattern is followed cell by cell only when "Follow Exact Positions" (hive.strict, passed as
    `strict`) is on. Otherwise it only has to come out right in NUMBERS inside the pattern's own cells:
    a pattern of Precise, Precise, Precise, Tadpole is met by a Tadpole in any one of those four cells
    and Precise in the other three. Cells the pattern does not mention are left alone.

    HivePlan.evaluate  colours every cell:  match (green), missing (red), locked (grey), surplus or
                       free (no colour). A cell is "missing" when it has no bee yet, or when it has
                       a bee the plan does not need there (strict: not the planned bee).
    HivePlan.nextAction  the one thing to do next: hatch a Basic egg into an empty cell, use Royal
                       Jelly on a cell, nothing (done) or why it cannot go on (blocked).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua); this module needs no other module

local HivePlan = {}

HivePlan.COLUMNS = 5
HivePlan.ROWS = 10
HivePlan.MODE_PATTERN = "Cell Pattern"
HivePlan.MODE_EXACT = HivePlan.MODE_PATTERN -- the earlier name of the same mode
HivePlan.MODE_COUNTS = "Bee Counts"
HivePlan.MAX_COUNT = 50
HivePlan.VERSION = 1

local RANKS = { Common = 1, Rare = 2, Epic = 3, Legendary = 4, Mythic = 5 }
HivePlan.UNKNOWN_RANK = 5 -- a bee the lists do not know (an event bee) is treated as precious

-- "Protect Bees From": the lowest rarity that is never replaced; "Nothing" protects no rarity.
HivePlan.PROTECT_OPTIONS = { "Nothing", "Epic", "Legendary", "Mythic" }
local PROTECT_RANK = { Nothing = 6, Epic = 3, Legendary = 4, Mythic = 5 }

function HivePlan.protectRank(name)
    return PROTECT_RANK[name] or PROTECT_RANK.Epic
end

function HivePlan.key(x, y)
    return tostring(x) .. "," .. tostring(y)
end

-- "3,4" -> 3, 4 (nil when it is not a cell of the hive).
function HivePlan.parseKey(key)
    local sx, sy = string.match(tostring(key), "^(%d+),(%d+)$")
    local x, y = tonumber(sx), tonumber(sy)
    if x and y and x >= 1 and x <= HivePlan.COLUMNS and y >= 1 and y <= HivePlan.ROWS then
        return x, y
    end
    return nil
end

function HivePlan.isEmptyType(cellType)
    return cellType == nil or cellType == "" or cellType == "Empty" or cellType == "None"
end

-- Bee types are CellType values such as "PreciseBee".
function HivePlan.validBeeName(name)
    return type(name) == "string" and #name >= 3 and #name <= 32 and string.match(name, "^%a[%w]*$") ~= nil
end

-- 1 (Common) .. 5 (Mythic); `rarityOf(type)` answers the rarity name or nil.
function HivePlan.rank(beeType, rarityOf)
    local rarity = rarityOf and rarityOf(beeType)
    return rarity and RANKS[rarity] or HivePlan.UNKNOWN_RANK
end

local function copyCells(list)
    local byKey = {}
    for _, cell in ipairs(list) do
        if cell.x and cell.y then
            byKey[HivePlan.key(cell.x, cell.y)] = cell
        end
    end
    return byKey
end

local function sortedPositions()
    local keys = {}
    for y = 1, HivePlan.ROWS do
        for x = 1, HivePlan.COLUMNS do
            table.insert(keys, { x = x, y = y, key = HivePlan.key(x, y) })
        end
    end
    return keys
end

-- A cell pattern that need not be followed cell by cell: the bees the pattern asks for are counted,
-- and the pattern's own cells may hold them in any order. Fills `result` (see evaluate).
local function evaluateFlexible(byKey, positions, planCells, result)
    local remaining = {}
    for key, beeType in pairs(planCells) do
        if byKey[key] ~= nil or HivePlan.parseKey(key) then
            result.wanted[beeType] = (result.wanted[beeType] or 0) + 1
            remaining[beeType] = (remaining[beeType] or 0) + 1
            result.wantedTotal += 1
        end
    end
    -- 1st pass: a cell that holds exactly the bee planned for it
    for _, position in ipairs(positions) do
        local want = planCells[position.key]
        local cell = byKey[position.key]
        if want then
            if not cell or cell.locked then
                result.status[position.key] = "locked"
            elseif cell.type == want then
                result.status[position.key] = "match"
                remaining[want] -= 1
                result.matchedTotal += 1
            end
        end
    end
    -- 2nd pass: the other cells of the pattern take any bee that is still needed
    for _, position in ipairs(positions) do
        local want = planCells[position.key]
        local cell = byKey[position.key]
        if want and result.status[position.key] == nil then
            if HivePlan.isEmptyType(cell.type) then
                result.status[position.key] = "missing"
            elseif (remaining[cell.type] or 0) > 0 then
                result.status[position.key] = "match"
                remaining[cell.type] -= 1
                result.matchedTotal += 1
            else
                result.status[position.key] = "missing"
            end
        end
    end
    -- cells outside the pattern
    for _, position in ipairs(positions) do
        if result.status[position.key] == nil then
            local cell = byKey[position.key]
            if not cell or cell.locked then
                result.status[position.key] = "locked"
            elseif HivePlan.isEmptyType(cell.type) then
                result.status[position.key] = "missing"
            else
                result.status[position.key] = "free"
            end
        end
    end
    for beeType, amount in pairs(remaining) do
        if amount > 0 then
            result.missing[beeType] = amount
        end
    end
end

--[[
    How the hive compares with the plan.
        cells        the hive's cells
        mode         HivePlan.MODE_PATTERN or HivePlan.MODE_COUNTS
        planCells    { ["x,y"] = beeType }
        planCounts   { [beeType] = number }
        strict       true: a pattern is followed cell by cell; otherwise only in numbers
    Returns {
        status   = { ["x,y"] = "match" | "missing" | "locked" | "surplus" | "free" },
        owned    = { [beeType] = number }      bees in unlocked cells
        wanted   = { [beeType] = number }      what the plan asks for
        missing  = { [beeType] = number }      what is still lacking
        wantedTotal, matchedTotal, empty, unlocked, bees
    }
]]
function HivePlan.evaluate(cells, mode, planCells, planCounts, strict)
    planCells = planCells or {}
    planCounts = planCounts or {}
    local byKey = copyCells(cells)
    local result = {
        status = {},
        owned = {},
        wanted = {},
        missing = {},
        wantedTotal = 0,
        matchedTotal = 0,
        empty = 0,
        unlocked = 0,
        bees = 0,
    }
    local positions = sortedPositions()

    -- what the hive holds
    for _, position in ipairs(positions) do
        local cell = byKey[position.key]
        if cell and not cell.locked then
            result.unlocked += 1
            if HivePlan.isEmptyType(cell.type) then
                result.empty += 1
            else
                result.bees += 1
                result.owned[cell.type] = (result.owned[cell.type] or 0) + 1
            end
        end
    end

    if mode ~= HivePlan.MODE_COUNTS and strict ~= true then
        evaluateFlexible(byKey, positions, planCells, result)
    elseif mode ~= HivePlan.MODE_COUNTS then
        for _, position in ipairs(positions) do
            local want = planCells[position.key]
            local cell = byKey[position.key]
            local status
            if want then
                result.wanted[want] = (result.wanted[want] or 0) + 1
                result.wantedTotal += 1
            end
            if not cell or cell.locked then
                status = "locked"
                if want then
                    result.missing[want] = (result.missing[want] or 0) + 1
                end
            elseif HivePlan.isEmptyType(cell.type) then
                status = "missing"
                if want then
                    result.missing[want] = (result.missing[want] or 0) + 1
                end
            elseif want and cell.type ~= want then
                status = "missing"
                result.missing[want] = (result.missing[want] or 0) + 1
            elseif want then
                status = "match"
                result.matchedTotal += 1
            else
                status = "free"
            end
            result.status[position.key] = status
        end
    else
        for beeType, amount in pairs(planCounts) do
            if amount > 0 then
                result.wanted[beeType] = amount
                result.wantedTotal += amount
            end
        end
        local used = {}
        for _, position in ipairs(positions) do
            local cell = byKey[position.key]
            local status
            if not cell or cell.locked then
                status = "locked"
            elseif HivePlan.isEmptyType(cell.type) then
                status = "missing"
            else
                local want = result.wanted[cell.type]
                if want then
                    used[cell.type] = (used[cell.type] or 0) + 1
                    if used[cell.type] <= want then
                        status = "match"
                        result.matchedTotal += 1
                    else
                        status = "surplus"
                    end
                else
                    status = "free"
                end
            end
            result.status[position.key] = status
        end
        for beeType, want in pairs(result.wanted) do
            local lacking = want - math.min(want, result.owned[beeType] or 0)
            if lacking > 0 then
                result.missing[beeType] = lacking
            end
        end
    end
    return result
end

-- "PreciseBee x2, BuoyantBee x1" (largest first), or "" when nothing is missing.
function HivePlan.describeMissing(missing, limit)
    local list = {}
    for beeType, amount in pairs(missing) do
        table.insert(list, { type = beeType, amount = amount })
    end
    table.sort(list, function(a, b)
        if a.amount ~= b.amount then
            return a.amount > b.amount
        end
        return a.type < b.type
    end)
    local parts = {}
    for index, entry in ipairs(list) do
        if limit and index > limit then
            table.insert(parts, ("+%d more"):format(#list - limit))
            break
        end
        table.insert(parts, ("%s x%d"):format(entry.type, entry.amount))
    end
    return table.concat(parts, ", ")
end

--[[
    The next step towards the plan. ctx:
        rank          function(beeType) -> 1..5 (HivePlan.rank with the game's rarities)
        protectRank   bees of this rank or higher are never replaced (HivePlan.protectRank)
        protectGifted true (default): a gifted bee is never replaced
        strict        true: a cell pattern is followed cell by cell; otherwise only in numbers
    Returns one of
        { kind = "done" }
        { kind = "hatch", x, y }                  a Basic egg into this empty cell
        { kind = "roll", x, y, accept = { [beeType] = true } }   Royal Jelly on this cell until it
                                                  holds one of the accepted bees
        { kind = "blocked", reason = text }
]]
function HivePlan.nextAction(cells, mode, planCells, planCounts, ctx)
    planCells = planCells or {}
    planCounts = planCounts or {}
    local byKey = copyCells(cells)
    local evaluation = HivePlan.evaluate(cells, mode, planCells, planCounts, ctx.strict)
    local protectRank = ctx.protectRank or PROTECT_RANK.Epic
    local protectGifted = ctx.protectGifted ~= false

    local function protected(cell)
        if protectGifted and cell.gifted then
            return true
        end
        return ctx.rank(cell.type) >= protectRank
    end

    local canHatch = ctx.canHatch ~= false
    local positions = sortedPositions()
    local blockedReason = nil
    local lockedPlanned = 0

    -- A cell pattern in numbers: hatch the empty cells of the pattern, then roll its wrong bees (the
    -- weakest first) until the bees the pattern needs are all there, wherever in the pattern they sit.
    if mode ~= HivePlan.MODE_COUNTS and ctx.strict ~= true then
        if next(evaluation.missing) == nil then
            return { kind = "done" }
        end
        local accept = {}
        for beeType in pairs(evaluation.missing) do
            accept[beeType] = true
        end
        for _, position in ipairs(positions) do
            local cell = byKey[position.key]
            if canHatch and planCells[position.key] and cell and not cell.locked and HivePlan.isEmptyType(cell.type) then
                return { kind = "hatch", x = position.x, y = position.y }
            end
        end
        local candidates = {}
        for _, position in ipairs(positions) do
            local cell = byKey[position.key]
            if planCells[position.key] and cell and HivePlan.isEmptyType(cell.type) then
                blockedReason = blockedReason or "an empty cell needs an egg"
            elseif planCells[position.key] and cell and evaluation.status[position.key] == "missing" then
                if protected(cell) then
                    blockedReason = blockedReason
                        or ("cell %s holds %s%s, which is protected"):format(position.key, cell.type, cell.gifted and " (gifted)" or "")
                else
                    table.insert(candidates, { x = position.x, y = position.y, rank = ctx.rank(cell.type) })
                end
            elseif planCells[position.key] and (not cell or cell.locked) then
                lockedPlanned += 1
            end
        end
        table.sort(candidates, function(a, b)
            if a.rank ~= b.rank then
                return a.rank < b.rank
            end
            if a.y ~= b.y then
                return a.y < b.y
            end
            return a.x < b.x
        end)
        if candidates[1] then
            return { kind = "roll", x = candidates[1].x, y = candidates[1].y, accept = accept }
        end
        if blockedReason then
            return { kind = "blocked", reason = blockedReason }
        end
        if lockedPlanned > 0 then
            return {
                kind = "blocked",
                reason = ("%d planned cell(s) are still locked (buy more hive slots)"):format(lockedPlanned),
            }
        end
        return { kind = "blocked", reason = "the pattern cannot be completed" }
    end

    if mode ~= HivePlan.MODE_COUNTS then
        -- every empty planned cell is hatched before any Royal Jelly is used (an egg is the cheap step)
        local firstRoll = nil
        for _, position in ipairs(positions) do
            local want = planCells[position.key]
            local cell = byKey[position.key]
            if want then
                if not cell or cell.locked then
                    lockedPlanned += 1
                elseif HivePlan.isEmptyType(cell.type) then
                    return { kind = "hatch", x = position.x, y = position.y }
                elseif cell.type ~= want then
                    if protected(cell) then
                        blockedReason = blockedReason
                            or ("cell %s holds %s%s, which is protected"):format(position.key, cell.type, cell.gifted and " (gifted)" or "")
                    elseif not firstRoll then
                        firstRoll = { kind = "roll", x = position.x, y = position.y, accept = { [want] = true } }
                    end
                end
            end
        end
        if firstRoll then
            return firstRoll
        end
    else
        local deficits, deficit = {}, 0
        for beeType, amount in pairs(evaluation.missing) do
            deficits[beeType] = true
            deficit += amount
        end
        if deficit == 0 then
            return { kind = "done" }
        end
        for _, position in ipairs(positions) do
            local cell = byKey[position.key]
            if canHatch and cell and not cell.locked and HivePlan.isEmptyType(cell.type) then
                return { kind = "hatch", x = position.x, y = position.y }
            end
        end
        -- the weakest bees that the plan does not need are replaced first
        local candidates = {}
        for _, position in ipairs(positions) do
            local status = evaluation.status[position.key]
            local cell = byKey[position.key]
            if cell and (status == "free" or status == "surplus") then
                if protected(cell) then
                    blockedReason = blockedReason
                        or ("cell %s holds %s%s, which is protected"):format(position.key, cell.type, cell.gifted and " (gifted)" or "")
                else
                    table.insert(candidates, { x = position.x, y = position.y, rank = ctx.rank(cell.type) })
                end
            end
        end
        table.sort(candidates, function(a, b)
            if a.rank ~= b.rank then
                return a.rank < b.rank
            end
            if a.y ~= b.y then
                return a.y < b.y
            end
            return a.x < b.x
        end)
        if candidates[1] then
            return { kind = "roll", x = candidates[1].x, y = candidates[1].y, accept = deficits }
        end
        return {
            kind = "blocked",
            reason = blockedReason or "no bee is left that can be replaced (the rest match the plan)",
        }
    end

    if blockedReason then
        return { kind = "blocked", reason = blockedReason }
    end
    if lockedPlanned > 0 then
        return {
            kind = "blocked",
            reason = ("%d planned cell(s) are still locked (buy more hive slots)"):format(lockedPlanned),
        }
    end
    return { kind = "done" }
end

-- The current hive as a plan: the bee of every unlocked cell and the count of each bee.
function HivePlan.snapshot(cells)
    local planCells, planCounts = {}, {}
    for _, cell in ipairs(cells) do
        if not cell.locked and not HivePlan.isEmptyType(cell.type) and cell.x and cell.y then
            planCells[HivePlan.key(cell.x, cell.y)] = cell.type
            planCounts[cell.type] = (planCounts[cell.type] or 0) + 1
        end
    end
    return planCells, planCounts
end

--[[
    The text form of a plan (the caller JSON-encodes it):
        { v = 1, mode = "exact" | "counts", strict = false, cells = { ["3,4"] = "PreciseBee" }, counts = { PreciseBee = 13 } }
    ("exact" is the Cell Pattern mode; `strict` is Follow Exact Positions.)
]]
function HivePlan.toData(mode, planCells, planCounts, strict)
    local cells, counts = {}, {}
    for key, beeType in pairs(planCells or {}) do
        cells[key] = beeType
    end
    for beeType, amount in pairs(planCounts or {}) do
        counts[beeType] = amount
    end
    return {
        v = HivePlan.VERSION,
        mode = mode == HivePlan.MODE_COUNTS and "counts" or "exact",
        strict = strict == true,
        cells = cells,
        counts = counts,
    }
end

--[[
    Reads what toData wrote (after JSON-decoding), checking every entry.
    Returns mode, cells, counts, notes, strict  - or nil, errorText.
    Entries that are not valid (a cell outside the hive, an odd bee name, a count outside 0-50) are
    left out; `notes` says how many.
]]
function HivePlan.fromData(data)
    if type(data) ~= "table" then
        return nil, "not a hive plan"
    end
    if data.v ~= nil and data.v ~= HivePlan.VERSION then
        return nil, "this plan is from a newer version"
    end
    local cells, counts, skipped = {}, {}, 0
    if type(data.cells) == "table" then
        for key, beeType in pairs(data.cells) do
            local x, y = HivePlan.parseKey(key)
            if x and HivePlan.validBeeName(beeType) then
                cells[HivePlan.key(x, y)] = beeType
            else
                skipped += 1
            end
        end
    end
    if type(data.counts) == "table" then
        for beeType, amount in pairs(data.counts) do
            local number = tonumber(amount)
            if HivePlan.validBeeName(beeType) and number and number >= 0 and number <= HivePlan.MAX_COUNT then
                number = math.floor(number)
                if number > 0 then
                    counts[beeType] = number
                end
            else
                skipped += 1
            end
        end
    end
    if next(cells) == nil and next(counts) == nil then
        return nil, "the plan has no cells and no counts"
    end
    local mode = data.mode == "counts" and HivePlan.MODE_COUNTS or HivePlan.MODE_PATTERN
    local notes = skipped > 0 and ("%d invalid entr%s skipped"):format(skipped, skipped == 1 and "y" or "ies") or nil
    return mode, cells, counts, notes, data.strict == true
end

-- How many of each bee a cell plan asks for.
function HivePlan.counts(planCells)
    local counts = {}
    for _, beeType in pairs(planCells or {}) do
        counts[beeType] = (counts[beeType] or 0) + 1
    end
    return counts
end

-- A "how many of each" plan (a comp) laid out into cells: bees you already have stay where they are,
-- the others fill the hive from the bottom row up: empty slots first, then slots of bees the plan does
-- not ask for, then slots that are still locked.
function HivePlan.layout(counts, cells)
    local byKey = copyCells(cells or {})
    local positions = sortedPositions() -- y 1 (the bottom row) first
    local remaining, plan = {}, {}
    for beeType, amount in pairs(counts or {}) do
        remaining[beeType] = amount
    end
    for _, position in ipairs(positions) do
        local cell = byKey[position.key]
        if cell and not cell.locked and (remaining[cell.type] or 0) > 0 then
            plan[position.key] = cell.type
            remaining[cell.type] -= 1
        end
    end
    local types, queue = {}, {}
    for beeType in pairs(remaining) do
        table.insert(types, beeType)
    end
    table.sort(types)
    for _, beeType in ipairs(types) do
        for _ = 1, remaining[beeType] do
            table.insert(queue, beeType)
        end
    end
    local function group(cell)
        if not cell or cell.locked then
            return 3
        end
        return HivePlan.isEmptyType(cell.type) and 1 or 2
    end
    local index = 1
    for wanted = 1, 3 do
        for _, position in ipairs(positions) do
            if queue[index] and not plan[position.key] and group(byKey[position.key]) == wanted then
                plan[position.key] = queue[index]
                index += 1
            end
        end
    end
    return plan
end

--[[
    How the grid shows one cell. Returns state, beeType (the bee to name, nil for none):
        "done"      as planned
        "changed"   the player's own change (`edited`), not in the hive yet: names the planned bee
        "missing"   an empty cell, or a planned bee (loaded plan) that is not there yet
        "locked"    the slot is not unlocked (a planned bee is still named)
        "bee"       a bee the plan does not mention
]]
function HivePlan.cellView(cell, status, planned, edited)
    local locked = not cell or cell.locked == true
    local current = (not locked and not HivePlan.isEmptyType(cell.type)) and cell.type or nil
    if planned then
        if not locked and status == "match" then
            return "done", current
        end
        if edited then
            return "changed", planned
        end
        return locked and "locked" or "missing", planned
    end
    if locked then
        return "locked", nil
    end
    if current then
        return "bee", current
    end
    return "missing", nil
end

--[[
    The Hive Designer's colours (UI/HiveDesigner; owner, 2026-12-26: red for a slot that is not unlocked, blue for
    a bee planned on one, "pending"). From a state of cellView, its bee and whether the slot is unlocked (cellView calls a
    change of the player's own "changed", also on a slot that is not unlocked):
        "done"      planned and there
        "build"     planned, not there yet
        "pending"   planned on a slot that is not unlocked: Auto Build builds it as soon as the slot is
        "locked"    not unlocked, nothing planned
        "bee"       a bee the plan does not mention
        "empty"     an empty cell, nothing planned
]]
function HivePlan.look(state, beeType, locked)
    if locked then
        return beeType and "pending" or "locked"
    elseif state == "done" then
        return "done"
    elseif state == "changed" or (state == "missing" and beeType) then
        return "build"
    elseif state == "locked" then
        return beeType and "pending" or "locked"
    elseif state == "bee" then
        return "bee"
    end
    return "empty"
end

-- Short label for a cell: "PreciseBee" -> "Precis".
function HivePlan.shortName(beeType, length)
    if HivePlan.isEmptyType(beeType) then
        return ""
    end
    local name = string.gsub(tostring(beeType), "Bee$", "")
    return string.sub(name, 1, length or 6)
end

return HivePlan
