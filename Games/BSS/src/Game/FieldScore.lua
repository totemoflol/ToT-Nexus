--[[
    Game/FieldScore.lua
    How much pollen each field would give THIS hive, compared with the other fields: a number without
    a unit. Read from the game:
        workspace.FlowerZones.<field>   Red / White / Blue: share of its flowers; Small / Medium /
                                        Large / Huge: their sizes; GeneralMultiplier
        BeeTypes                        a bee's GatherAmount, GatherTime and <Colour>GatherBonus (2 on
                                        flowers of its own colour)
        stats.Honeycomb                 the bees with level (+5% a level) and gifted (+50%)
        Collectors                      the collector's Powers per colour, its patches and Cooldown
        stats.Modifiers.PollenBonus     lasting bonuses; those with a Dur (boosts, tokens) are left out,
                                        or the field would change with every token
    Ours: SIZES, SPREAD and TOGETHER, fitted to seven fields measured on one account (28 bees, a third
    blue, 2026-12-23): the best one comes out first and the weak ones last. TOGETHER is what a hive of
    one colour gains beyond its bees' bonuses (their abilities take that colour): with it a hive goes
    from the mixed Mountain Top to the field of its colour at about 60% bees of that colour. A guess.
]]

local FieldScore = {}

local COLORS = { "Red", "White", "Blue" }
local SIZES = { Small = 1, Medium = 2, Large = 3, Huge = 4 }
local SPREAD = 0.35 -- the power GeneralMultiplier counts with
local MOST = 4 -- GeneralMultiplier above it counts as this: the seven fields have 1 to 4, and the 50 of the Pepper Patch
-- did not make it better than the Rose Field with 3 (2026-12-24, Features/Farming/FieldTrial.lua)
local TOGETHER = 2
local LEVEL, GIFTED = 0.05, 0.5
local PATCHES = 10 -- of a collector that does not say

local function gifted(traits)
    return type(traits) == "table" and (table.find(traits, "Gifted") ~= nil or traits.Gifted == true)
end

-- Share of each colour the pollen bonuses add for `tag` ("Tool" or "Bee"): { Red = 0.25, ... }
local function bonuses(stats, tag)
    local all = type(stats.Modifiers) == "table" and stats.Modifiers.PollenBonus
    local result = { Red = 1, White = 1, Blue = 1 }
    for key, entry in pairs(type(all) == "table" and all or {}) do
        key = tostring(key)
        local color = key:match("^Color:(%a+),$")
        if color or key == "_" or key == "Tag:" .. tag .. "," then
            for _, mod in pairs(type(entry) == "table" and type(entry.Mods) == "table" and entry.Mods or {}) do
                if mod.Op == "Add" and tonumber(mod.Value) and not mod.Dur then
                    for _, each in ipairs(COLORS) do
                        if not color or color == each then
                            result[each] += mod.Value
                        end
                    end
                end
            end
        end
    end
    return result
end

local function patches(collector)
    local text = tostring(collector.Description or "")
    local lines, each = text:match("(%d+) lines of (%d+) patches")
    if lines then
        return tonumber(lines) * tonumber(each)
    end
    return tonumber(text:match("(%d+)[%a ]* patches")) or PATCHES
end

-- Pollen per second and flower the hive takes from each colour, and its bees by colour:
-- { Red, White, Blue }, { Red = 9, White = 0, Blue = 8, all = 28 }.
-- types = BeeTypes' table; collector = the worn collector's data or nil.
function FieldScore.hive(stats, types, collector)
    local bees = { Red = 0, White = 0, Blue = 0, all = 0 }
    local power = { Red = 0, White = 0, Blue = 0 }
    for _, column in pairs(type(stats.Honeycomb) == "table" and stats.Honeycomb or {}) do
        for _, bee in pairs(type(column) == "table" and column or {}) do
            local kind = type(bee) == "table" and types[bee.Type]
            if kind then
                bees.all += 1
                if bees[kind.ColorType] then
                    bees[kind.ColorType] += 1
                end
                local rate = (tonumber(kind.GatherAmount) or 10) / math.max(tonumber(kind.GatherTime) or 4, 0.5)
                    * (1 + LEVEL * ((tonumber(bee.Lvl) or 1) - 1)) * (gifted(bee.Traits) and 1 + GIFTED or 1)
                for _, color in ipairs(COLORS) do
                    power[color] += rate * (tonumber(kind[color .. "GatherBonus"]) or 1)
                end
            end
        end
    end
    local beeBonus, toolBonus = bonuses(stats, "Bee"), bonuses(stats, "Tool")
    local swing = collector and patches(collector) / math.max(tonumber(collector.Cooldown) or 1, 0.1) or 0
    for _, color in ipairs(COLORS) do
        local together = 1 + TOGETHER * (bees.all > 0 and bees[color] / bees.all or 0)
        local own = collector and type(collector.Powers) == "table" and tonumber(collector.Powers[color]) or 0
        power[color] = power[color] * together * beeBonus[color] + own * swing * toolBonus[color]
    end
    if power.Red + power.White + power.Blue <= 0 then -- nothing known: every colour alike
        power = { Red = 1, White = 1, Blue = 1 }
    end
    return power, bees
end

local function number(zone, name)
    local value = zone:FindFirstChild(name)
    return value and tonumber(value.Value) or 0
end

-- The score of a workspace.FlowerZones part for `power`, or nil when it does not tell its flowers.
function FieldScore.of(zone, power)
    local shares, flowers = 0, 0
    for _, color in ipairs(COLORS) do
        local share = number(zone, color)
        shares += share
        flowers += share * power[color]
    end
    local sizes, size = 0, 0
    for name, weight in pairs(SIZES) do
        local share = number(zone, name)
        sizes += share
        size += share * weight
    end
    if shares <= 0 or sizes <= 0 then
        return nil
    end
    return flowers / shares * size / sizes * math.clamp(number(zone, "GeneralMultiplier"), 1, MOST) ^ SPREAD
end

return FieldScore
