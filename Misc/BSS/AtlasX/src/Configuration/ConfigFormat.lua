--[[
    Configuration/ConfigFormat.lua
    How Atlas X saves its settings. Atlas X keeps its own configs and shares
    nothing with other scripts: nothing is read from or written to another
    script's folders or files.

        AtlasX/configs/<name>.json         one config
        AtlasX/autoload-<player>.json      the config that loads for a player
                                           ("<name>.json")

    A config file is { "version": 1, "settings": { <category>: { <key>: value } } }
    where "settings" has the same shape as Configuration/Defaults.lua.
    Older Atlas X profiles are the bare settings table without the wrapper
    and are still read.

    Importing (Config tab) accepts only text in this wrapper form, so a
    config from another script is refused instead of half-applying.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")
local Util = require("Core/Util")

local ConfigFormat = {}

ConfigFormat.Folder = Info.Folder .. "/configs"
ConfigFormat.MAX_NAME_LENGTH = 50
ConfigFormat.VERSION = 1

function ConfigFormat.configPath(name)
    return ConfigFormat.Folder .. "/" .. name .. ".json"
end

function ConfigFormat.autoloadPath(playerName)
    return Info.Folder .. "/autoload-" .. tostring(playerName) .. ".json"
end

-- A usable config name; also rejects characters a file name cannot hold.
function ConfigFormat.validateName(name)
    if type(name) ~= "string" then
        return false, "Invalid config name"
    end
    name = Util.trim(name)
    if name == "" or string.lower(name) == "default" then
        return false, "Invalid config name"
    end
    if #name > ConfigFormat.MAX_NAME_LENGTH then
        return false, "Config name too long"
    end
    if string.find(name, '[/\\:%*%?"<>|%c]') or string.find(name, "..", 1, true) or string.sub(name, 1, 1) == "." then
        return false, "Invalid config name"
    end
    return true, name
end

-- "Preset 1", "Preset 2", ... : the first name for which `exists(name)` is false.
function ConfigFormat.nextPresetName(exists)
    local index = 1
    while exists("Preset " .. index) do
        index += 1
    end
    return "Preset " .. index
end

-- Autoload file content ("Preset 1.json") -> config name, or nil.
function ConfigFormat.parseAutoload(content)
    if type(content) ~= "string" then
        return nil
    end
    local name = Util.trim(content)
    name = string.match(name, '^"(.*)"$') or name -- tolerate a JSON string
    name = string.gsub(name, "%.json$", "")
    local ok, clean = ConfigFormat.validateName(name)
    return ok and clean or nil
end

function ConfigFormat.autoloadContent(name)
    return name .. ".json"
end

-- Settings table -> the table that is written to a file.
function ConfigFormat.encode(settings)
    return { version = ConfigFormat.VERSION, settings = settings }
end

-- File table -> settings table (the wrapper form, or an older bare profile).
function ConfigFormat.decode(decoded)
    if type(decoded) == "table" and type(decoded.settings) == "table" then
        return decoded.settings
    end
    return decoded
end

-- Settings that never travel with a config: another player's webhook and
-- detection state stay out of imported text.
function ConfigFormat.stripImported(settings)
    settings.webhook = nil
    settings.detected = nil
    return settings
end

-- Import text -> the file table, or nil and a message. Only the wrapper form
-- (version + settings) is accepted.
function ConfigFormat.decodeImport(text)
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
    if type(decoded.settings) ~= "table" or tonumber(decoded.version) == nil then
        return nil, "Not an Atlas X config"
    end
    return decoded
end

return ConfigFormat
