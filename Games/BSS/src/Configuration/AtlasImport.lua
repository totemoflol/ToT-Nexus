--[[
    Configuration/AtlasImport.lua
    Turns a config made with the Atlas script into ToT Hub settings and says what it could not take over.

        local result = AtlasImport.convert(config, current)
        result.Settings    a whole settings table (Configuration/Defaults.lua)
        result.Groups      { { Title, Items = { "Puppy Balls", ... } }, ... } for the player to read

    Configuration/AtlasFormat.lua knows the keys the two have in common; the rest is here, checked
    against a real Atlas config with every key in it (its default.json, 2026-12-23). Only what the
    config has switched on is listed, and what belongs to another switch only when that one is on too.
    Nothing that deletes, or that can get the player kicked, is switched on by a conversion.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AtlasFormat = require("Configuration/AtlasFormat")
local Defaults = require("Configuration/Defaults")
local Paused = require("Configuration/Paused")
local Util = require("Core/Util")
local Data = require("Game/Data")
local TokenKinds = require("Game/TokenKinds")

local AtlasImport = {}

-- An Atlas config has these; one is recognised by a few of them.
local CATEGORIES = {
    "autofarm", "autoquest", "convert", "combat", "vars", "toys", "planters", "puffshrooms", "rbc", "face", "beesmas",
    "dispensers", "boosters", "antilag", "memorymatch", "stickbug", "amulet", "sprouts",
}
local ENOUGH = 4

-- Kept from the player's own settings: Atlas has nothing like them.
local KEPT = { "hive.saved", "hive.savedname", "progression.saved", "autofarm.standspots", "special.lite" }

local PATTERN_STARTS = { "Top Left", "Top Right", "Bottom Left", "Bottom Right", "Closest" }
local SPROUT_RARITIES = { "Basic", "Rare", "Epic", "Legendary", "Supreme", "Moon", "Gummy", "Festive" }
local GIVERS = {
    blackbear = "Black Bear", blackbear2 = "Black Bear", brownbear = "Brown Bear", motherbear = "Mother Bear",
    pandabear = "Panda Bear", sciencebear = "Science Bear", polarbear = "Polar Bear", spiritbear = "Spirit Bear",
    buckobee = "Bucko Bee", rileybee = "Riley Bee", honeybee = "Honey Bee", onett = "Onett", dapperbear = "Dapper Bear",
}
local MOBS = {
    killWerewolf = "Werewolf", killSpider = "Spider", killScorpion = "Scorpion", killMantis = "Mantis",
    killRhinoBeetle = "Rhino Beetle", killLadybug = "Ladybug",
}

-- { Atlas key, what to call it, the switch it belongs to }
local MISSING = {
    { "autofarm.farmpuppyball", "Puppy balls" },
    { "autofarm.autoxflame", "Auto X Flame" },
    { "autofarm.farmtriangulate", "Walking to triangles (left alone, they get bigger)" },
    { "autofarm.combofield", "A field of its own for combo coconuts" },
    { "misc.farmmultiplefields", "Farming several fields in turn" },
    { "combat.killAphid", "Aphids" },
    { "combat.babylove", "Baby Love for fights" },
    { "combat.craboil", "Oil for the Coconut Crab", "combat.killcrab" },
    { "combat.lootmondo", "Mondo Chick loot", "combat.killmondochick" },
    { "combat.mondoprep", "Getting ready for the Mondo Chick", "combat.killmondochick" },
    { "convert.festivegift", "Festive Gift while converting" },
    { "convert.useEnzymesBalloon", "Enzymes for the hive balloon" },
    { "autoquest.sharebeans", "Quest tasks: sharing Jelly Beans", "autoquest.enabled" },
    { "autoquest.toys", "Quest tasks: using toys", "autoquest.enabled" },
    { "autoquest.tools", "Quest tasks: tools", "autoquest.enabled" },
    { "autoquest.rj", "Quest tasks: Royal Jelly", "autoquest.enabled" },
    { "autoquest.craft", "Quest tasks: crafting", "autoquest.enabled" },
    { "autoquest.xmas", "Beesmas quests", "autoquest.enabled" },
    { "autoquest.beebear", "Bee Bear quests", "autoquest.enabled" },
    { "autoquest.gummybear", "Gummy Bear quests", "autoquest.enabled" },
    { "autoquest.stickbug", "Stick Bug quests", "autoquest.enabled" },
    { "stickbug.tickets", "Paying tickets for Stick Bug", "stickbug.enabled" },
    { "stickbug.spawn", "Spawning Stick Bug", "stickbug.enabled" },
    { "memorymatch.blacklist", "Items to skip in Memory Match" },
    { "puffshrooms.maintain", "Keeping puffshrooms alive", "puffshrooms.enabled" },
    { "planters.rewards.enabled", "Planter rewards", "planters.enabled" },
    { "planters.manual.farmfield", "Farming where a planter stands", "planters.enabled" },
    { "toys.stickerprinter", "Sticker Printer" },
    { "toys.hiddenstickers", "Hidden stickers" },
    { "toys.farmwinds", "Farming winds" },
    { "rbc.buypass", "Robo Bear: buying passes", "rbc.enabled" },
    { "rbc.buydrives", "Robo Bear: buying drives", "rbc.enabled" },
    { "rbc.usedrives", "Robo Bear: using drives", "rbc.enabled" },
    { "rbc.cogconvert", "Robo Bear: converting cogs", "rbc.enabled" },
    { "rbc.homepage", "Robo Bear: home page upgrades", "rbc.enabled" },
    { "rbc.highestcog", "Robo Bear: stopping at a cog count", "rbc.enabled" },
    { "rbc.rerollquests", "Robo Bear: quest rerolls", "rbc.enabled" },
    { "rbc.rerollbees", "Robo Bear: bee rerolls", "rbc.enabled" },
    { "rbc.rerollupgrades", "Robo Bear: upgrade rerolls", "rbc.enabled" },
    { "rbc.precise", "Robo Bear: Precise", "rbc.enabled" },
    { "beesmas.roboparty", "Beesmas: Robo Party" },
    { "beesmas.gummybeacon", "Beesmas: Gummy Beacon" },
    { "beesmas.snowflake", "Beesmas: Snowflakes" },
    { "beesmas.coolbreeze", "Beesmas: Cool Breeze" },
    { "beesmas.snowbear", "Beesmas: Snow Bear" },
    { "beesmas.honeymaskforwreath", "Beesmas: Honey Mask for the wreath" },
    { "beesmas.partyspawn", "Beesmas: party spawns" },
    { "beesmas.onettlidart", "Beesmas: Onett's Lid Art" },
}
local AMULETS = { kb = "King Beetle", sb = "Stick Bug", snail = "Stump Snail", ant = "Ant", rbc = "Robo Bear" }

-- Left off on purpose, or the values do not fit: { Atlas key, what to do, the switch it belongs to }
local YOURSELF = {
    { "detected.fastshowertween", "Fast flights to showers (they can get you kicked)" },
    { "detected.fastcoconuttween", "Fast flights to coconuts (they can get you kicked)" },
    { "detected.fastraretween", "Fast flights to rare tokens (they can get you kicked)" },
    { "toys.discardstickers", "Deleting stickers" },
    { "misc.bqdel2", "Deleting beequips" },
    { "misc.bqbuy", "Buying beequips" },
    { "amulet.star3", "Rolling Star Amulets" },
    { "amulet.moon4", "Rolling Moon Amulets" },
    { "toys.stackselect", "The stickers for the Sticker Stack", "toys.stickerstacker" },
    { "misc.follow", "Following a player (type the name)" },
    { "autofarm.farmposenabled", "Standing on one spot (Farming > Stand Still)" },
    { "autoquest.oldtool", "The collector for quests" },
    { "misc.custompatterns", "Your own patterns" },
}

local function get(config, path)
    return Util.getPath(config, path)
end

-- What Atlas keeps for "on": true, or a table with something in it. "None" is a field not chosen.
local function isOn(value)
    if type(value) == "table" then
        return next(value) ~= nil
    end
    return value == true or type(value) == "string" and value ~= "" and value ~= "None"
end

local function setOf(value, allowed)
    local set, any = {}, false
    for name, on in pairs(type(value) == "table" and value or {}) do
        if on == true and (not allowed or table.find(allowed, name)) then
            set[name], any = true, true
        end
    end
    return set, any
end

-- True for a config of the Atlas script itself (one written by ToT Hub has its own block in it).
function AtlasImport.isAtlas(config)
    if type(config) ~= "table" or config[AtlasFormat.EXTRA_KEY] ~= nil or AtlasFormat.isLegacy(config) then
        return false
    end
    local found = 0
    for _, category in ipairs(CATEGORIES) do
        found += type(config[category]) == "table" and 1 or 0
    end
    return found >= ENOUGH
end

function AtlasImport.convert(config, current)
    config = Util.deepCopy(config)
    config[AtlasFormat.EXTRA_KEY] = nil -- an old copy of ToT Hub's own settings, from when they shared the file
    local changed = {}
    local missing, yourself = {}, {}

    local bare = AtlasFormat.stripImported(Util.deepCopy(config)) -- without the webhook and the detected features
    local values = AtlasFormat.decode(bare)
    local function put(path, value)
        if value ~= nil then
            Util.setPath(values, path, value)
        end
    end
    -- the Atlas value of `path` when it has the type our setting needs
    local function typed(path, kind)
        local value = get(bare, path)
        if type(value) == kind then
            return value
        end
        return nil
    end

    -- farming
    local pattern = typed("autofarm.pattern", "string")
    if pattern and not table.find(Data.Patterns, pattern) then
        put("autofarm.pattern", Defaults.autofarm.pattern)
        table.insert(changed, ("Pattern %s: now %s"):format(pattern, Defaults.autofarm.pattern))
    end
    if not table.find(PATTERN_STARTS, get(bare, "autofarm.patternstart")) then
        put("autofarm.patternstart", "Closest")
    end
    local field = typed("autofarm.field1", "string")
    if field and not Data.FieldInfo[field] then
        put("autofarm.field1", Defaults.autofarm.field1)
        table.insert(changed, ("Field %s: now %s"):format(field, Defaults.autofarm.field1))
    end
    put("autofarm.farmbadges", isOn(get(bare, "autofarm.farmbadges")) or isOn(get(bare, "autofarm.badgesclaim")))
    put("autofarm.autoguidingstar", isOn(get(bare, "autofarm.autoguidingstar")))
    local tokens, unknown = TokenKinds.namesOf(setOf(get(bare, "autofarm.prioritytokens")))
    put("autofarm.prioritytokens", tokens)
    if unknown > 0 then
        table.insert(yourself, ("Ability tokens to pick up first: %d"):format(unknown))
    end

    -- fights: Atlas has one switch per mob
    local mobs = {}
    for key, name in pairs(MOBS) do
        mobs[name] = get(bare, "combat." .. key) == true
    end
    put("combat.bugtypes", mobs)
    put("combat.crabmethod", typed("combat.crabmethod", "string"))
    put("stickbug.enabled", get(bare, "stickbug.enabled") == true)

    -- quests: whom to visit is spread over two places in Atlas, and Auto Quest also farms for them
    local givers = setOf(get(bare, "autoquest.claim2"), Data.QuestGivers)
    for key, name in pairs(GIVERS) do
        if get(bare, "autoquest." .. key) == true then
            givers[name] = true
        end
    end
    put("autoquest.npcs", givers)
    put("autoquest.farm", get(bare, "autoquest.enabled") == true)
    put("autoquest.feedbees", isOn(get(bare, "autoquest.feedbees")) or isOn(get(bare, "autoquest.treats")) or isOn(get(bare, "autoquest.levelbees")))

    -- dispensers and toys: there is one main switch here
    local toys = setOf(get(values, "toys.list"))
    toys["Honey Dispenser"] = get(bare, "dispensers.honey") == true or nil
    toys["Blueberry Dispenser"] = get(bare, "dispensers.blueberry") == true or nil
    toys["Samovar"] = get(bare, "beesmas.samovar") == true or nil
    put("toys.list", toys)
    local boosters, anyBooster = setOf(get(bare, "boosters.allowed"), Data.toyNames(Data.Boosters))
    if get(bare, "boosters.enabled2") == true then
        put("toys.usebooster", anyBooster)
        put("toys.farmboosted", true)
    end
    if anyBooster then
        put("toys.boosters", boosters)
    end
    put("toys.boosterblacklist", (setOf(get(bare, "boosters.fieldsblacklist"))))
    put("toys.enabled", get(bare, "toys.enabled") == true or next(toys) ~= nil)
    put("toys.nectarcondenser", get(bare, "toys.nectarcondenser") == true)
    put("toys.nectars", (setOf(get(bare, "toys.nectars"))))
    local items, anyItem = setOf(get(bare, "toys.materials"), Data.UsableItems)
    if anyItem then
        put("items.list", items)
        put("items.autouse", get(bare, "toys.materials2") == true)
    end

    -- Memory Match has a main switch here as well
    local games = false
    for _, game in ipairs({ "memorymatch.basic", "memorymatch.mega", "memorymatch.night", "memorymatch.extreme", "beesmas.wintermm" }) do
        games = games or get(bare, game) == true
    end
    put("memorymatch.enabled", games)

    -- progression
    put("progression.enabled", get(bare, "toys.prog") == true)
    put("progression.preset", type(get(bare, "toys.route")) == "table" and "Imported" or Defaults.progression.preset)

    -- planters: up to four fields per slot in Atlas, three here
    local method = typed("planters.method", "string")
    local cycles = 1
    for index = 1, 3 do
        local slot = get(bare, "planters.manual.planter" .. index)
        if type(slot) == "table" then
            local own = { enabled = slot.plant == true, planter = slot.planter, field = slot.field1, hours = tonumber(slot.timetoharvest) }
            for step = 2, 3 do
                local nextField = slot["field" .. step]
                if Data.FieldInfo[nextField] then
                    own["field" .. step] = nextField
                    cycles = math.max(cycles, step)
                end
            end
            if method == "Cycles" then
                for step = 1, 3 do
                    local planted = get(bare, ("planters.cycles.cycle%d.planter%d"):format(step, index))
                    if type(planted) == "table" and planted.planter ~= "None" and Data.FieldInfo[planted.field] then
                        local suffix = step == 1 and "" or tostring(step)
                        own["planter" .. suffix], own["field" .. suffix] = planted.planter, planted.field
                        own.enabled, cycles = true, math.max(cycles, step)
                    end
                end
            end
            for key, value in pairs(own) do
                if string.find(key, "^planter") and not table.find(Data.Planters, value) then
                    own[key] = nil
                elseif key == "field" and not Data.FieldInfo[value] then
                    own[key] = nil
                end
            end
            put("planters.slot" .. index, own)
        end
    end
    put("planters.cycles", cycles)
    put("planters.method", method == "Nectar" and "Nectar" or "Manual")
    put("planters.quests", get(bare, "autoquest.planters") == true)
    local nectars = {}
    for _, nectar in ipairs(Data.Nectars) do
        if get(bare, "planters.nectar." .. string.lower(nectar[1])) == true then
            nectars[nectar[1]] = true
        end
    end
    put("planters.nectars", nectars)

    -- puffshrooms and sprouts
    local lowest = table.find(Data.PuffshroomRarities, get(bare, "puffshrooms.rarity")) or 1
    local rarities = {}
    for index = lowest, #Data.PuffshroomRarities do
        rarities[Data.PuffshroomRarities[index]] = true
    end
    put("puffshrooms.rarities", rarities)
    put("puffshrooms.minlevel", typed("puffshrooms.min", "number"))
    put("puffshrooms.maxlevel", typed("puffshrooms.max", "number"))
    put("puffshrooms.blacklist", (setOf(get(bare, "puffshrooms.blacklistedfields"))))
    put("puffshrooms.priorityfield", (next((setOf(get(bare, "puffshrooms.priorityfields"))))))
    local barred, anyBarred = setOf(get(bare, "sprouts.fieldsblacklist"))
    if anyBarred then -- fields to leave out there, fields to go to here
        local fields = {}
        for name in pairs(Data.FieldInfo) do
            fields[name] = not barred[name] or nil
        end
        put("sprouts.fields", fields)
    end
    put("sprouts.rarities", (setOf(get(bare, "sprouts.rarity3"), SPROUT_RARITIES)))

    -- Robo Bear Challenge: switches there, names here
    put("rbc.usemask", get(bare, "rbc.mask") == true)
    put("rbc.usetool", get(bare, "rbc.tool") == true)
    put("rbc.goldcogs", typed("rbc.goldcogmowers", "boolean"))
    for _, key in ipairs({ "preset", "redtool", "bluetool", "whitetool" }) do
        put("rbc." .. key, typed("rbc." .. key, "string"))
    end
    for _, key in ipairs({ "upgrades", "materials" }) do
        local names = Util.setToList((setOf(get(bare, "rbc." .. key))))
        put("rbc." .. key, #names > 0 and table.concat(names, ", ") or nil)
    end

    -- the rest
    put("vars.dynamicwalkspeed", get(bare, "vars.walkdynamic") == true)
    local multiplier = typed("vars.walkspeed2", "number")
    put("vars.dynamicwalkspeedmult", multiplier and math.clamp(multiplier, 1, 2))
    put("follow.blacklist", (setOf(get(bare, "misc.followfieldblacklist"))))
    put("misc.anonymous", get(bare, "misc.anonymous") == true)
    put("antilag.hideduped", get(bare, "antilag.dupedtokens") == true)

    -- what does not come along
    local function collect(list, rules)
        for _, rule in ipairs(rules) do
            if isOn(get(config, rule[1])) and (not rule[3] or isOn(get(config, rule[3]))) then
                table.insert(list, rule[2])
            end
        end
    end
    collect(missing, MISSING)
    local rolls = {}
    for prefix, name in pairs(AMULETS) do
        for _, suffix in ipairs({ "", "2", "3", "4" }) do
            if isOn(get(config, "amulet." .. prefix .. suffix)) then
                rolls[name .. " Amulet rolls"] = true
            end
        end
    end
    for _, name in ipairs(Util.setToList(rolls)) do
        table.insert(missing, name)
    end
    if isOn(get(config, "webhook.enabled")) then
        table.insert(missing, "Discord webhook")
    end
    local own = {}
    collect(own, YOURSELF)
    for index, text in ipairs(own) do
        table.insert(yourself, index, text)
    end
    local paused = {}
    if Paused.Precise then
        if isOn(get(config, "autofarm.farmprecise")) then
            table.insert(paused, "Precise Targets")
        end
        if isOn(get(config, "convert.standInPrecise")) then
            table.insert(paused, "Stand In Purple Target")
        end
    end

    -- the window and what only ToT Hub has stay as the player has them
    local settings = Util.merge(Defaults, values)
    if type(current) == "table" then
        settings.ui = Util.deepCopy(current.ui) or settings.ui
        for _, path in ipairs(KEPT) do
            local value = get(current, path)
            if value ~= nil then
                Util.setPath(settings, path, Util.deepCopy(value))
            end
        end
    end

    local groups = {}
    for _, group in ipairs({
        { Title = "Not in ToT Hub", Items = missing },
        { Title = "Left off: set these yourself if you want them", Items = yourself },
        { Title = "Switched off in ToT Hub for now (kicks)", Items = paused },
        { Title = "Changed", Items = changed },
    }) do
        if #group.Items > 0 then
            table.insert(groups, group)
        end
    end
    return { Settings = settings, Groups = groups }
end

return AtlasImport
