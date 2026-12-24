--[[
    Game/GameSettings.lua
    The game's own settings menu (Pollen Text, Hide Other Bees ...), set the way the menu does it:
    in the client's stat cache, which the game's drawing code reads, and on the server.

        GameSettings.hold("lite", "PollenPopUps", false)
        GameSettings.release("lite", "PollenPopUps")      -- the player's own choice again

    More than one feature may hold a setting; the player's choice comes back when the last one lets
    go. The server keeps these settings, so a client that was closed or kicked meanwhile starts with
    ours: what the player had before is remembered in the account's own file (misc.settingsbefore).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local TaskManager = require("Core/TaskManager")
local GameModules = require("Game/GameModules")
local Remotes = require("Game/Remotes")

local GameSettings = {}

-- What the game goes by while a setting was never touched.
local UNSET = { PollenPopUps = true, HideOtherBees = false }

local BEFORE = "misc.settingsbefore"

local holders = {} -- setting -> { { owner, value }, ... }, the last one counts

local function settings()
    local stats = GameModules.stats()
    local list = stats and stats.Settings
    return type(list) == "table" and list or nil
end

local function write(name, value)
    local list = settings()
    if list then
        list[name] = value
    end
    Remotes.event("PlayerSettingsEvent", name, value)
end

function GameSettings.get(name)
    local list = settings()
    local value = list and list[name]
    if value == nil then
        return UNSET[name]
    end
    return value
end

local function setBefore(name, value)
    local before = table.clone(Config.get(BEFORE) or {})
    before[name] = value
    Config.set(BEFORE, before)
end

-- Sets it now, or as soon as the game has loaded the player's settings.
local function apply(name)
    local task_ = "gamesettings." .. name
    TaskManager:Cancel(task_)
    local function try()
        local held = holders[name] and holders[name][#holders[name]]
        if not held then
            return true
        elseif not settings() then
            return false
        end
        if (Config.get(BEFORE) or {})[name] == nil then
            setBefore(name, GameSettings.get(name))
        end
        if GameSettings.get(name) ~= held.value then
            write(name, held.value)
        end
        return true
    end
    if not try() then
        TaskManager:Loop(task_, 2, function()
            return not try()
        end)
    end
end

function GameSettings.hold(owner, name, value)
    local list = holders[name] or {}
    holders[name] = list
    for index, held in ipairs(list) do
        if held.owner == owner then
            table.remove(list, index)
            break
        end
    end
    table.insert(list, { owner = owner, value = value })
    apply(name)
end

function GameSettings.release(owner, name)
    local list = holders[name]
    for index, held in ipairs(list or {}) do
        if held.owner == owner then
            table.remove(list, index)
            if #list > 0 then
                apply(name)
                return
            end
            holders[name] = nil
            local before = (Config.get(BEFORE) or {})[name]
            if before ~= nil then
                setBefore(name, nil)
                if GameSettings.get(name) ~= before then
                    write(name, before)
                end
            end
            return
        end
    end
end

return GameSettings
