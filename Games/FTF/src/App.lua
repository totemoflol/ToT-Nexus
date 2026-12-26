--[[
    App.lua
    Starts the script: settings, window, features, tabs, the look for new versions. Returns the handle that
    Main.lua keeps in getgenv().ToTFleeFacility.

        launcher = { status = function(text) end, run = Main.lua's run, update = { From, Hidden, Minimized } or nil }
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Alerts = require("Features/Alerts")
local Autofarm = require("Features/Autofarm")
local AntiAfk = require("Features/AntiAfk")
local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Esp = require("Features/Esp")
local Facility = require("Game/Facility")
local Info = require("Configuration/Info")
local Library = require("UI/Library")
local Lighting = require("Features/Lighting")
local Logger = require("Core/Logger")
local Movement = require("Features/Movement")
local NavLinks = require("Game/NavLinks")
local Notify = require("UI/Notify")
local Pacer = require("Loading/Pacer")
local SkillCheck = require("Features/SkillCheck")
local Travel = require("Features/Travel")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")
local VersionWatch = require("Loading/VersionWatch")

local UserInputService = game:GetService("UserInputService")

local PLACES = { window = "ui.windowplace", button = "ui.buttonspot" }
local TABS = { "Home", "Autofarm", "Survivor", "Visuals", "Settings" }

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

-- What goes into the title bar and beside the round button.
local function status()
    local round = Facility.round()
    if Config.get("farm.enabled") then
        return "Autofarm: " .. Autofarm.status, round.active and "run" or "idle"
    end
    local text = round.status and round.status ~= "" and round.status or "In the lobby"
    if round.active and round.computersLeft and round.computersLeft > 0 then
        text = ("%s  -  %d computers left"):format(text, round.computersLeft)
    end
    return text, round.active and "run" or "idle"
end

return function(launcher)
    local update = launcher.update or {}
    Config.load()
    Theme.apply(Config.get("ui.theme"))
    local width, height = Config.get("ui.width"), Config.get("ui.height")
    local window = Library.new({
        Title = Info.Name,
        Version = Info.Version,
        GuiName = "ToTFleeFacility",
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

    local app = {}
    local watch = VersionWatch.new({
        Number = Info.Version,
        VersionFile = Info.VersionFile,
        Build = Info.Build,
        BadKey = "ToTFleeFacilityBadVersion",
        Say = Logger.info,
        -- not while the timing check is on the screen, nor in danger
        Ready = function(waited)
            if app.updateNow then
                return true
            end -- always on (owner, 2026-12-25: no way to turn it off; a saved "ui.autoupdate" = false is ignored)
            local timing = Facility.timing(game:GetService("Players").LocalPlayer)
            if timing and timing.circle.Visible then
                return false
            end
            -- not while down, lifted or with the beast close (seen live: an update in the middle of a chase), 3 min at most
            return not Autofarm.unsafe() or (waited or 0) > 180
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
        Esp.stop()
        Autofarm.setEnabled(false)
        SkillCheck.setEnabled(false)
        Movement.stop()
        Lighting.setEnabled(false)
        AntiAfk.setEnabled(false)
        TaskManager:CancelAll()
        Travel.land() -- a flight or a hover of a cancelled thread
        NavLinks.clear()
        Config.shutdown()
        window:Destroy()
        Env.removeGuis()
    end

    for _, name in ipairs(TABS) do
        local ok, wrong = xpcall(require("Tabs/" .. name), debug.traceback, window, app)
        if not ok then
            Logger.error(name .. ": " .. tostring(wrong))
        end
    end
    local last = window.TabsByName[Config.get("ui.lasttab")]
    if last then
        last:Select()
    end

    -- features follow their settings
    for _, flag in ipairs(Esp.KINDS) do
        Config.watch(flag, function()
            if Esp.wanted() then
                Esp.start()
            else
                Esp.stop()
            end
        end)
    end
    Config.watch("esp.tracers", Esp.setTracers)
    -- the autofarm needs the timing check answered, also with Auto Skill Check off
    local function skill()
        SkillCheck.setEnabled(Config.get("skill.enabled") or Config.get("farm.enabled"))
    end
    Config.watch("skill.enabled", skill)
    Config.watch("farm.enabled", function(on)
        skill()
        Autofarm.setEnabled(on)
    end)
    for _, flag in ipairs({ "move.walkspeed", "farm.enabled", "farm.antislow" }) do
        Config.watch(flag, Movement.refresh)
    end
    Config.watch("world.fullbright", Lighting.setEnabled)
    Config.watch("misc.antiafk", AntiAfk.setEnabled)
    Alerts.start()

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
    -- Autofarm Key (`farm.key`, a KeyCode name or "None"): switches the Autofarm, not while typing in a chat or a box.
    TaskManager:Add("farm.key", UserInputService.InputBegan:Connect(function(input, typing)
        local name = Config.get("farm.key")
        if typing or UserInputService:GetFocusedTextBox() or type(name) ~= "string" or name == "None" then
            return
        end
        if input.KeyCode.Name == name then
            local on = not Config.get("farm.enabled")
            Config.set("farm.enabled", on)
            window:Notify(Info.Name, on and "Autofarm on" or "Autofarm off", 2)
        end
    end))
    window.Pill.Detail = function()
        local reading = Alerts.reading
        return reading and ("beast " .. reading.short) or ""
    end
    Config.watch("ui.ministatus", function(on)
        window.Pill:SetEnabled(on)
    end)
    TaskManager:Loop("ui.status", 0.5, function()
        window:SetStatus(status())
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
        Esp = Esp,
        SkillCheck = SkillCheck,
        Autofarm = Autofarm,
        Travel = Travel,
        NavLinks = NavLinks,
        Stop = app.unload,
    }
end
