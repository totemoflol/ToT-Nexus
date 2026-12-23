--[[
    Game/HiveComps.lua
    Ready-made hive compositions for the Hive tab (Comps section): a list of bees with how many of
    each, by colour and stage. Pressing "Start Building This Comp" turns the counts into the plan and
    switches Auto Build on (Features/Hive/HiveBuilder).

    Where the numbers come from (community guides read on 2026-12-20; the game changes, check them):
      "sourced"   the counts are the ones a guide gives, as far as its text could be read
      "own mix"   the guides name the bees for that stage but give no counts; the counts are ToT Hub's own split
    A comp lists
        bees      bees Auto Build can make (hatched / rolled with Royal Jelly): { BeeType = count }
        manual    bees it cannot make (event, quest and gifted-only bees): { BeeType = count }; they are
                  shown in the list and counted in its progress, never built
    Gifting (the guides assume fully gifted hives) is not done by Auto Build.

    Sources (all read as search-result summaries; the pages themselves could not be opened here):
      bssmeta.org  Blue / Red hive builds and the hive meta page
      bee-swarm-simulator-fanon.fandom.com  Hive:Blue Hive, Guide:Hive Colors, Hive:Mixed Hive
      bluehiveguide.com  blue hive composition, bsstools.org  mixed hive guide
      one red-hive guide on rosenberryrooms.com / ofzenandcomputing.com  for the BSGH red lists
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua); this module needs no other module

local HiveComps = {}

HiveComps.COLORS = { "Blue", "Red", "White", "Mixed" }
local MAX_BEES = 50

-- Order: Blue, Red, White, Mixed; inside a colour from the end of the game down to the start.
HiveComps.list = {
    {
        name = "Blue - Endgame, 24 Buoyant",
        color = "Blue",
        stage = "Endgame",
        basis = "sourced",
        bees = { BuoyantBee = 24, TadpoleBee = 7, DiamondBee = 1 },
        note = "The end-endgame blue hive of the fan wiki and a 2026 progression guide: 24 Buoyant, 7 Tadpole, 1 Diamond (a 21 Buoyant / 10 Tadpole variant is used by solo grinders). Meant for a fully gifted level 20 hive with a 5/5 Pop Star or Guiding amulet.",
        source = "bee-swarm-simulator-fanon.fandom.com (Hive:Blue Hive), ofzenandcomputing.com progression guide",
    },
    {
        name = "Blue - Endgame, Diamond Mix",
        color = "Blue",
        stage = "Endgame",
        basis = "sourced",
        bees = { BuoyantBee = 16, TadpoleBee = 7, DiamondBee = 10 },
        note = "BSS Meta's endgame blue hive: 16 Buoyant, 7 Tadpole, 10 Diamond, for a setup with two Tadpole alts and one to three guiding alts. Diamonds take the place of some Buoyants.",
        source = "bssmeta.org (hive meta, blue hive builds)",
    },
    {
        name = "Blue - Digital Hive",
        color = "Blue",
        stage = "Endgame",
        basis = "sourced",
        bees = { BuoyantBee = 15, TadpoleBee = 7, DiamondBee = 13, MusicBee = 4 },
        manual = { DigitalBee = 1 },
        note = "The BSGH Digital Bee blue hive: 15 Buoyant, 7 Tadpole, 13 Diamond, 4 Music and one each of 11 other bees (the guide's list of those was not readable here; Digital Bee is the one it names). Digital Bee can replace a Buoyant once its blue drives are maxed.",
        source = "bssmeta.org (blue hive builds)",
    },
    {
        name = "Blue - Hand Boosting",
        color = "Blue",
        stage = "Late",
        basis = "sourced",
        bees = { BuoyantBee = 17, TadpoleBee = 9, DiamondBee = 7 },
        manual = { DigitalBee = 1 },
        note = "For players who boost by hand once they have Digital Bee: 17 Buoyant, 9 Tadpole, 7 Diamond. Guides agree on at least 18 Buoyant to 10 Tadpole as the old baseline.",
        source = "bssmeta.org (blue hive builds)",
    },
    {
        name = "Blue - Mid Game",
        color = "Blue",
        stage = "Mid",
        basis = "own mix",
        bees = { BubbleBee = 6, BuckoBee = 6, NinjaBee = 5, FrostyBee = 5, BumbleBee = 4, DiamondBee = 4 },
        note = "Guides name Bumble, Frosty, Ninja and Bucko as the early blue core, with Bubble and Bucko as the two epics every mid-game blue hive builds around and Diamond as the filler that converts the most. They give no counts; this split of 30 bees is ToT Hub's own. Swap in Buoyant and Tadpole as you get them.",
        source = "roonby.com blue hive guide, bsstools / techwiser tier lists (bees only)",
    },
    {
        name = "Blue - Starter",
        color = "Blue",
        stage = "Early",
        basis = "own mix",
        bees = { BumbleBee = 3, CoolBee = 3, BubbleBee = 3, BuckoBee = 3, FrostyBee = 3 },
        note = "The game's blue Rare and Epic bees, three of each: every one of them comes out of plain Royal Jelly. The split is ToT Hub's own.",
        source = "bee colours read from the game (BeeTypes)",
    },
    {
        name = "Red - Endgame",
        color = "Red",
        stage = "Endgame",
        basis = "sourced",
        bees = { PreciseBee = 11, SpicyBee = 12, VectorBee = 11, TadpoleBee = 2, BabyBee = 2, RileyBee = 2 },
        note = "The BSGH red endgame hive: 11 Precise, 12 Spicy, 11 Vector, 2 Tadpole, 2 Baby, 2 Riley and one each of 10 other bees (all 50 gifted; level 20 or higher and a gifted Digital Bee). The 10 single bees were not readable here, so only the counted 40 are listed.",
        source = "bssmeta.org (red hive builds), a BSGH-based red guide",
    },
    {
        name = "Red - Mythic Starter",
        color = "Red",
        stage = "Mid",
        basis = "sourced",
        bees = { PreciseBee = 11, SpicyBee = 11, VectorBee = 9 },
        note = "The starter red hive of the same guide: 11 Precise, 11 Spicy, 9 Vector. The hive-meta page describes the core as an even mix of about 11 each.",
        source = "bssmeta.org (hive meta), a BSGH-based red guide",
    },
    {
        name = "Red - Mid Game",
        color = "Red",
        stage = "Mid",
        basis = "own mix",
        bees = { FireBee = 6, RageBee = 6, RileyBee = 6, ShyBee = 5, DemonBee = 4, RadBee = 3 },
        note = "The red counterpart of the blue mid-game mix: the game's red Epics (Fire, Rage, Riley), its red Legendaries (Shy, Demon) and a few Rad. The split of these 30 bees is ToT Hub's own.",
        source = "bee colours read from the game (BeeTypes)",
    },
    {
        name = "Red - Starter",
        color = "Red",
        stage = "Early",
        basis = "own mix",
        bees = { RadBee = 3, RascalBee = 3, FireBee = 3, RageBee = 3, RileyBee = 3 },
        note = "The game's red Rare and Epic bees, three of each: every one of them comes out of plain Royal Jelly. The split is ToT Hub's own.",
        source = "bee colours read from the game (BeeTypes)",
    },
    {
        name = "White - Mid Game",
        color = "White",
        stage = "Mid",
        basis = "own mix",
        bees = { HoneyBee = 6, ShockedBee = 6, CommanderBee = 5, MusicBee = 4, CarpenterBee = 4, BabyBee = 3, HastyBee = 2 },
        note = "Colourless Epics (Honey, Shocked, Commander) and Legendaries (Music, Carpenter, Baby) that lead up to the Vector hives. The split of these 30 bees is ToT Hub's own.",
        source = "bee colours read from the game (BeeTypes)",
    },
    {
        name = "White - Starter",
        color = "White",
        stage = "Early",
        basis = "own mix",
        bees = { HastyBee = 3, LookerBee = 3, HoneyBee = 3, ShockedBee = 3, CommanderBee = 3 },
        note = "Colourless Rare and Epic bees, three of each: every one of them comes out of plain Royal Jelly. The split is ToT Hub's own.",
        source = "bee colours read from the game (BeeTypes)",
    },
    {
        name = "White - Vector Core",
        color = "White",
        stage = "Endgame",
        basis = "sourced",
        bees = { VectorBee = 18, PreciseBee = 7, BabyBee = 5, HoneyBee = 1, CarpenterBee = 1 },
        manual = { DigitalBee = 1, PhotonBee = 1 },
        note = "A 2026 white-hive guide: 18-19 Vector, 7 Precise (8 while learning), 4-5 Baby for Baby Love and one each of support bees such as Honey, Carpenter, Digital and Photon.",
        source = "bee-swarm-simulator.wiki / bssmeta.org white hive guides",
    },
    {
        name = "White - Vector And Fuzzy",
        color = "White",
        stage = "Late",
        basis = "sourced",
        bees = { VectorBee = 15, FuzzyBee = 3 },
        note = "Another 2026 guide: at least 15 Vector and 3 gifted Fuzzy, because Vector's Triangulate is the white hive's strength. Opinions differ on Fuzzy (BSS Meta puts Fuzzy on alts, not the main hive).",
        source = "bee-swarm-simulator.wiki white hive guide, bssmeta.org hive meta",
    },
    {
        name = "Mixed - One Of Each",
        color = "Mixed",
        stage = "Late",
        basis = "sourced",
        bees = {
            BumbleBee = 1, BomberBee = 1, BraveBee = 1, CoolBee = 1, HastyBee = 1, LookerBee = 1, RadBee = 1, StubbornBee = 1,
            BubbleBee = 1, BuckoBee = 1, CommanderBee = 1, DemoBee = 1, ExhaustedBee = 1, FireBee = 1, FrostyBee = 1, HoneyBee = 1,
            RageBee = 1, RileyBee = 1, ShockedBee = 1,
            BabyBee = 1, CarpenterBee = 1, DemonBee = 1, DiamondBee = 1, LionBee = 1, MusicBee = 1, NinjaBee = 1, ShyBee = 1,
            FuzzyBee = 1, SpicyBee = 1, VectorBee = 1,
            BuoyantBee = 2, PreciseBee = 3, TadpoleBee = 3,
        },
        manual = { DigitalBee = 1, PhotonBee = 1, GummyBee = 1, TabbyBee = 1 },
        note = "The fan wiki's mixed hive: one of each bee (gifted) except Rascal, whose red bomb pollen is weak, plus 5 spare slots for Tadpole (frogs), Precise (super-crits) or Buoyant (Balloon Blessing). Here the spares are 2 Tadpole, 2 Precise and 1 Buoyant on top of one each. Event bees are listed but cannot be rolled.",
        source = "bee-swarm-simulator-fanon.fandom.com (Hive:Mixed Hive)",
    },
    {
        name = "Mixed - Early Colour Cover",
        color = "Mixed",
        stage = "Early",
        basis = "own mix",
        bees = { MusicBee = 4, CarpenterBee = 3, BabyBee = 3, FrostyBee = 3, ShyBee = 3, NinjaBee = 3 },
        note = "For about 25 slots: 3-4 Music (Focus and Melody), 3-4 Carpenter (pollen and honey marks), 2-4 Baby (Baby Love) and several Frosty, Shy and Ninja for colour coverage, as two mixed-hive guides describe it. The exact split of 19 bees is ToT Hub's own.",
        source = "bsstools.org mixed hive guide, eloboost24.eu hive guide",
    },
}

local byName = {}
for _, comp in ipairs(HiveComps.list) do
    byName[comp.name] = comp
end

function HiveComps.get(name)
    return byName[name]
end

function HiveComps.names()
    local names = {}
    for _, comp in ipairs(HiveComps.list) do
        table.insert(names, comp.name)
    end
    return names
end

-- Bees in the comp, both kinds.
function HiveComps.total(comp)
    local total = 0
    for _, amount in pairs(comp.bees) do
        total += amount
    end
    for _, amount in pairs(comp.manual or {}) do
        total += amount
    end
    return total
end

-- Rows for the list: { type, need, have, done, manual }, buildable bees first, most needed first.
-- `owned` is { [beeType] = number } (HivePlan.evaluate(...).owned).
function HiveComps.rows(comp, owned)
    owned = owned or {}
    local rows = {}
    for beeType, need in pairs(comp.bees) do
        local have = owned[beeType] or 0
        table.insert(rows, { type = beeType, need = need, have = have, done = have >= need, manual = false })
    end
    for beeType, need in pairs(comp.manual or {}) do
        local have = owned[beeType] or 0
        table.insert(rows, { type = beeType, need = need, have = have, done = have >= need, manual = true })
    end
    table.sort(rows, function(a, b)
        if a.manual ~= b.manual then
            return not a.manual
        end
        if a.need ~= b.need then
            return a.need > b.need
        end
        return a.type < b.type
    end)
    return rows
end

-- Bees placed towards the comp and bees it asks for: a bee beyond its count does not count twice.
function HiveComps.progress(comp, owned)
    local have, need = 0, 0
    for _, row in ipairs(HiveComps.rows(comp, owned)) do
        have += math.min(row.have, row.need)
        need += row.need
    end
    return have, need
end

-- true when `counts` ({ [beeType] = number }) are exactly the comp's buildable bees
function HiveComps.matches(comp, counts)
    if type(counts) ~= "table" then
        return false
    end
    for beeType, amount in pairs(comp.bees) do
        if counts[beeType] ~= amount then
            return false
        end
    end
    for beeType in pairs(counts) do
        if comp.bees[beeType] == nil then
            return false
        end
    end
    return true
end

HiveComps.MAX_BEES = MAX_BEES

return HiveComps
