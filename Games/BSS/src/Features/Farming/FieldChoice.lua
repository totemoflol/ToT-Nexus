--[[
    Features/Farming/FieldChoice.lua
    Farming > Farming > Field Choice (`autofarm.fieldchoice`): which field Autofarm takes when no other
    feature sends it somewhere.
        The Field Above     autofarm.field1 (Auto Progression's route sets that one)
        Best For My Bees    the field that gives this hive the most (Game/FieldScore.lua): looks at the
                            bees, their level and colour, the collector and the lasting bonuses again and
                            again, so the field moves on as the hive grows
        Best Blue / Red / White Field   the same among the fields of one colour
    Left out: fields the hive has too few bees for, closed ones (Safety, Movement) and the Stump Field
    (its snail).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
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
local BETTER = 1.05 -- a field has to be this much better to be changed to: no going back and forth

local lookAt, chosen, chosenMode, said = 0, nil, nil, nil
local text = "" -- for the tab; game modules may not be asked while it is drawn

local function open(field, bees)
    local info = Data.FieldInfo[field]
    local centre = Fields.center(field)
    return info ~= nil and info.bees <= bees and field ~= "Stump Field" and centre ~= nil and Fields.farmable(field)
        and not Safety.avoided(field) and not Movement.isBlocked(centre + Vector3.new(0, 3, 0))
end

-- The hive's power per colour and its bees by colour, or nil when the game's data cannot be read.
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
    return FieldScore.hive(stats, types, collector)
end

local function pick(mode)
    local color = mode:match("^Best (%a+) Field$")
    local bees = Hive.beeCount()
    local power, colors = readHive()
    local best, bestScore, keptScore = nil, 0, nil
    for _, field in ipairs(power and Data.Fields or {}) do
        if open(field, bees) and (not color or Data.FieldInfo[field].color == color) then
            local score = FieldScore.of(Fields.zone(field), power) or 0
            if score > bestScore then
                best, bestScore = field, score
            end
            if field == chosen and mode == chosenMode then
                keptScore = score
            end
        end
    end
    if keptScore and bestScore < keptScore * BETTER then
        best = chosen
    end
    best = best or Safety.bestField(color, bees)
    local hive = colors and colors.all > 0 and ("%d bees: %d blue, %d red, %d white"):format(colors.all, colors.Blue, colors.Red, colors.White)
        or ("%d bees"):format(bees)
    return best, hive
end

-- The field to farm by the setting, or nil for none.
function FieldChoice.field()
    local own = Config.get("autofarm.field1")
    local mode = Config.get(FieldChoice.Flag)
    if mode == FieldChoice.OWN or not table.find(FieldChoice.Options, mode) then
        chosen, chosenMode, said, text = nil, nil, nil, ""
        return own
    end
    if os.clock() >= lookAt or mode ~= chosenMode or (chosen and Safety.avoided(chosen)) then
        lookAt = os.clock() + LOOK_SECONDS
        local field, hive = pick(mode)
        chosen, chosenMode = field, mode
        text = field and ("Now: %s (%s)"):format(field, hive) or "No field is open to your hive"
        if field and field ~= said then
            said = field
            Logger.info(("Autofarm: %s is the %s (%s)"):format(field, mode == FieldChoice.Options[2] and "best field for your bees" or mode:lower(), hive))
        end
    end
    return chosen or own
end

-- What it chose, for the tab; "" while the player chooses.
function FieldChoice.status()
    return Config.get(FieldChoice.Flag) ~= FieldChoice.OWN and text or ""
end

return FieldChoice
