--[[
    Configuration/AtlasFormat.lua
    Reads and writes configs in Atlas's file format, but only in ToT Hub's
    own folder (AtlasX/configs, AtlasX/autoload-<player>.json). It never
    touches Atlas's own files; Atlas configs come in only by pasted import.

    Atlas file layout (recovered from the readable Atlas handlers; see
    Research/BSS/atlas/recovery-work/named/pass5-named.lua):
      <name>.json              one config, JSONEncode of the settings table
      autoload file            the plain text "<name>.json" (Atlas keeps it
                               in atlas-<player>.json; ToT Hub uses its own
                               AtlasX/autoload-<player>.json)

    Atlas rules kept here:
      * config names: not empty, not "default" (any case), at most 50
        characters (handler 38: "Invalid config name", "Config name too long")
      * import (handler 32): the text must contain "{" and "}", is decoded
        with pcall, loses webhook, detected, toys.stackselect and
        toys.discardselect, and is saved as the first free "Preset N"
        ("Imported config as Preset N", "Failed to import config",
        "Invalid config data")
      * Auto Progression route: config.toys.route (false = built-in route)

    Mapping. ToT Hub keeps its settings under its own "category.key" paths
    (Configuration/Defaults.lua). When a config is written:
      * a setting Atlas also has is written to Atlas's key (SAME, RENAMED,
        SET_MEMBERS below), so Atlas reads it;
      * every other ToT Hub setting goes into one "atlasx" block, which
        Atlas does not read;
      * every key ToT Hub does not know (Atlas-only settings such as
        beesmas or planters.method) is written back unchanged.
    A value is never written over an Atlas value of another type.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Util = require("Core/Util")
local Info = require("Configuration/Info")
local Defaults = require("Configuration/Defaults")
local Route = require("Features/Progression/Route")

local AtlasFormat = {}

-- Same file format as Atlas, saved in ToT Hub's own place (nothing is shared).
AtlasFormat.Folder = Info.MainFolder .. "/configs"
AtlasFormat.MAX_NAME_LENGTH = 50
AtlasFormat.EXTRA_KEY = "atlasx"

function AtlasFormat.configPath(name)
    return AtlasFormat.Folder .. "/" .. name .. ".json"
end

function AtlasFormat.autoloadPath(playerName)
    return Info.MainFolder .. "/autoload-" .. tostring(playerName) .. ".json"
end

-------------------------------------------------------------------------------
-- Names
-------------------------------------------------------------------------------

-- Atlas handler 38, plus characters a file name cannot hold.
function AtlasFormat.validateName(name)
    if type(name) ~= "string" then
        return false, "Invalid config name"
    end
    name = Util.trim(name)
    if name == "" or string.lower(name) == "default" then
        return false, "Invalid config name"
    end
    if #name > AtlasFormat.MAX_NAME_LENGTH then
        return false, "Config name too long"
    end
    if string.find(name, '[/\\:%*%?"<>|%c]') or string.find(name, "..", 1, true) or string.sub(name, 1, 1) == "." then
        return false, "Invalid config name"
    end
    return true, name
end

-- "Preset 1", "Preset 2", ... : the first name for which `exists(name)` is false.
function AtlasFormat.nextPresetName(exists)
    local index = 1
    while exists("Preset " .. index) do
        index += 1
    end
    return "Preset " .. index
end

-- Autoload file content ("Preset 1.json") -> config name, or nil.
function AtlasFormat.parseAutoload(content)
    if type(content) ~= "string" then
        return nil
    end
    local name = Util.trim(content)
    name = string.match(name, '^"(.*)"$') or name -- tolerate a JSON string
    name = string.gsub(name, "%.json$", "")
    local ok, clean = AtlasFormat.validateName(name)
    return ok and clean or nil
end

function AtlasFormat.autoloadContent(name)
    return name .. ".json"
end

-------------------------------------------------------------------------------
-- Import (Atlas handler 32)
-------------------------------------------------------------------------------

function AtlasFormat.stripImported(config)
    config.webhook = nil
    config.detected = nil
    if type(config.toys) == "table" then
        config.toys.stackselect = nil
        config.toys.discardselect = nil
    end
    return config
end

-- Returns the decoded config table, or nil and Atlas's message.
function AtlasFormat.decodeImport(text)
    if type(text) ~= "string" or text == "" then
        return nil, "Invalid config data"
    end
    if not (string.find(text, "{", 1, true) and string.find(text, "}", 1, true)) then
        return nil, "Invalid config data"
    end
    local decoded = Util.jsonDecode(text)
    if type(decoded) ~= "table" then
        return nil, "Failed to import config"
    end
    return decoded
end

-------------------------------------------------------------------------------
-- Key mapping
-------------------------------------------------------------------------------

-- Same setting, same key in both.
AtlasFormat.SAME = {
    "autofarm.enabled",
    "autofarm.field1",
    "autofarm.pattern",
    "autofarm.patternstart",
    "autofarm.farmbubbles",
    "autofarm.farmclouds",
    "autofarm.autosprinkler",
    "autofarm.sprinklerpos",
    "autofarm.farmballoons2",
    "autofarm.farmleaves",
    "autofarm.farmmarks",
    "autofarm.ignorehoneytokens",
    "autofarm.farmprecise",
    "autofarm.farmprecisemark",
    "autofarm.farmfuzzbombs",
    "autofarm.farmfireflies",
    "autofarm.farmblooms",
    "autofarm.farmpetals",
    "autofarm.farmtriangulate",
    "autofarm.farmcoconuts",
    "autofarm.farmcombococonuts",
    "autofarm.comboamount",
    "autofarm.farmshowers",
    "autofarm.farmmeteorshowers",
    "autofarm.farmdupedtokens",
    "detected.fastshowertween", -- Atlas drops "detected" on import (stripImported)
    "detected.fastcoconuttween",
    "detected.fastraretween",
    "face.method",
    "face.shiftlock",
    "face.sldirection",
    "face.center",
    "face.balloons",
    "face.gballoons",
    "face.bubbles",
    "face.gbubbles",
    "face.blooms",
    "face.fires",
    "face.refresh",
    "convert.convertHoney",
    "convert.alwaysConvertBalloon",
    "convert.convert6xBubbleBloat",
    "convert.convertField",
    "convert.coconut",
    "convert.coconutAt",
    "convert.resetWhenConverting",
    "convert.convertHoneyAt",
    "convert.convertHiveBalloon",
    "convert.convertHiveBalloonAt",
    "convert.waitBeforeConverting",
    "convert.timeToWait",
    "convert.autoHoneyMask",
    "convert.defaultMask",
    "convert.instantToggle",
    "convert.instantType",
    "convert.standInPrecise",
    "convert.standInPreciseAt",
    "combat.avoidmobs",
    "combat.killvicious",
    "combat.viciousmin",
    "combat.viciousmax",
    "combat.killwindy",
    "combat.windymin",
    "combat.windymax",
    "combat.stingers",
    "combat.wlstingers",
    "combat.starsaw",
    "combat.wlstarsaw",
    "combat.giftedvicious",
    "combat.donatevials",
    "combat.killmondochick",
    "ant.enabled",
    "ant.antpass",
    "combat.demonmask",
    "combat.dmwhitelist",
    "antilag.textures",
    "sprouts.enabled",
    "sprouts.plant",
    "sprouts.plantday",
    "sprouts.plantnight",
    "sprouts.left",
    "combat.snail",
    "combat.killcommando",
    "combat.commandomethod",
    "combat.commandohelp",
    "combat.commandoshell",
    "stickbug.loot",
    "autofarm.autogummystar",
    "autofarm.autopopstar",
    "autofarm.autoscorchingstar",
    "rbc.trackmobs",
    "rbc.redmask",
    "rbc.bluemask",
    "rbc.whitemask",
    "autoquest.enabled",
    "puffshrooms.enabled",
    "memorymatch.mega",
    "memorymatch.extreme",
    "rbc.enabled",
    "rbc.mask",
    "rbc.tool",
    "rbc.upgrades",
    "rbc.materials",
    "rbc.materialsenabled",
    "planters.enabled",
    "planters.method", -- "Nectar" means the same in Atlas; other methods act as Manual
    "toys.stickerstacker",
    "toys.windshrine",
    "vars.movement",
    "vars.tweenspeed",
    "vars.walkspeed",
    "webhook.enabled",
    "webhook.url",
    "webhook.interval", -- minutes in both
    "webhook.items",
    "webhook.planters",
    "webhook.nectars",
    "webhook.stickers",
    "webhook.dappershop",
    "webhook.drives",
    "webhook.balloon",
    "webhook.graph",
    "autofarm.autodig",
    "autofarm.field2",
    "autofarm.field3",
    "autofarm.fieldinterval", -- minutes in both
    "combat.killcrab",
    "combat.killtunnelbear",
    "combat.killkingbeetle",
    "autoquest.pollen",
    "autoquest.goo",
    "autoquest.goomethod",
    "autoquest.mobs",
    "autoquest.memorymatch",
    "autoquest.puffshrooms",
    "autoquest.ants",
    "autoquest.ragetokens",
    "autoquest.feedbees",
    "autoquest.blooms",
    "autoquest.windshrine",
    "autoquest.dupedtokens",
    "toys.enabled",
    "vars.walkspeedenabled",
    "sprouts.collect",
    "memorymatch.basic",
    "memorymatch.night",
    "puffshrooms.highlvlpriority",
    "rbc.upgradesenabled",
}

-- "Auto" in ToT Hub is false (no field chosen) in Atlas.
local autoField = {
    encode = function(value)
        return (type(value) == "string" and value ~= "Auto" and value ~= "") and value or false
    end,
    decode = function(value)
        return (type(value) == "string" and value ~= "") and value or "Auto"
    end,
}

-- Same key, but ToT Hub keeps another type. Atlas's "Amount To Plant" is a
-- number or false (not set); ToT Hub keeps 0 for "not set" so the setting
-- keeps one type.
AtlasFormat.CONVERTED = {
    ["sprouts.amount"] = {
        encode = function(value)
            value = tonumber(value)
            return (value and value > 0) and value or false
        end,
        decode = function(value)
            return (type(value) == "number" and value > 0) and math.floor(value) or 0
        end,
    },
    -- Quest field choices: Atlas autoquest.best<colour>field (field or false).
    ["autoquest.whitefield"] = { atlas = "autoquest.bestwhitefield", encode = autoField.encode, decode = autoField.decode },
    ["autoquest.redfield"] = { atlas = "autoquest.bestredfield", encode = autoField.encode, decode = autoField.decode },
    ["autoquest.bluefield"] = { atlas = "autoquest.bestbluefield", encode = autoField.encode, decode = autoField.decode },
}

-- Same setting, different key (ToT Hub path -> Atlas path).
AtlasFormat.RENAMED = {
    ["webhook.questdone"] = "webhook.questdone2",
    ["autofarm.farmflames"] = "autofarm.farmfires",
    ["toys.stackselect"] = "toys.stackmethod", -- Atlas's toys.stackselect is a set of stickers
    ["toys.windshrineitem"] = "toys.shrineitem",
    ["toys.windshrineamount"] = "toys.shrineamount",
    ["autofarm.rotate"] = "misc.farmmultiplefields", -- Atlas: field1start + fieldinterval rotation
    ["misc.autorejoin"] = "misc.autorejoin2",
    ["memorymatch.winter"] = "beesmas.wintermm",
    -- Anti Lag (Atlas's key names; its switches are in its protected UI)
    ["antilag.enabled"] = "antilag.main",
    ["antilag.disable3d"] = "antilag.norender",
    ["antilag.hidetokens"] = "antilag.tokens",
    ["antilag.hidebees"] = "antilag.bees",
    ["antilag.hideflowers"] = "antilag.flowers",
    ["antilag.hideballoons"] = "antilag.balloons",
    ["antilag.hidedecorations"] = "antilag.decorations",
    ["antilag.hideplayers"] = "antilag.players",
    ["antilag.hidebssui"] = "antilag.bssui",
    ["misc.hideparticles"] = "antilag.particles",
    ["antilag.hideprecise"] = "antilag.precise",
    ["antilag.hidemarks"] = "antilag.stations",
}

-- Newly linked keys where Atlas's value is taken even if an older ToT Hub
-- kept its own (ToT Hub's old switch did less than Atlas's).
AtlasFormat.ATLAS_WINS = {
    ["misc.hideparticles"] = true,
}

-- ToT Hub stores the Auto Progression route here; Atlas in toys.route.
AtlasFormat.ROUTE_PATH = "progression.route"
AtlasFormat.ATLAS_ROUTE_PATH = "toys.route"

-- A member of an ToT Hub set <-> one Atlas boolean.
AtlasFormat.SET_MEMBERS = {
    ["toys.list"] = {
        ["Wealth Clock"] = "toys.wealthclock",
        ["Treat Dispenser"] = "dispensers.treat",
        ["Strawberry Dispenser"] = "dispensers.strawberry",
        ["Coconut Dispenser"] = "dispensers.coconut",
        ["Glue Dispenser"] = "dispensers.glue",
        ["Free Royal Jelly Dispenser"] = "dispensers.royaljelly",
        ["Free Ant Pass Dispenser"] = "dispensers.antpass",
        ["Free Robo Pass Dispenser"] = "dispensers.robopass",
        ["Sprout Summoner"] = "toys.sproutsummoner",
        ["Honeystorm"] = "toys.honeystorm",
        ["Mythic Meteor Shower"] = "toys.meteor",
        ["Stockings"] = "beesmas.stockings",
        ["Snow Machine"] = "beesmas.snowmachine",
        ["Honeyday Candles"] = "beesmas.candles",
        ["Beesmas Feast"] = "beesmas.beesmasfeast",
        ["Gingerbread House"] = "beesmas.gingerbreadhouse",
    },
}

local function getPath(root, path)
    return Util.getPath(root, path)
end

-- Writes `value` at `path` unless Atlas already holds a value of another type there.
local function putPath(root, path, value)
    local existing = getPath(root, path)
    -- The files are ToT Hub's own: a value of another type (Atlas's false for an empty list, a number
    -- of an old version where a switch is now) is replaced, or the setting would never be saved.
    if type(existing) == "table" and value ~= nil and type(value) ~= "table" then
        return false -- a whole category is never replaced by one value
    end
    local parts = Util.splitPath(path)
    local node = root
    for index = 1, #parts - 1 do
        local part = parts[index]
        if type(node[part]) ~= "table" then
            if node[part] ~= nil then
                return false -- never replace a non-table Atlas value with a category
            end
            node[part] = {}
        end
        node = node[part]
    end
    node[parts[#parts]] = Util.deepCopy(value)
    return true
end

local function setInternal(root, path, value)
    local parts = Util.splitPath(path)
    local node = root
    for index = 1, #parts - 1 do
        local part = parts[index]
        if type(node[part]) ~= "table" then
            node[part] = {}
        end
        node = node[part]
    end
    node[parts[#parts]] = Util.deepCopy(value)
end

-- ToT Hub paths written to Atlas keys (everything else goes to "atlasx").
local function coveredPaths()
    local covered = {}
    for _, path in ipairs(AtlasFormat.SAME) do
        covered[path] = true
    end
    for path in pairs(AtlasFormat.RENAMED) do
        covered[path] = true
    end
    for path in pairs(AtlasFormat.CONVERTED) do
        covered[path] = true
    end
    covered[AtlasFormat.ROUTE_PATH] = true
    return covered
end
local COVERED = coveredPaths()

-- True when `config` is an ToT Hub config from before Atlas-format files
-- (AtlasX/configs/<name>.json, old exports): ToT Hub categories at the top
-- level and no "atlasx" block.
function AtlasFormat.isLegacy(config)
    if type(config) ~= "table" or config[AtlasFormat.EXTRA_KEY] ~= nil then
        return false
    end
    return type(config.progression) == "table" or type(config.ui) == "table"
end

--[[
    internal: ToT Hub settings (Defaults schema).
    base: the Atlas config the settings were loaded from (kept for its
    Atlas-only keys), or nil.
    Returns the Atlas-format table to write.
]]
function AtlasFormat.encode(internal, base)
    local out = Util.deepCopy(type(base) == "table" and base or {})
    out[AtlasFormat.EXTRA_KEY] = nil

    for _, path in ipairs(AtlasFormat.SAME) do
        local value = getPath(internal, path)
        if value ~= nil then
            putPath(out, path, value)
        end
    end
    for path, atlasPath in pairs(AtlasFormat.RENAMED) do
        local value = getPath(internal, path)
        if value ~= nil then
            putPath(out, atlasPath, value)
        end
    end

    for path, convert in pairs(AtlasFormat.CONVERTED) do
        local value = getPath(internal, path)
        if value ~= nil then
            local atlasPath = convert.atlas or path
            local existing = getPath(out, atlasPath)
            local encoded = convert.encode(value)
            -- Atlas keeps either the value's type or false here.
            if existing == nil or type(existing) == "boolean" or type(encoded) == "boolean" or type(existing) == type(encoded) then
                local parts = Util.splitPath(atlasPath)
                if type(out[parts[1]]) == "table" or out[parts[1]] == nil then
                    out[parts[1]] = out[parts[1]] or {}
                    out[parts[1]][parts[2]] = encoded
                end
            end
        end
    end

    -- Route: an empty ToT Hub route means "built-in route" = Atlas false.
    -- (older ToT Hub route steps are converted to Atlas's step format).
    local route = Route.normalize(getPath(internal, AtlasFormat.ROUTE_PATH))
    if type(out.toys) ~= "table" then
        out.toys = {}
    end
    if #route > 0 then
        out.toys.route = route
    else
        out.toys.route = false
    end

    for setPath, members in pairs(AtlasFormat.SET_MEMBERS) do
        local set = getPath(internal, setPath)
        if type(set) == "table" then
            for member, atlasPath in pairs(members) do
                putPath(out, atlasPath, set[member] == true)
            end
        end
    end

    -- Everything Atlas has no key for.
    local extra = {}
    for category, values in pairs(internal) do
        if type(values) == "table" then
            for key, value in pairs(values) do
                if not COVERED[category .. "." .. key] then
                    extra[category] = extra[category] or {}
                    extra[category][key] = Util.deepCopy(value)
                end
            end
        end
    end
    out[AtlasFormat.EXTRA_KEY] = extra
    return out
end

--[[
    Atlas-format table (or a legacy ToT Hub table) -> ToT Hub settings, to be
    merged over the defaults. Values Atlas holds win over the "atlasx" block,
    so a change made in Atlas shows up in ToT Hub.
]]
function AtlasFormat.decode(config)
    if type(config) ~= "table" then
        return {}
    end
    if AtlasFormat.isLegacy(config) then
        return Util.deepCopy(config)
    end

    local extra = type(config[AtlasFormat.EXTRA_KEY]) == "table" and config[AtlasFormat.EXTRA_KEY] or {}
    local internal = Util.deepCopy(extra)

    -- A setting that now has an Atlas key but is still in the "atlasx" block
    -- was saved by an older ToT Hub: keep that value this once (so its
    -- switches do not flip); the next save writes it to the Atlas key.
    local function savedByOlderVersion(path)
        return not AtlasFormat.ATLAS_WINS[path] and getPath(extra, path) ~= nil
    end

    for _, path in ipairs(AtlasFormat.SAME) do
        local value = getPath(config, path)
        if value ~= nil and not savedByOlderVersion(path) then
            setInternal(internal, path, value)
        end
    end
    for path, atlasPath in pairs(AtlasFormat.RENAMED) do
        local value = getPath(config, atlasPath)
        if value ~= nil and not savedByOlderVersion(path) then
            setInternal(internal, path, value)
        end
    end
    for path, convert in pairs(AtlasFormat.CONVERTED) do
        local value = getPath(config, convert.atlas or path)
        if value ~= nil and not savedByOlderVersion(path) then
            setInternal(internal, path, convert.decode(value))
        end
    end

    local route = getPath(config, AtlasFormat.ATLAS_ROUTE_PATH)
    if type(route) == "table" then
        setInternal(internal, AtlasFormat.ROUTE_PATH, route)
    elseif route == false then
        setInternal(internal, AtlasFormat.ROUTE_PATH, {})
    end

    for setPath, members in pairs(AtlasFormat.SET_MEMBERS) do
        local set = getPath(internal, setPath)
        set = type(set) == "table" and set or nil
        for member, atlasPath in pairs(members) do
            local value = getPath(config, atlasPath)
            if type(value) == "boolean" then
                -- A plain Atlas config has no "atlasx" copy of the set: start
                -- from the default set so members Atlas has no key for stay.
                set = set or Util.deepCopy(getPath(Defaults, setPath)) or {}
                set[member] = value or nil
            end
        end
        if set then
            setInternal(internal, setPath, set)
        end
    end
    return internal
end

return AtlasFormat
