--[[
    Features/Misc/AccountCheck.lua
    Settings > Configs > Check My Account (owner, 2026-12-26: "add a diagnostic test, it tests for their hive level and bees
    then it writes a full config for them, the diagnostic test might take a short while but its fine"). Experimental:
    "Account Check" in Configuration/Beta.

        AccountCheck.start(done)      done(result) at the end: { Facts, Settings, Groups, Name } or nil and why
        AccountCheck.stop()
        AccountCheck.state()          { running, step, text, share } for the tab (plain values only)
        AccountCheck.advise(facts, values)   the rules, without the game: changes `values`, returns the groups

    What it does, about two minutes in all:
      1. reads the hive (bees, their colours, levels, gifted), the gear, honey, tickets, planters and which fields the bees
         open; nothing moves
      2. counts the frames for 5 s
      3. measures the three best fields for the hive (Game/FieldScore): stands in each for MEASURE s and counts the pollen a
         second. A Runner job below Convert, so a full bag is made into honey first. A field with a mob in it is left out
      4. writes the settings: those of the loaded config (window, walk speed, keys, hive plan stay), with farming, fights,
         progression, quests and the rest set for this hive. Nothing that spends Royal Jelly on bees, tickets or rolls is
         switched on. The rules in `advise` are our own guesses from what was seen on the owner's accounts.
    The config is only saved when the player says so (UI in Tabs/Config.lua).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Pace = require("Core/Pace")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local MobAvoidance = require("Features/Combat/MobAvoidance")
local Convert = require("Features/Farming/Convert")
local Runner = require("Features/Runner")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local FieldScore = require("Game/FieldScore")
local GameModules = require("Game/GameModules")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local RoutePresets = require("Game/RoutePresets")

local AccountCheck = {}

local PRIORITY = 95 -- below Convert (100): a full bag is turned into honey first
local FIELDS = 3
local MEASURE = 35 -- s in each field
local SETTLE = 3 -- s after arriving before counting
local SHORTEST = 12 -- s: a measurement shorter than that says nothing
local FRAMES = 5 -- s of counting frames
local BAG_BEFORE = 40 -- % of the bag: fuller, and it is made into honey before a field is measured
local BAG_STOP = 95
local HEALTH_STOP = 0.5

local state = { running = false, step = 0, steps = 4, text = "", fields = nil }
local job = nil

local function say(step, text)
    state.step, state.text = step, text
end

function AccountCheck.state()
    return {
        running = state.running,
        step = state.step,
        steps = state.steps,
        text = state.text,
        share = state.running and math.clamp((state.step - 1) / state.steps, 0, 1) or (state.step > 0 and 1 or 0),
    }
end

-- 1. The account ---------------------------------------------------------------------------------------

local function gifted(traits)
    return type(traits) == "table" and (table.find(traits, "Gifted") ~= nil or traits.Gifted == true)
end

-- Plain values about the account, or nil and why.
local function readAccount()
    local stats, beeTypes = GameModules.stats(), GameModules.get("BeeTypes")
    if not stats then
        return nil, "the game's stats cannot be read"
    end
    local okTypes, types = false, nil
    if beeTypes and type(beeTypes.GetTypes) == "function" then
        okTypes, types = Env.gameCall(beeTypes.GetTypes)
    end
    types = okTypes and type(types) == "table" and types or {}
    local facts = { bees = 0, levels = 0, top = 0, gifted = 0, colors = { Blue = 0, Red = 0, White = 0 }, types = {} }
    for _, column in pairs(type(stats.Honeycomb) == "table" and stats.Honeycomb or {}) do
        for _, bee in pairs(type(column) == "table" and column or {}) do
            if type(bee) == "table" and bee.Type and bee.Type ~= "" then
                local level = tonumber(bee.Lvl) or 1
                facts.bees += 1
                facts.levels += level
                facts.top = math.max(facts.top, level)
                facts.gifted += gifted(bee.Traits) and 1 or 0
                local kind = types[bee.Type]
                local color = kind and kind.ColorType
                if facts.colors[color] then
                    facts.colors[color] += 1
                end
                facts.types[bee.Type] = (facts.types[bee.Type] or 0) + 1
            end
        end
    end
    facts.level = facts.bees > 0 and facts.levels / facts.bees or 0
    facts.honey = Player.honey()
    facts.tickets = GameModules.itemCount("Ticket")
    facts.collector = tostring(stats.EquippedCollector or "")
    facts.planters = 0
    for _, id in pairs(Data.PlanterIds) do
        facts.planters += GameModules.itemCount(id) > 0 and 1 or 0
    end
    facts.open = {}
    for _, field in ipairs(Data.Fields) do
        local info = Data.FieldInfo[field]
        if info and info.bees <= facts.bees and Fields.farmable(field) then
            table.insert(facts.open, field)
        end
    end
    -- the three best fields by the score
    local collectors, collector = GameModules.get("Collectors"), nil
    if collectors and type(collectors.Get) == "function" and stats.EquippedCollector then
        local ok, entry = Env.gameCall(collectors.Get, stats.EquippedCollector)
        collector = ok and type(entry) == "table" and entry or nil
    end
    local power = FieldScore.hive(stats, types, collector)
    local ranked = {}
    for _, field in ipairs(facts.open) do
        local zone = field ~= "Stump Field" and Fields.zone(field)
        local score = zone and FieldScore.of(zone, power)
        if score and score > 0 then
            table.insert(ranked, { field = field, score = score })
        end
    end
    table.sort(ranked, function(a, b)
        return a.score > b.score
    end)
    facts.best = {}
    for index = 1, math.min(FIELDS, #ranked) do
        facts.best[index] = ranked[index].field
    end
    return facts
end

-- 2. Frames ---------------------------------------------------------------------------------------------

local function countFrames()
    local frames, started = 0, os.clock()
    local connection = game:GetService("RunService").Heartbeat:Connect(function()
        frames += 1
    end)
    task.wait(FRAMES)
    connection:Disconnect()
    return frames / math.max(os.clock() - started, 0.1)
end

-- 3. Fields (a Runner job) -------------------------------------------------------------------------------

local function measure(field)
    local centre = Fields.center(field)
    if not centre then
        return nil, "not on this map"
    elseif #MobAvoidance.threats(field) > 0 then
        return nil, "a mob was there"
    end
    local keepOn = function()
        return state.running and Runner.shouldContinue(job)
    end
    local arrived, why = Movement.to(centre + Vector3.new(0, 3, 0), { label = field, tolerance = 10, shouldContinue = keepOn })
    if not arrived then
        return nil, tostring(why or "could not get there")
    end
    local settle = Pace.clock() + SETTLE
    while keepOn() and Pace.clock() < settle do
        task.wait(0.25)
    end
    local first, from = Player.pollen(), Pace.clock()
    local stop = from + MEASURE
    while keepOn() and Pace.clock() < stop do
        if Player.healthShare() < HEALTH_STOP or #MobAvoidance.threats(field) > 0 or Player.pollenPercent() >= BAG_STOP then
            break
        end
        task.wait(0.5)
    end
    local seconds = Pace.clock() - from
    if seconds < SHORTEST then
        return nil, keepOn() and "too short (a mob, low health or a full bag)" or nil
    end
    return math.max(0, Player.pollen() - first) / seconds
end

local function nextField()
    for _, entry in ipairs(state.fields or {}) do
        if entry.rate == nil and entry.why == nil then
            return entry
        end
    end
    return nil
end

local function runFields(current)
    while current == job and state.running and Runner.shouldContinue(current) do
        local entry = nextField()
        if not entry then
            return
        end
        if Player.pollenPercent() > BAG_BEFORE and Convert.convertNow() then
            Runner.setStatus("Account check: making honey first")
            return -- Convert runs next, then this again
        end
        local index = table.find(state.fields, entry)
        say(3, ("Measuring %s (%d of %d)"):format(entry.field, index, #state.fields))
        Runner.setStatus("Account check: " .. entry.field)
        local rate, why = measure(entry.field)
        if rate then
            entry.rate = rate
        elseif why then
            entry.why = why
        else
            return -- called off: asked again later
        end
    end
end

function AccountCheck.init()
    job = Runner.register({
        Name = "Account Check",
        Priority = PRIORITY,
        TripPauseMax = 0,
        Ready = function()
            return state.running and state.step == 3 and nextField() ~= nil
        end,
        Run = runFields,
    })
end

-- 4. The rules ---------------------------------------------------------------------------------------------

-- Mobs: bees and average level a hive needs for each (our guesses: 12 bees killed level 1 to 5 Ladybugs and Rhino Beetles,
-- 19 bees a level 7 Werewolf, 25 bees a Mantis without a scratch, 28 bees with a third blue was too weak for more).
local MOBS = {
    { "Ladybug", 15, 0 },
    { "Rhino Beetle", 15, 0 },
    { "Mantis", 25, 6 },
    { "Scorpion", 25, 6 },
    { "Spider", 25, 6 },
    { "Werewolf", 30, 7 },
}
local BOSSES = {
    { "combat.killmondochick", "Mondo Chick", 40, 12 },
    { "combat.killkingbeetle", "King Beetle", 45, 12 },
    { "combat.killtunnelbear", "Tunnel Bear", 45, 12 },
    { "combat.snail", "Stump Snail", 50, 14 },
    { "combat.killcrab", "Coconut Crab", 50, 14 },
}

local function colorOf(facts)
    local best, count = RoutePresets.ANY, 0
    for color, number in pairs(facts.colors) do
        if number > count then
            best, count = color, number
        end
    end
    return facts.bees > 0 and count / facts.bees >= 0.4 and best or RoutePresets.ANY, count
end

-- Changes `values` (a whole settings table) for the account in `facts`. Returns the groups for the dialog:
-- { { Title, Items = { "..." } }, ... }
function AccountCheck.advise(facts, values)
    local function set(path, value)
        Util.setPath(values, path, value)
    end
    local groups = {}
    local function group(title)
        local entry = { Title = title, Items = {} }
        table.insert(groups, entry)
        return function(text)
            table.insert(entry.Items, text)
        end
    end
    local bees, level = facts.bees, facts.level
    local color, colorBees = colorOf(facts)

    local hive = group("Your hive")
    hive(("%d bees, level %.1f on average (highest %d), %d gifted"):format(bees, level, facts.top, facts.gifted))
    hive(("%d blue, %d red, %d white: %s"):format(facts.colors.Blue, facts.colors.Red, facts.colors.White,
        color == RoutePresets.ANY and "a mixed hive" or ("a %s hive"):format(color:lower())))
    hive(("%d of %d fields are open to it"):format(#facts.open, #Data.Fields))
    if facts.fps then
        hive(("%.0f frames a second"):format(facts.fps))
    end

    local farm = group("Farming")
    set("autofarm.enabled", true)
    set("autofarm.fieldchoice", "Best For My Bees")
    local measured = {}
    for _, entry in ipairs(facts.measured or {}) do
        if entry.rate then
            table.insert(measured, entry)
        end
    end
    table.sort(measured, function(a, b)
        return a.rate > b.rate
    end)
    if measured[1] then
        set("autofarm.field1", measured[1].field)
        local parts = {}
        for _, entry in ipairs(measured) do
            table.insert(parts, ("%s %s"):format(entry.field, Util.formatNumber(entry.rate)))
        end
        farm("Pollen a second, measured now: " .. table.concat(parts, ", "))
        farm(("Field: Best For My Bees, which keeps testing; %s is the field above"):format(measured[1].field))
    else
        farm("Field: Best For My Bees, which tries the best fields in turn")
    end
    for _, entry in ipairs(facts.measured or {}) do
        if entry.why then
            farm(("%s was not measured: %s"):format(entry.field, entry.why))
        end
    end
    set("autofarm.autodig", true)
    set("autofarm.autosprinkler", true)
    set("autofarm.farmtokens", true)
    set("autofarm.farmbubbles", true)
    set("convert.instantToggle", false)
    farm("Dig, sprinkler, tokens and bubbles on; no instant converter")
    local boosted = color ~= RoutePresets.ANY and colorBees / math.max(bees, 1) >= 0.5
    set("toys.usebooster", boosted)
    set("toys.farmboosted", boosted)
    if boosted then
        local boosters = { ["Field Booster"] = true } -- the white one: any field
        if color ~= "White" then
            boosters[color .. " Field Booster"] = true
        end
        set("toys.boosters", boosters)
        farm(("Field boosters (%s), and the boosted field is farmed"):format(color == "White" and "the white one" or color:lower() .. " and white"))
    end

    local fights = group("Fights")
    set("combat.avoidmobs", true)
    local hunted = {}
    for _, mob in ipairs(MOBS) do
        local on = bees >= mob[2] and level >= mob[3]
        set("combat.bugtypes." .. mob[1], on)
        if on then
            table.insert(hunted, mob[1])
        end
    end
    fights(#hunted > 0 and ("Hunts: %s"):format(table.concat(hunted, ", ")) or "Hunts no mobs yet: the hive is too weak for them")
    local vicious = bees >= 35 and level >= 10
    set("combat.killvicious", vicious)
    if vicious then
        set("combat.viciousmin", 1)
        set("combat.viciousmax", math.clamp(math.floor(level), 1, 12))
        fights(("Vicious Bee up to level %d"):format(math.clamp(math.floor(level), 1, 12)))
    end
    local bosses = {}
    for _, boss in ipairs(BOSSES) do
        local on = bees >= boss[3] and level >= boss[4]
        set(boss[1], on)
        if on then
            table.insert(bosses, boss[2])
        end
    end
    if bosses[1] then
        set("combat.crabmethod", "Tween")
        fights("Bosses: " .. table.concat(bosses, ", "))
    end
    fights("Fight Field Mobs stays on: a mob in your field is fought where you stand")

    local gear = group("Gear and quests")
    local goal = RoutePresets.goals(color)[1]
    local preset = RoutePresets.nameOf(color, goal)
    local route = RoutePresets.get(preset)
    set("progression.enabled", true)
    set("progression.preset", preset)
    set("progression.route", route or {})
    set("progression.grind", route ~= nil and #route > 0)
    set("progression.buyjelly", bees >= 25)
    gear(("Auto Progression on: %s%s"):format(preset, bees >= 25 and ", buys the Royal Jelly its crafting lacks" or ""))
    set("autoquest.enabled", true)
    set("autoquest.farm", bees < 35)
    gear(bees < 35 and "Quests on, and their fields are farmed: early on they pay more than the best field"
        or "Quests are turned in; their fields are not farmed on purpose (the best field pays more now)")
    set("memorymatch.enabled", true)
    set("toys.enabled", true)
    set("toys.onlyneeded", true)
    gear("Memory Match and the free dispensers the route needs")
    set("planters.enabled", facts.planters > 0)
    if facts.planters > 0 then
        gear(("Planters on (%d kinds owned)"):format(facts.planters))
    end
    set("puffshrooms.enabled", bees >= 35)
    if bees >= 35 then
        gear("Puffshrooms")
    end

    local other = group("Other")
    set("misc.antiafk", true)
    set("misc.autorejoin", true)
    other("Anti AFK and Auto Rejoin on")
    if facts.fps and facts.fps < 25 then
        set("special.lite", true)
        other(("Lite Mode on: %.0f frames a second is slow"):format(facts.fps))
    end
    other("Left as they were: walk and flight speed, the window, keys, your hive plan, and everything that spends Royal Jelly on bees, tickets or rolls")
    return groups
end

-- The run ------------------------------------------------------------------------------------------------

function AccountCheck.stop()
    state.running = false
    TaskManager:Cancel("accountcheck")
end

function AccountCheck.start(done)
    if state.running then
        return false, "it is running"
    end
    state.running, state.fields = true, nil
    TaskManager:Spawn("accountcheck", function()
        local function finish(result, why)
            state.running = false
            Env.restoreRights()
            if not result then
                say(state.step, "Stopped: " .. tostring(why))
            end
            done(result, why)
        end
        say(1, "Reading your hive and gear")
        local facts, why = readAccount()
        if not facts then
            return finish(nil, why)
        elseif facts.bees == 0 then
            return finish(nil, "no bees in your hive yet")
        end
        say(2, "Counting frames")
        facts.fps = countFrames()
        state.fields = {}
        for _, field in ipairs(facts.best) do
            table.insert(state.fields, { field = field })
        end
        say(3, "Measuring the best fields")
        while state.running and nextField() do
            task.wait(0.5)
        end
        if not state.running then
            return finish(nil, "stopped")
        end
        facts.measured = state.fields
        say(4, "Writing your config")
        local values = Config.snapshot()
        local groups = AccountCheck.advise(facts, values)
        Logger.info(("Account check: %d bees, level %.1f, %d fields measured"):format(facts.bees, facts.level, #facts.measured))
        say(5, "Done")
        return finish({ Facts = facts, Settings = values, Groups = groups, Name = os.date("Checked %d %b %H-%M") })
    end)
    return true
end

-- Saves the result as a new config and, with `use`, loads it. Returns ok, name or message, loaded.
function AccountCheck.save(result, use)
    local ok, name = Config.addConverted(result.Settings, result.Name)
    if not ok then
        return false, name, false
    end
    local loaded = false
    if use then
        local err
        loaded, err = Config.load(name)
        if not loaded then
            return false, err, false
        end
    end
    return true, name, loaded
end

return AccountCheck
