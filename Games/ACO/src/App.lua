--[[
    App.lua
    Starts the script: settings, window, autopilot, tabs, the look for new versions. Returns the handle that
    Main.lua keeps in getgenv().ToTCloneObby.

        launcher = { status = function(text) end, run = Main.lua's run, update = { From, Hidden, Minimized } or nil }
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Info = require("Configuration/Info")
local Library = require("UI/Library")
local Logger = require("Core/Logger")
local Notify = require("UI/Notify")
local Pacer = require("Loading/Pacer")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")
local Util = require("Core/Util")
local VersionWatch = require("Loading/VersionWatch")

local PLACES = { window = "ui.windowplace", button = "ui.buttonspot" }
local TABS = { "Home", "Autopilot", "Settings" }
local WAIT_MOST = 60 -- s a new version waits for the end of a run

-- What the window remembers (UI/Library.lua).
local State = {}
function State.get(kind, key: string?)
    if kind == "tab" then
        return Config.get("ui.lasttab")
    elseif kind == "place" then
        return Config.get(PLACES[key])
    end
    local stored = Config.get("ui.folders")[key]
    if stored == nil then
        return nil
    end
    return stored == "closed"
end
function State.set(kind, key, value)
    if kind == "tab" then
        Config.set("ui.lasttab", value)
    elseif kind == "place" then
        Config.set(PLACES[key], value)
    else
        local folders = table.clone(Config.get("ui.folders"))
        folders[key] = value and "closed" or "open"
        Config.set("ui.folders", folders)
    end
end

return function(launcher)
    local update = launcher.update or {}
    Config.load()
    Theme.apply(Config.get("ui.theme"))
    local width, height = Config.get("ui.width"), Config.get("ui.height")
    local window = Library.new({
        Title = Info.Name,
        Version = Info.Version,
        GuiName = "ToTCloneObby",
        State = State,
        Size = width > 0 and Vector2.new(width, height) or nil,
        Scale = Config.get("ui.scale") / 100,
    })
    window.OnResized = function(size)
        Config.set("ui.width", math.floor(size.X))
        Config.set("ui.height", math.floor(size.Y))
    end
    if update.Hidden then -- as it was before the update
        window:SetVisible(false)
    elseif update.Minimized then
        window:SetMinimized(true)
    end

    launcher.status("Reading the game")
    -- the game's modules are read by a thread of their own: they can take away the rights to draw
    local brain, problem
    task.spawn(function()
        local ok, result = pcall(function()
            return require("Game/Brain")(Config.group("auto"))
        end)
        if ok then
            brain = result
        else
            problem = tostring(result)
        end
    end)
    local limit = os.clock() + 30
    while not brain and not problem and os.clock() < limit do
        task.wait()
    end
    if not brain then
        window:Destroy()
        Env.removeGuis()
        error("The game could not be read: " .. (problem or "it took too long"), 0)
    end

    local runs = 0 -- finished when a new version was there
    local app = {}
    local watch = VersionWatch.new({
        Number = Info.Version,
        VersionFile = Info.VersionFile,
        Build = Info.Build,
        BadKey = "ToTCloneObbyBadVersion",
        Say = Logger.info,
        Ready = function(waited)
            if waited < 0.1 then
                runs = brain.info.runs
            end
            if app.updateNow then
                return true
            elseif not Config.get("ui.autoupdate") then
                return false -- Settings > Update Now starts it
            end
            return not Config.get("auto.run") or brain.info.runs > runs or waited >= WAIT_MOST
        end,
        Handover = function()
            return { Hidden = not window.Visible, Minimized = window.Minimized }
        end,
        Again = launcher.run,
    })

    local closed = false
    app.watch = watch
    function app.unload()
        if closed then
            return
        end
        closed = true
        brain.stop()
        TaskManager:CancelAll()
        Config.shutdown()
        window:Destroy()
        Env.removeGuis()
    end

    for _, name in ipairs(TABS) do
        local ok, wrong = xpcall(require("Tabs/" .. name), debug.traceback, window, brain, app)
        if not ok then
            Logger.error(name .. ": " .. tostring(wrong))
        end
    end
    local last = window.TabsByName[Config.get("ui.lasttab")]
    if last then
        last:Select()
    end

    Config.watch("ui.theme", Theme.apply)
    Config.watch("ui.animatedbg", function(on)
        window.Backdrop:SetAnimated(on)
    end)
    Config.watch("ui.toggleicon", function(name)
        window:SetToggleIcon(name)
    end)
    Config.watch("ui.scale", function(scale)
        window:SetUserScale(scale / 100)
    end)
    Config.watch("ui.togglekey", function(key)
        window:SetToggleKey(key)
    end)
    Config.watch("ui.notifications", Notify.setEnabled)
    window.Pill.Detail = function()
        return ("%s / s   %d runs"):format(Util.formatNumber(brain.info.perSecond), brain.info.runs)
    end
    Config.watch("ui.ministatus", function(on)
        window.Pill:SetEnabled(on)
    end)
    TaskManager:Loop("ui.status", 0.3, function()
        window:SetStatus(brain.info.status, brain.info.kind)
    end)
    Pacer.complete()
    if update.From and update.From ~= Info.Version then
        Logger.info(("Updated from version %s to %s"):format(update.From, Info.Version))
        window:Notify(Info.Name, ("Updated to version %s"):format(Info.Version), 6)
    end
    TaskManager:Spawn("updater", function()
        watch:Run()
    end)

    return {
        Version = Info.Version,
        Config = Config,
        Logger = Logger,
        Window = window,
        Brain = brain,
        Stop = app.unload,
    }
end
