--[[
    Features/Farming/FieldChoice.lua
    Farming > Farming > Field Choice (`autofarm.fieldchoice`): which field Autofarm takes when no other
    feature sends it somewhere.
        The Field Above     autofarm.field1 (Auto Progression's route sets that one)
        Best For My Bees    the field that gives this hive the most (Game/FieldScore.lua): looks at the
                            bees, their level and colour, the collector and the lasting bonuses again and
                            again, so the field moves on as the hive grows
        Best Blue / Red / White Field   the same among the fields of one colour
    The score is a guess: the best three are farmed in turn, three times for some minutes each, and the one
    that makes the most honey is kept (Features/Farming/FieldTrial.lua).
    Left out: fields the hive has too few bees for, closed ones (Safety, Movement) and the Stump Field
    (its snail).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local FarmState = require("Features/Farming/FarmState")
local FieldTrial = require("Features/Farming/FieldTrial")
local Safety = require("Features/Farming/Safety")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local FieldScore = require("Game/FieldScore")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Movement = require("Game/Movement")

local FieldChoice = {}

FieldChoice.Flag = "autofarm.fieldchoice"
FieldChoice.OWN = "The Field Above"
FieldChoice.BEST = "Best For My Bees"
FieldChoice.Options = { FieldChoice.OWN, FieldChoice.BEST, "Best Blue Field", "Best Red Field", "Best White Field" }

local LOOK_SECONDS = 5

local lookAt, chosen, chosenMode, said = 0, nil, nil, nil
local trying = false -- the field is one of a trial
local text = "" -- for the tab; game modules may not be asked while it is drawn

local function open(field, bees)
    local info = Data.FieldInfo[field]
    local centre = Fields.center(field)
    return info ~= nil and info.bees <= bees and field ~= "Stump Field" and centre ~= nil and Fields.farmable(field)
        and not Safety.avoided(field) and not Movement.isBlocked(centre + Vector3.new(0, 3, 0))
end

-- The hive's power per colour, its bees by colour and what FieldTrial wants to know of it, or nil when the
-- game's data cannot be read.
local function readHive()
    local stats, bees = GameModules.stats(), GameModules.get("BeeTypes")
    local okTypes, types = false, nil
    if stats and bees and type(bees.GetTypes) == "function" then
        okTypes, types = Env.gameCall(bees.GetTypes)
    end
    if not okTypes or type(types) ~= "table" then
        return nil
    end
    local collectors, collector = GameModules.get("Collectors"), nil
    if collectors and type(collectors.Get) == "function" and stats.EquippedCollector then
        local ok, data = Env.gameCall(collectors.Get, stats.EquippedCollector)
        collector = ok and type(data) == "table" and data or nil
    end
    local levels = 0
    for _, column in pairs(type(stats.Honeycomb) == "table" and stats.Honeycomb or {}) do
        for _, bee in pairs(type(column) == "table" and column or {}) do
            levels += type(bee) == "table" and tonumber(bee.Lvl) or 0
        end
    end
    local power, colors = FieldScore.hive(stats, types, collector)
    return power, colors, { bees = colors.all, levels = levels, tool = tostring(stats.EquippedCollector) }
end

local function pays(field)
    local rate = FieldTrial.rate(field)
    return rate and Util.formatNumber(rate)
end

-- The field, the line for the tab and the one for the log.
local function pick(mode)
    local color = mode:match("^Best (%a+) Field$")
    trying = false
    local power, colors, hive = readHive()
    local bees = math.max(Hive.beeCount(), hive and hive.bees or 0) -- the stats know them before the hive is claimed
    local ranked = {}
    for _, field in ipairs(power and Data.Fields or {}) do
        if open(field, bees) and (not color or Data.FieldInfo[field].color == color) then
            local score = FieldScore.of(Fields.zone(field), power) or 0
            if score > 0 then
                table.insert(ranked, { field = field, score = score })
            end
        end
    end
    table.sort(ranked, function(a, b)
        return a.score > b.score
    end)
    local why = colors and colors.all > 0 and ("%d bees: %d blue, %d red, %d white"):format(colors.all, colors.Blue, colors.Red, colors.White)
        or ("%d bees"):format(bees)
    if #ranked == 0 then
        local field = Safety.bestField(color, bees)
        return field, field and ("Now: %s (%s)"):format(field, why) or "No field is open to your hive", ("%s is open to your hive"):format(tostring(field))
    end
    local field, try, tries = FieldTrial.choose(ranked, hive)
    trying = try ~= nil
    if try then
        return field, ("Trying the best fields, %d of %d: %s"):format(try, tries, field), ("trying %s, %d of %d (%s)"):format(field, try, tries, why)
    end
    local rate = pays(field)
    return field, rate and ("Now: %s, about %s honey a second"):format(field, rate) or ("Now: %s (%s)"):format(field, why),
        ("%s is the %s (%s)"):format(field, color and mode:lower() or "best field for your bees", why)
end

-- The field to farm by the setting, or nil for none.
function FieldChoice.field()
    local own = Config.get("autofarm.field1")
    local mode = Config.get(FieldChoice.Flag)
    if mode == FieldChoice.OWN or not table.find(FieldChoice.Options, mode) then
        chosen, chosenMode, said, text = nil, nil, nil, ""
        FieldTrial.stop()
        return own
    end
    if os.clock() >= lookAt or mode ~= chosenMode or FieldTrial.ended() or (chosen and Safety.avoided(chosen)) then
        lookAt = os.clock() + LOOK_SECONDS
        local field, line, news = pick(mode)
        chosen, chosenMode, text = field, mode, line
        if field and news ~= said then
            said = news
            Logger.info("Autofarm: " .. news)
        end
    end
    return chosen or own
end

-- Why this field, in a word or two (Autofarm.reason).
function FieldChoice.reason()
    local mode = Config.get(FieldChoice.Flag)
    if mode == FieldChoice.OWN or chosen == nil then
        local route = FarmState.routeField ~= nil and Config.get("progression.enabled") == true
            and FarmState.routeField == Config.get("autofarm.field1")
        return route and "Route" or "Your Pick"
    end
    return trying and "Testing" or mode == FieldChoice.BEST and "Best Field" or (mode:gsub(" Field$", ""))
end

-- What it chose, for the tab; "" while the player chooses.
function FieldChoice.status()
    return Config.get(FieldChoice.Flag) ~= FieldChoice.OWN and text or ""
end

return FieldChoice
