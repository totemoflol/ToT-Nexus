--[[
    Configuration/ConfigManager.lua
    Holds the live settings and manages saved configs.

    Settings are addressed by "category.key" paths (Flags):
        Config.get("autofarm.enabled")
        Config.set("autofarm.enabled", true)
        Config.onChanged("autofarm.enabled", function(value) ... end)

    Configs use the same file format as Atlas (Configuration/AtlasFormat.lua)
    but are saved only in ToT Hub's own place:
        AtlasX/configs/<name>.json         one config
        AtlasX/autoload-<player>.json      the config that loads for a player
    Nothing is ever written to another script's folders. An Atlas config is
    converted (Configuration/AtlasImport.lua) when the player says so: pasted
    under Import Config, or chosen from the executor's "atlas" folder
    (UI/ConvertDialog.lua asks first). It becomes a config of its own here.
    ToT Hub settings Atlas has no key for are kept in the file's "atlasx"
    block, so a config exported from here also imports into Atlas.

    The first time ToT Hub starts without a config of its own, the settings
    that only ToT Hub has (theme, toggle icon, Lite Mode ...) are copied
    once from the "atlasx" block of the config that script had loaded; its
    other settings are not taken over.

    Several tabs (game windows) using the same config stay in step: every SYNC_EVERY seconds, and before
    each save, the file is read and only the settings another tab changed in it are taken over.
    Settings that are a tab's own (PER_TAB, and anything set with Config.setLocal) stay that way.

    Saving is blocked until ToT Hub has finished loading (Pass 5 config
    protection): a crash or force-stop during startup can never leave a
    half-written config behind. Before each write the previous file is kept
    as AtlasX/backups/<name>.json.bak, and the write is verified.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Defaults = require("Configuration/Defaults")
local AtlasFormat = require("Configuration/AtlasFormat")
local AtlasImport = require("Configuration/AtlasImport")
local BetaStart = require("Configuration/BetaStart")
local Info = require("Configuration/Info")
local Util = require("Core/Util")
local Logger = require("Core/Logger")
local FileSystem = require("Core/FileSystem")
local Pacer = require("Loading/Pacer")

local Config = {}

local BACKUP_FOLDER = Info.Folder .. "/backups"
local SHARED_FOLDER = "atlas" -- the other script's folder: only read
Config.DEFAULT_NAME = "ToT Hub" -- used when the player has no autoload
local OLD_DEFAULT_NAME = "Atlas X" -- its name before 2026-12-23
local SAVE_DELAY = 1.5 -- seconds; batches rapid changes (slider drags) into one write
local SYNC_EVERY = 15 -- seconds between looks at the config file for another tab's changes
-- each tab's own, never taken over from another tab: what it is looking at, and what it has used up
local PER_TAB = {
    ["ui.lasttab"] = true,
    ["ui.folders"] = true,
    ["ui.windowplace"] = true,
    ["ui.buttonplace"] = true,
    ["hive.rjused"] = true,
    ["sprouts.left"] = true,
}

local data = Util.deepCopy(Defaults)
local base = {} -- the Atlas file the settings came from (Atlas-only keys are written back)
local listeners = {} -- path -> { callback, ... }
local anyListeners = {}
local currentName = Config.DEFAULT_NAME
local autosave = true
local saveScheduled = false
local destroyed = false
local seen = nil -- the config file's text as this tab last read or wrote it
local shared = nil -- the settings that text holds
local localOnly = {} -- path -> true: set by a feature for this tab alone (Config.setLocal)
local syncing = false -- the sync loop is running

-------------------------------------------------------------------------------
-- Values
-------------------------------------------------------------------------------

function Config.get(path)
    local value = Util.getPath(data, path)
    if value == nil then
        return Util.deepCopy(Util.getPath(Defaults, path))
    end
    return value
end

function Config.default(path)
    return Util.deepCopy(Util.getPath(Defaults, path))
end

local function notify(path, value)
    for _, callback in ipairs(listeners[path] or {}) do
        task.spawn(callback, value, path)
    end
    for _, callback in ipairs(anyListeners) do
        task.spawn(callback, value, path)
    end
end

function Config.set(path, value)
    local old = Util.getPath(data, path)
    if Util.valuesEqual(old, value) then
        return
    end
    localOnly[path] = nil
    Util.setPath(data, path, Util.deepCopy(value))
    notify(path, value)
    Config.scheduleSave()
end

-- A change a feature makes for this tab's own account (the field its bee count allows): applied
-- here, but neither written to the file nor handed to other tabs.
function Config.setLocal(path, value)
    local old = Util.getPath(data, path)
    if Util.valuesEqual(old, value) then
        return
    end
    localOnly[path] = true
    Util.setPath(data, path, Util.deepCopy(value))
    notify(path, value)
end

-- Toggles a key inside a set setting ("toys.list", "Wealth Clock", true).
function Config.setMember(path, member, enabled)
    local set = Util.deepCopy(Config.get(path)) or {}
    set[member] = enabled and true or nil
    Config.set(path, set)
end

function Config.isMember(path, member)
    local set = Config.get(path)
    return type(set) == "table" and set[member] == true
end

-- Subscribes to one path. Returns a connection with :Disconnect().
function Config.onChanged(path, callback)
    listeners[path] = listeners[path] or {}
    table.insert(listeners[path], callback)
    return {
        Disconnect = function()
            local list = listeners[path]
            local index = list and table.find(list, callback)
            if index then
                table.remove(list, index)
            end
        end,
    }
end

-- Subscribes to every change (value, path).
function Config.onAnyChanged(callback)
    table.insert(anyListeners, callback)
    return {
        Disconnect = function()
            local index = table.find(anyListeners, callback)
            if index then
                table.remove(anyListeners, index)
            end
        end,
    }
end

-- Fires listeners for every known path (used after a config load so all
-- controls refresh).
local function notifyAll()
    local function walk(node, prefix)
        for key, value in pairs(node) do
            local path = prefix == "" and key or (prefix .. "." .. key)
            if listeners[path] then
                notify(path, value)
            end
            if type(value) == "table" then
                walk(value, path)
            end
        end
    end
    walk(data, "")
end

function Config.snapshot()
    return Util.deepCopy(data)
end

-------------------------------------------------------------------------------
-- Configs
-------------------------------------------------------------------------------

local function profilePath(name)
    return AtlasFormat.configPath(name)
end

local function backupPath(name)
    return BACKUP_FOLDER .. "/" .. name .. ".json.bak"
end

function Config.validateName(name)
    return AtlasFormat.validateName(name)
end

function Config.currentName()
    return currentName
end

function Config.exists(name)
    return FileSystem.exists(profilePath(name))
end

-- Config names saved in AtlasX/configs.
function Config.list()
    local names = {}
    for _, file in ipairs(FileSystem.list(AtlasFormat.Folder, ".json")) do
        local name = string.gsub(file, "%.json$", "")
        if AtlasFormat.validateName(name) then
            table.insert(names, name)
        end
    end
    if not table.find(names, currentName) then
        table.insert(names, currentName)
        table.sort(names)
    end
    return names
end

-- The current settings as an Atlas-format table / JSON text.
function Config.toAtlas()
    return AtlasFormat.encode(data, base)
end

function Config.encode()
    return Util.jsonEncode(Config.toAtlas())
end

-- Writes `json` to AtlasX/configs/<name>.json, keeping the old file in AtlasX/backups.
local function writeConfigFile(name, json)
    local path = profilePath(name)
    if FileSystem.exists(path) then
        local okOld, old = FileSystem.read(path)
        if okOld and old == json then
            return true
        end
        if okOld then
            FileSystem.write(backupPath(name), old, false)
        end
    end
    return FileSystem.write(path, json, false)
end

-- Replaces all settings with `values` (ToT Hub schema) merged over the defaults.
-- Older ToT Hub versions saved vars.tweenspeed in studs/s (default 70).
-- Atlas's scale is 1-12 and Atlas never keeps a value above 12 unless
-- _G.unlocktween is set, so a bigger value is an old ToT Hub speed.
local function migrateTweenSpeed(values)
    local vars = values.vars
    local speed = type(vars) == "table" and tonumber(vars.tweenspeed)
    if not speed or speed <= 12 then
        return
    end
    local okGlobals, globals = pcall(function()
        return _G
    end)
    if okGlobals and type(globals) == "table" and rawget(globals, "unlocktween") == true then
        return
    end
    vars.tweenspeed = math.clamp(math.floor(speed / 10 + 0.5), 1, 12)
end

-- Older ToT Hub versions kept the seconds to farm on after a full bag in convert.waitBeforeConverting
-- (a number, 0 = off) and used timeToWait for a stay at the hive. Atlas has one feature: a switch
-- (waitBeforeConverting) and its seconds (timeToWait). A saved number becomes the seconds.
local function migrateConvertWait(values)
    local convert = values.convert
    if type(convert) ~= "table" or type(convert.waitBeforeConverting) ~= "number" then
        return
    end
    local seconds = convert.waitBeforeConverting
    convert.waitBeforeConverting = seconds > 0
    if seconds > 0 then
        convert.timeToWait = seconds
    end
end

-- Auto Progression's Farm Best Field and Field Colour became Farming > Field Choice.
local function migrateBestField(values)
    local progression = values.progression
    if type(progression) ~= "table" or progression.bestfield ~= true then
        return
    end
    local color = progression.fieldcolor
    progression.bestfield, progression.fieldcolor = false, "Any"
    values.autofarm = values.autofarm or {}
    values.autofarm.fieldchoice = (color == "Blue" or color == "Red" or color == "White") and ("Best %s Field"):format(color) or "Best For My Bees"
end

-- The settings a config file's text holds, the same way Config.load reads them. Also returns the
-- decoded file. nil when it cannot be read (half written by another tab: look again later).
local function parseSettings(text)
    local decoded = Util.jsonDecode(text)
    if type(decoded) ~= "table" then
        return nil
    end
    if type(decoded.settings) == "table" and decoded.version ~= nil then
        decoded = decoded.settings
    end
    local values = Util.deepCopy(AtlasFormat.decode(decoded))
    migrateConvertWait(values)
    migrateBestField(values)
    local merged = Util.merge(Defaults, values)
    migrateTweenSpeed(merged)
    return merged, decoded
end

-- Takes over the settings that differ between what this tab last saw in the file and `theirs`,
-- and tells the listeners of exactly those. Returns their paths.
local function takeOver(theirs)
    local before = Util.deepCopy(data)
    local changed = {}
    local function take(category, key, value)
        data[category] = data[category] or {}
        if not Util.valuesEqual(data[category][key], value) then
            data[category][key] = Util.deepCopy(value)
            table.insert(changed, category .. "." .. key)
        end
        localOnly[category .. "." .. key] = nil
    end
    for category, values in pairs(theirs) do
        if type(values) == "table" then
            local old = shared and shared[category] or {}
            for key, value in pairs(values) do
                if not PER_TAB[category .. "." .. tostring(key)] and not Util.valuesEqual(old[key], value) then
                    take(category, key, value)
                    if category == "sprouts" and key == "amount" then
                        take(category, "left", value) -- a new number of sprouts starts its own count
                    end
                end
            end
        end
    end
    if #changed > 0 then
        for path, callbacks in pairs(listeners) do
            local value = Util.getPath(data, path)
            if not Util.valuesEqual(Util.getPath(before, path), value) then
                for _, callback in ipairs(callbacks) do
                    task.spawn(callback, value, path)
                end
            end
        end
        for _, path in ipairs(changed) do
            for _, callback in ipairs(anyListeners) do
                task.spawn(callback, Util.getPath(data, path), path)
            end
        end
    end
    return changed
end

-- Looks at the current config's file and applies what another tab changed in it since this tab
-- last looked. An unchanged file costs one read. Returns the changed paths.
function Config.sync()
    if destroyed or not FileSystem.available() then
        return {}
    end
    local path = profilePath(currentName)
    if not FileSystem.exists(path) then
        return {}
    end
    local ok, text = FileSystem.read(path)
    if not ok or text == seen then
        return {}
    end
    local theirs, decoded = parseSettings(text)
    if not theirs then
        return {}
    end
    local changed = takeOver(theirs)
    shared, seen = theirs, text
    base = AtlasFormat.isLegacy(decoded) and {} or Util.deepCopy(decoded)
    if #changed > 0 then
        table.sort(changed)
        Logger.info("Config changed in another tab: " .. table.concat(changed, ", "))
    end
    return changed
end

-- What goes into the file: the settings, with this tab's local ones left as the file has them.
local function forFile()
    if next(localOnly) == nil then
        return data
    end
    local copy = Util.deepCopy(data)
    for path in pairs(localOnly) do
        local category, key = string.match(path, "^([^%.]+)%.(.+)$")
        if category and copy[category] and shared and shared[category] then
            copy[category][key] = Util.deepCopy(shared[category][key])
        end
    end
    return copy
end

-- Writes the current settings to the active config.
function Config.save(force)
    if destroyed then
        return false, "unloaded"
    end
    if not Pacer.isComplete() and not force then
        return false, "still loading" -- Pass 5 config protection
    end
    if not FileSystem.available() then
        return false, "file API unavailable"
    end
    Config.sync() -- first take over what other tabs wrote, so this write does not undo it
    local json, err = Util.jsonEncode(AtlasFormat.encode(forFile(), base))
    if not json then
        return false, err
    end
    local ok, writeErr = writeConfigFile(currentName, json)
    if ok then
        shared, seen = parseSettings(json) or shared, json
    else
        Logger.warn("Config save failed: " .. tostring(writeErr))
    end
    return ok, writeErr
end

function Config.scheduleSave()
    if not autosave or saveScheduled or destroyed then
        return
    end
    saveScheduled = true
    task.delay(SAVE_DELAY, function()
        saveScheduled = false
        if destroyed or not autosave then
            return
        end
        if Pacer.isComplete() then
            Config.save()
        else
            Pacer.onComplete(Config.scheduleSave)
        end
    end)
end

function Config.setAutosave(enabled)
    autosave = enabled
end

function Config.apply(values)
    if type(values) == "table" then
        values = Util.deepCopy(values)
        migrateBestField(values)
        migrateConvertWait(values) -- before the merge: a number where the default is a boolean would be dropped
    end
    data = Util.merge(Defaults, values)
    migrateTweenSpeed(data)
    notifyAll()
end

-- Applies a decoded config file: Atlas format, or a legacy ToT Hub profile.
local function applyFile(decoded)
    if AtlasFormat.isLegacy(decoded) then
        base = {}
    else
        base = Util.deepCopy(decoded)
    end
    Config.apply(AtlasFormat.decode(decoded))
end

local function readConfigFile(path)
    local ok, content = FileSystem.read(path)
    if not ok then
        return nil, content
    end
    local decoded, err = Util.jsonDecode(content)
    if type(decoded) ~= "table" then
        return nil, err or "not a JSON object"
    end
    -- One earlier build wrapped the settings as { version, settings }.
    if type(decoded.settings) == "table" and decoded.version ~= nil then
        decoded = decoded.settings
    end
    return decoded
end

function Config.load(name)
    local okName, cleanName = Config.validateName(name)
    if not okName then
        return false, cleanName
    end
    local path = profilePath(cleanName)
    if not FileSystem.exists(path) and not FileSystem.exists(backupPath(cleanName)) then
        return false, "Config not found"
    end
    local decoded, err = readConfigFile(path)
    if not decoded then
        -- Fall back to the copy kept before the last save.
        decoded = readConfigFile(backupPath(cleanName))
        if not decoded then
            return false, "Invalid config data (" .. tostring(err) .. ")"
        end
        Logger.warn("Config " .. cleanName .. " was damaged; restored from backup")
    end
    currentName = cleanName
    applyFile(decoded)
    shared, seen = Util.deepCopy(data), nil
    localOnly = {}
    return true
end


-- New config from the current settings.
function Config.create(name)
    local okName, cleanName = Config.validateName(name)
    if not okName then
        return false, cleanName
    end
    if Config.exists(cleanName) then
        return false, "Config already exists"
    end
    currentName = cleanName
    local ok, err = Config.save(true)
    if not ok then
        return false, err
    end
    return true, cleanName
end

-- A new "Preset N" made from the ToT Hub defaults. The current config stays
-- loaded. Returns ok, name or message.
function Config.createPreset()
    local name = AtlasFormat.nextPresetName(Config.exists)
    local json = Util.jsonEncode(AtlasFormat.encode(Util.deepCopy(Defaults), nil))
    if not json then
        return false, "encode failed"
    end
    local ok, err = writeConfigFile(name, json)
    if not ok then
        return false, err
    end
    return true, name
end

-- [QoL] a new "Preset N" holding the current settings. The current config
-- stays loaded. Returns ok, name or message.
function Config.createCopy()
    local name = AtlasFormat.nextPresetName(Config.exists)
    local json, err = Config.encode()
    if not json then
        return false, err
    end
    local ok, writeErr = writeConfigFile(name, json)
    if not ok then
        return false, writeErr
    end
    return true, name
end

-- Atlas handler 36 (the double-click confirmation is in Tabs/Config.lua).
function Config.delete(name)
    -- Validate first: the name becomes a file path, so "../x" must never reach delfile.
    local okName, cleanName = Config.validateName(name)
    if not okName then
        return false, cleanName
    end
    if not Config.exists(cleanName) then
        return false, "Config not found"
    end
    if cleanName == currentName then
        return false, "Cannot delete currently loaded config"
    end
    return FileSystem.delete(profilePath(cleanName))
end

-- Atlas "Rename Config": the file is copied to the new name (Atlas's name
-- rules) and the old one removed; the loaded config follows the rename.
function Config.rename(name, newName)
    local okName, cleanName = Config.validateName(name)
    if not okName then
        return false, cleanName
    end
    local okNew, cleanNew = Config.validateName(newName)
    if not okNew then
        return false, cleanNew
    end
    if not Config.exists(cleanName) then
        return false, "Config not found"
    end
    if cleanNew == cleanName then
        return true, cleanNew
    end
    if Config.exists(cleanNew) then
        return false, "Config already exists"
    end
    local ok, content = FileSystem.read(profilePath(cleanName))
    if not ok then
        return false, tostring(content)
    end
    local written, err = FileSystem.write(profilePath(cleanNew), content, false)
    if not written then
        return false, tostring(err)
    end
    FileSystem.delete(profilePath(cleanName))
    if currentName == cleanName then
        currentName = cleanNew
    end
    return true, cleanNew
end

function Config.resetToDefaults()
    Config.sync() -- take other tabs' changes first, so the save cannot bring them back over the reset
    localOnly = {}
    Config.apply({})
    Config.scheduleSave()
end

--[[
    Import JSON text (clipboard / textbox) as a new "Preset N" config. Accepts
    configs in the Atlas format (ToT Hub's own exports and Atlas configs) and
    older ToT Hub profiles. It is saved in ToT Hub's own folder; the current
    config stays loaded.
    Returns ok, name-or-message.
]]
function Config.import(json)
    local decoded, err = AtlasFormat.decodeImport(json)
    if not decoded then
        return false, err
    end
    if AtlasFormat.isLegacy(decoded) then
        decoded = AtlasFormat.encode(Util.merge(Defaults, decoded), nil)
    end
    AtlasFormat.stripImported(decoded)
    local text = Util.jsonEncode(decoded)
    if not text then
        return false, "Failed to import config"
    end
    local name = AtlasFormat.nextPresetName(Config.exists)
    local ok, writeErr = writeConfigFile(name, text)
    if not ok then
        return false, tostring(writeErr)
    end
    return true, name
end

-------------------------------------------------------------------------------
-- Atlas configs (UI/ConvertDialog.lua)
-------------------------------------------------------------------------------

-- Names of the configs in the executor's "atlas" folder; Atlas's own "default" last.
function Config.atlasNames()
    local names, default = {}, false
    for _, file in ipairs(FileSystem.list(SHARED_FOLDER, ".json")) do
        local name = string.gsub(file, "%.json$", "")
        if name == "default" then
            default = true
        elseif AtlasFormat.validateName(name) then
            table.insert(names, name)
        end
    end
    if default then
        table.insert(names, "default")
    end
    return names
end

-- The one Atlas loads for `playerName`, else the first that is not its "default". nil without any.
function Config.atlasInUse(playerName)
    local names = Config.atlasNames()
    local ok, autoload = FileSystem.read("atlas-" .. tostring(playerName) .. ".json")
    local name = ok and AtlasFormat.parseAutoload(autoload) or nil
    if name and table.find(names, name) then
        return name
    end
    return names[1] ~= "default" and names[1] or nil
end

-- One of them, decoded; nil and the problem when it cannot be read.
function Config.readAtlas(name)
    if not table.find(Config.atlasNames(), name) then
        return nil, "Config not found"
    end
    return readConfigFile(SHARED_FOLDER .. "/" .. name .. ".json")
end

-- The decoded text when it is a config of the Atlas script itself, else nil.
function Config.pastedAtlas(text)
    local decoded = AtlasFormat.decodeImport(text)
    return decoded and AtlasImport.isAtlas(decoded) and decoded or nil
end

-- { Settings, Groups }: see Configuration/AtlasImport.lua. Saves nothing.
function Config.convertAtlas(decoded)
    return AtlasImport.convert(decoded, data)
end

-- Saves converted settings as a new config, called `wanted` when that name is free and allowed, else
-- "Preset N". The loaded config stays. Returns ok, name or message.
function Config.addConverted(settings, wanted)
    local okName, name = Config.validateName(wanted)
    if not okName or Config.exists(name) then
        name = AtlasFormat.nextPresetName(Config.exists)
    end
    local json, err = Util.jsonEncode(AtlasFormat.encode(settings, nil))
    if not json then
        return false, err
    end
    local ok, writeErr = writeConfigFile(name, json)
    if not ok then
        return false, tostring(writeErr)
    end
    return true, name
end

-------------------------------------------------------------------------------
-- Autoload (per player): AtlasX/autoload-<player>.json
-------------------------------------------------------------------------------

-- Returns the autoload config for `playerName`, or nil when none is set or
-- the stored name is not a valid config name (hand-edited file).
function Config.getAutoload(playerName)
    local ok, content = FileSystem.read(AtlasFormat.autoloadPath(playerName))
    if ok then
        local name = AtlasFormat.parseAutoload(content)
        if not name then
            Logger.warn("Ignoring invalid autoload file for " .. tostring(playerName))
        end
        return name
    end
    return nil
end

-- configName nil clears the autoload.
function Config.setAutoload(playerName, configName)
    if type(playerName) ~= "string" or playerName == "" then
        return false, "Invalid username"
    end
    local path = AtlasFormat.autoloadPath(playerName)
    if configName == nil then
        if FileSystem.exists(path) then
            return FileSystem.delete(path)
        end
        return true
    end
    local okName, cleanName = Config.validateName(configName)
    if not okName then
        return false, cleanName
    end
    return FileSystem.write(path, AtlasFormat.autoloadContent(cleanName), false)
end

-------------------------------------------------------------------------------
-- Startup
-------------------------------------------------------------------------------

-- The settings only ToT Hub has, from the "atlasx" block of the config the
-- other script has loaded for `playerName` (read only, once). Returns a
-- settings table or nil.
local function sharedExtras(playerName)
    local okAuto, autoload = FileSystem.read("atlas-" .. tostring(playerName) .. ".json")
    local name = okAuto and AtlasFormat.parseAutoload(autoload) or nil
    if not name then
        return nil
    end
    local decoded = readConfigFile(SHARED_FOLDER .. "/" .. name .. ".json")
    local extras = decoded and decoded[AtlasFormat.EXTRA_KEY]
    if type(extras) == "table" then
        return Util.merge(Defaults, extras)
    end
    return nil
end

-- Called once by the bootstrap before the UI is built.
function Config.initialize(playerName)
    destroyed = false
    FileSystem.ensureFolder(AtlasFormat.Folder)
    if not syncing then
        syncing = true
        task.spawn(function()
            while not destroyed do
                task.wait(SYNC_EVERY)
                if not destroyed and Pacer.isComplete() then
                    local ok, err = pcall(Config.sync)
                    if not ok then
                        Logger.warn("Config sync failed: " .. tostring(err))
                    end
                end
            end
            syncing = false
        end)
    end
    BetaStart.run(playerName, AtlasFormat.parseAutoload, Config.DEFAULT_NAME)
    local name = Config.getAutoload(playerName)
    if not name then
        local old = not Config.exists(Config.DEFAULT_NAME) and Config.exists(OLD_DEFAULT_NAME)
        name = old and OLD_DEFAULT_NAME or Config.DEFAULT_NAME
    end
    if Config.exists(name) or FileSystem.exists(backupPath(name)) then
        local ok, err = Config.load(name)
        if ok then
            Logger.info("Loaded config " .. name)
            return
        end
        Logger.warn("Could not load config " .. name .. ": " .. tostring(err))
    end
    -- First start with a config of its own: ToT Hub's own extras once, the rest defaults.
    currentName = name
    base = {}
    local extras = sharedExtras(playerName)
    if extras then
        Config.apply(extras)
        Logger.info("New config " .. name .. " (ToT Hub's own settings copied once)")
    else
        Logger.info("New config " .. name)
    end
    shared, seen = Util.deepCopy(data), nil
    -- Write the new config once startup has finished, so it can be listed,
    -- loaded again and autoloaded even if no setting is changed.
    Pacer.onComplete(function()
        if not destroyed and currentName == name and not Config.exists(name) then
            Config.save()
        end
    end)
end

-- Final save + stop all saving (unload).
function Config.shutdown()
    if Pacer.isComplete() then
        Config.save()
    end
    destroyed = true
    table.clear(listeners)
    table.clear(anyListeners)
end

return Config
