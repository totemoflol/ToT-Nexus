--[[
    UI/Preferences.lua
    Connects the window to its settings (`ui.*` and Lite Mode): theme, size, scale, place, keys,
    toggle button, messages. The controls for them are in Settings.

        local window = Library.new(Preferences.windowOptions())   -- applies the theme first, so the
                                                                  -- window is built in it
        Preferences.attach(window)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Anonymous = require("Features/Misc/Anonymous")
local Binder = require("Features/Binder")
local Config = require("Configuration/ConfigManager")
local GameMenu = require("Game/GameMenu")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")
local Logo = require("UI/Logo")
local Notify = require("UI/Notify")
local Player = require("Game/Player")
local Stats = require("Features/Home/Stats")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")
local Util = require("Core/Util")

local Preferences = {}

local PLACES = { window = "ui.windowplace", button = "ui.buttonspot" }

-- What the window remembers: the folders you opened or closed (folders you never touched keep the
-- default the tab gives them) and where the window and its button are. Not the tab: it opens on Home.
local State = {}

function State.get(kind, key)
    if kind == "place" then
        return Config.get(PLACES[key])
    end
    local folders = Config.get("ui.folders")
    local stored = type(folders) == "table" and folders[key] or nil
    if stored == "closed" then
        return true
    elseif stored == "open" then
        return false
    end
    return nil
end

function State.set(kind, key, value)
    if kind == "place" then
        Config.set(PLACES[key], value)
    elseif kind == "folder" then
        local folders = Util.deepCopy(Config.get("ui.folders") or {})
        folders[key] = value and "closed" or "open"
        Config.set("ui.folders", folders)
    end
end

function Preferences.windowOptions()
    Logger.debugEnabled = Config.get("ui.debuglog") == true
    Logo.Still = Config.get("special.lite") == true
    local theme = Config.get("ui.theme")
    if Theme.Aliases[theme] then -- renamed since it was saved
        theme = Theme.Aliases[theme]
        Config.set("ui.theme", theme)
    end
    Theme.apply(theme)
    local width, height = tonumber(Config.get("ui.width")), tonumber(Config.get("ui.height"))
    if width == 620 and height == 400 then
        width, height = nil, nil -- the default size of the first versions
    end
    return {
        Title = Info.Name,
        Version = Info.Version,
        State = State,
        Size = width and height and Vector2.new(width, height) or nil,
        Scale = (tonumber(Config.get("ui.scale")) or 100) / 100,
    }
end

function Preferences.attach(window)
    -- An icon that is no longer offered goes back to the badge.
    if not table.find(Logo.Icons, Config.get("ui.toggleicon")) then
        Config.set("ui.toggleicon", Logo.Icons[1])
    end
    window.OnResized = function(size)
        Config.set("ui.width", math.floor(size.X))
        Config.set("ui.height", math.floor(size.Y))
    end

    Anonymous.cover(window.Gui)
    Anonymous.cover(window.Hud)

    Binder.watch("ui.theme", Theme.apply)
    local function updateBackground()
        window.Backdrop:SetAnimated(Config.get("ui.animatedbg") ~= false and not Config.get("special.lite"))
    end
    Binder.watch("ui.animatedbg", updateBackground)
    Binder.watch("special.lite", function(enabled)
        window:SetLite(enabled == true)
        updateBackground()
    end)
    Binder.watch("ui.scale", function(scale)
        window:SetUserScale((tonumber(scale) or 100) / 100)
    end)
    Binder.watch("ui.toggleicon", function(name)
        window:SetToggleIcon(name)
    end)
    Binder.watch("ui.mobilebutton", function(visible)
        window:SetToggleButtonVisible(visible ~= false)
    end)
    TaskManager:Loop("ui.gamemenu", 0.25, function()
        window.Toggle:SetTaken(GameMenu.width())
    end)
    window.Pill.Detail = function()
        return ("%s / h   Bag %d%%"):format(Util.formatNumber(Stats.honeyPerHour()), math.floor(Player.pollenPercent()))
    end
    Binder.watch("ui.ministatus", function(enabled)
        window.Pill:SetEnabled(enabled ~= false)
    end)
    Binder.watch("ui.showmissing", function(show)
        window:SetShowMissing(show ~= false)
    end)
    Binder.watch("ui.notifications", function(enabled)
        Notify.setEnabled(enabled ~= false)
    end)
    Binder.watch("ui.debuglog", function(enabled)
        Logger.debugEnabled = enabled == true
    end)
    Binder.watch("ui.togglekey", function(key)
        if not window:SetToggleKey(key) then
            Logger.warn("Unknown key '" .. tostring(key) .. "' (use names like RightShift, LeftControl, K)")
        end
    end)
    Binder.watch("ui.stopkey", function(key)
        if not window:SetStopKey(key) then
            Logger.warn("Unknown key '" .. tostring(key) .. "' for Stop Everything (use names like F6, P, or None)")
        end
    end)
end

return Preferences
