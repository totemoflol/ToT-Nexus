--[[
    Configuration/ConfigManager.lua
    Holds the live settings and manages saved configs.

    Settings are addressed by "category.key" paths (Flags):
        Config.get("autofarm.enabled")
        Config.set("autofarm.enabled", true)
        Config.onChanged("autofarm.enabled", function(value) ... end)

    Configs use the same file format as Atlas (Configuration/AtlasFormat.lua)
    but are saved only in Atlas X's own place:
        AtlasX/configs/<name>.json         one config
        AtlasX/autoload-<player>.json      the config that loads for a player
    Nothing is read from or written to another script's folders. An Atlas
    config can still be imported (Config tab > Import Config, pasted text);
    it becomes a new preset here. Settings Atlas X has no key for are kept in
    the file unchanged, and Atlas X settings Atlas has no key for are kept in
    the file's "atlasx" block, so a config exported from here also imports
    into Atlas.

    The first time Atlas X starts without a config of its own, the settings
    that only Atlas X has (theme, toggle icon, Lite Mode ...) are copied
    once from the "atlasx" block of the config that script had loaded; its
    other settings are not taken over.

    Saving is blocked until Atlas X has finished loading (Pass 5 config
    protection): a crash or force-stop during startup can never leave a
    half-written config behind. Before each write the previous file is kept
    as AtlasX/backups/<name>.json.bak, and the write is verified.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Defaults = require("Configuration/Defaults")
local AtlasFormat = require("Configuration/AtlasFormat")
local Info = require("Configuration/Info")
local Util = require("Core/Util")
local Logger = require("Core/Logger")
local FileSystem = require("Core/FileSystem")
local Pacer = require("Loading/Pacer")

local Config = {}

local BACKUP_FOLDER = Info.Folder .. "/backups"
local SHARED_FOLDER = "atlas" -- the other script's folder: read once for the first start, never written
Config.DEFAULT_NAME = "Atlas X" -- used when the player has no autoload
local SAVE_DELAY = 1.5 -- seconds; batches rapid changes (slider drags) into one write

local data = Util.deepCopy(Defaults)
local base = {} -- the Atlas file the settings came from (Atlas-only keys are written back)
local listeners = {} -- path -> { callback, ... }
local anyListeners = {}
local currentName = Config.DEFAULT_NAME
local autosave = true
local saveScheduled = false
local destroyed = false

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
    Util.setPath(data, path, Util.deepCopy(value))
    notify(path, value)
    Config.scheduleSave()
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
    local json, err = Config.encode()
    if not json then
        return false, err
    end
    local ok, writeErr = writeConfigFile(currentName, json)
    if not ok then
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

-- Replaces all settings with `values` (Atlas X schema) merged over the defaults.
-- Older Atlas X versions saved vars.tweenspeed in studs/s (default 70).
-- Atlas's scale is 1-12 and Atlas never keeps a value above 12 unless
-- _G.unlocktween is set, so a bigger value is an old Atlas X speed.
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

-- Older Atlas X versions kept the seconds to farm on after a full bag in convert.waitBeforeConverting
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

function Config.apply(values)
    if type(values) == "table" then
        values = Util.deepCopy(values)
        migrateConvertWait(values) -- before the merge: a number where the default is a boolean would be dropped
    end
    data = Util.merge(Defaults, values)
    migrateTweenSpeed(data)
    notifyAll()
end

-- Applies a decoded config file: Atlas format, or a legacy Atlas X profile.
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

-- A new "Preset N" made from the Atlas X defaults. The current config stays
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
    Config.apply({})
    Config.scheduleSave()
end

--[[
    Import JSON text (clipboard / textbox) as a new "Preset N" config. Accepts
    configs in the Atlas format (Atlas X's own exports and Atlas configs) and
    older Atlas X profiles. It is saved in Atlas X's own folder; the current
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

-- The settings only Atlas X has, from the "atlasx" block of the config the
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
    local name = Config.getAutoload(playerName) or Config.DEFAULT_NAME
    if Config.exists(name) or FileSystem.exists(backupPath(name)) then
        local ok, err = Config.load(name)
        if ok then
            Logger.info("Loaded config " .. name)
            return
        end
        Logger.warn("Could not load config " .. name .. ": " .. tostring(err))
    end
    -- First start with a config of its own: Atlas X's own extras once, the rest defaults.
    currentName = name
    base = {}
    local extras = sharedExtras(playerName)
    if extras then
        Config.apply(extras)
        Logger.info("New config " .. name .. " (Atlas X's own settings copied once)")
    else
        Logger.info("New config " .. name)
    end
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
