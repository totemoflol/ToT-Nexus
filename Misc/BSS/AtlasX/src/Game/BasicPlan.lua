--[[
    Game/BasicPlan.lua
    What to do next about Basic Bees. Plain data in, one action out.

      * A plain (not gifted) Basic Bee gets a Royal Jelly. Royal Jelly never
        gives a Basic Bee, so one is enough to make it a better bee.
      * One Gifted Basic Bee, when asked for: on one cell, a Basic egg while it
        holds another bee and a Royal Jelly while it holds a plain Basic Bee,
        until the Basic Bee that comes out is gifted. The game does not take a
        Basic egg on a Basic Bee, so the two alternate (the recovered Atlas
        worker does the same).

    Gifted bees and Legendary, Mythic or unknown (event) bees are never touched.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua); this module needs none

local BasicPlan = {}

-- Rarities whose bee may be given up for the Gifted Basic roll.
local SPARE = { Common = 1, Rare = 2, Epic = 3 }

local function emptyType(beeType)
    return beeType == nil or beeType == "" or beeType == "Empty" or beeType == "None"
end

local function usable(cell)
    return not cell.locked and not emptyType(cell.type)
end

local function plainBasic(cell)
    return usable(cell) and cell.type == "BasicBee" and not cell.gifted
end

function BasicPlan.hasGiftedBasic(cells)
    for _, cell in ipairs(cells) do
        if usable(cell) and cell.type == "BasicBee" and cell.gifted then
            return true
        end
    end
    return false
end

local function spare(cell, rarityOf)
    return usable(cell) and not cell.gifted and SPARE[rarityOf(cell.type) or ""] ~= nil
end

-- The bee to give up: the lowest rarity, and of those the kind there is most of.
local function cheapest(cells, rarityOf)
    local count = {}
    for _, cell in ipairs(cells) do
        if usable(cell) then
            count[cell.type] = (count[cell.type] or 0) + 1
        end
    end
    local best, bestRank
    for _, cell in ipairs(cells) do
        if spare(cell, rarityOf) then
            local rank = SPARE[rarityOf(cell.type)] * 100 - count[cell.type]
            if not bestRank or rank < bestRank then
                best, bestRank = cell, rank
            end
        end
    end
    return best
end

--[[
    BasicPlan.next(cells, options)
      cells            { { x, y, type, gifted, locked }, ... }
      options.replace  give plain Basic Bees a Royal Jelly
      options.gifted   roll for a Gifted Basic Bee (the caller says when)
      options.rarityOf function(beeType) -> "Common" | "Rare" | ... | nil
      options.rollCell { x, y } of the cell the roll used last
    Returns { kind = "jelly" | "egg", x, y, rolling } or nil (nothing to do).
]]
function BasicPlan.next(cells, options)
    local rolling = options.gifted == true and not BasicPlan.hasGiftedBasic(cells)
    if rolling or options.replace then
        for _, cell in ipairs(cells) do
            if plainBasic(cell) then
                return { kind = "jelly", x = cell.x, y = cell.y, rolling = rolling }
            end
        end
    end
    if not rolling then
        return nil
    end
    local target
    local last = options.rollCell
    if last then
        for _, cell in ipairs(cells) do
            if cell.x == last.x and cell.y == last.y and spare(cell, options.rarityOf) then
                target = cell
                break
            end
        end
    end
    target = target or cheapest(cells, options.rarityOf)
    if not target then
        return nil
    end
    return { kind = "egg", x = target.x, y = target.y, rolling = true }
end

return BasicPlan
