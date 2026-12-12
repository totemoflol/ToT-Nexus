--[[
    Configuration/ConfigManager.lua
    Holds the live settings and manages saved config profiles.

    Settings are addressed by "category.key" paths (Flags):
        Config.get("autofarm.enabled")
        Config.set("autofarm.enabled", true)
        Config.onChanged("autofarm.enabled", function(value) ... end)

    Profiles live in <workspace>/AtlasX/configs/<name>.json. The profile that
    should load automatically for each player is stored in
    AtlasX/autoload.json (Atlas "config autoload toggle per player").

    Saving is blocked until Atlas X has finished loading (Pass 5 config
    protection): a crash or force-stop during startup can never leave a
    half-written config behind. Writes keep a .bak copy and are verified.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Defaults = require("Configuration/Defaults")
local Info = require("Configuration/Info")
local Util = require("Core/Util")
local Logger = require("Core/Logger")
local FileSystem = require("Core/FileSystem")
local Pacer = require("Loading/Pacer")

local Config = {}

local CONFIG_FOLDER = Info.Folder .. "/configs"
local AUTOLOAD_FILE = Info.Folder .. "/autoload.json"
local MAX_NAME_LENGTH = 30
local SAVE_DELAY = 1.5 -- seconds; batches rapid changes (slider drags) into one write

local data = Util.deepCopy(Defaults)
local listeners = {} -- path -> { callback, ... }
local anyListeners = {}
local currentName = "Default"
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

-- Fires listeners for every known path (used after a profile load so all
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
-- Profiles
-------------------------------------------------------------------------------

local function profilePath(name)
    return CONFIG_FOLDER .. "/" .. name .. ".json"
end

function Config.validateName(name)
    if type(name) ~= "string" then
        return false, "Invalid config name"
    end
    name = Util.trim(name)
    if name == "" or not string.match(name, "^[%w _%-]+$") then
        return false, "Invalid config name"
    end
    if #name > MAX_NAME_LENGTH then
        return false, "Config name too long"
    end
    return true, name
end

function Config.currentName()
    return currentName
end

function Config.list()
    local names = {}
    for _, file in ipairs(FileSystem.list(CONFIG_FOLDER, ".json")) do
        table.insert(names, (string.gsub(file, "%.json$", "")))
    end
    if not table.find(names, currentName) then
        table.insert(names, currentName)
        table.sort(names)
    end
    return names
end

function Config.encode()
    return Util.jsonEncode(data)
end

-- Writes the current settings to the active profile.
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
    local ok, writeErr = FileSystem.write(profilePath(currentName), json, true)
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

-- Replaces all settings with `values` merged over the defaults.
function Config.apply(values)
    data = Util.merge(Defaults, values)
    notifyAll()
end

function Config.load(name)
    local okName, cleanName = Config.validateName(name)
    if not okName then
        return false, cleanName
    end
    local path = profilePath(cleanName)
    local ok, content = FileSystem.read(path)
    if not ok and not FileSystem.exists(path .. ".bak") then
        return false, "Config not found"
    end
    local decoded, err = nil, "missing"
    if ok then
        decoded, err = Util.jsonDecode(content)
    end
    if type(decoded) ~= "table" then
        -- Fall back to the backup copy written before the last save.
        local okBackup, backup = FileSystem.read(path .. ".bak")
        decoded = okBackup and Util.jsonDecode(backup) or nil
        if type(decoded) ~= "table" then
            return false, "Invalid config data (" .. tostring(err) .. ")"
        end
        Logger.warn("Config " .. cleanName .. " was damaged; restored from backup")
    end
    currentName = cleanName
    Config.apply(decoded)
    return true
end

function Config.create(name)
    local okName, cleanName = Config.validateName(name)
    if not okName then
        return false, cleanName
    end
    currentName = cleanName
    local ok, err = Config.save(true)
    if not ok then
        return false, err
    end
    return true, cleanName
end

function Config.delete(name)
    -- Validate first: the name becomes a file path, so "../x" must never reach delfile.
    local okName, cleanName = Config.validateName(name)
    if not okName then
        return false, cleanName
    end
    if cleanName == currentName then
        return false, "Cannot delete currently loaded config"
    end
    if not FileSystem.exists(profilePath(cleanName)) then
        return false, "Config not found"
    end
    return FileSystem.delete(profilePath(cleanName))
end

function Config.resetToDefaults()
    Config.apply({})
    Config.scheduleSave()
end

-- Import from JSON text (clipboard / textbox).
function Config.import(json)
    local decoded, err = Util.jsonDecode(json)
    if type(decoded) ~= "table" then
        return false, "Invalid config data (" .. tostring(err) .. ")"
    end
    Config.apply(decoded)
    Config.scheduleSave()
    return true
end

-------------------------------------------------------------------------------
-- Autoload (per player)
-------------------------------------------------------------------------------

local function readAutoload()
    local ok, content = FileSystem.read(AUTOLOAD_FILE)
    local decoded = ok and Util.jsonDecode(content) or nil
    return type(decoded) == "table" and decoded or {}
end

-- Returns the autoload profile for `playerName`, or nil when none is set or
-- the stored name is not a valid profile name (hand-edited autoload.json).
function Config.getAutoload(playerName)
    local stored = readAutoload()[playerName]
    if stored == nil then
        return nil
    end
    local okName, cleanName = Config.validateName(stored)
    if not okName then
        Logger.warn("Ignoring invalid autoload profile for " .. tostring(playerName))
        return nil
    end
    return cleanName
end

-- profileName nil clears the autoload entry.
function Config.setAutoload(playerName, profileName)
    if profileName ~= nil then
        local okName, cleanName = Config.validateName(profileName)
        if not okName then
            return false, cleanName
        end
        profileName = cleanName
    end
    local map = readAutoload()
    map[playerName] = profileName
    local json = Util.jsonEncode(map)
    if not json then
        return false, "encode failed"
    end
    return FileSystem.write(AUTOLOAD_FILE, json, false)
end

-- Called once by the bootstrap before the UI is built.
function Config.initialize(playerName)
    destroyed = false
    FileSystem.ensureFolder(CONFIG_FOLDER)
    local profile = Config.getAutoload(playerName) or "Default"
    local path = profilePath(profile)
    if FileSystem.exists(path) or FileSystem.exists(path .. ".bak") then
        local ok, err = Config.load(profile)
        if ok then
            Logger.info("Loaded config " .. profile)
        else
            Logger.warn("Could not load config " .. profile .. ": " .. tostring(err))
        end
    else
        currentName = profile
    end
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
