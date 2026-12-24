--[[
    Loading/Updater.lua
    Keeps ToT Hub on the version GitHub has for its build (Info.VersionFile): Loading/VersionWatch looks, and
    the new build is started the way Reload does it, so the config is saved and the new copy goes on with the
    same one.

    It waits while the character does something a restart would spoil (it may farm, or stand), and while
    somebody is typing or choosing something in the window. After WAIT_MOST seconds it goes on anyway.

    When the new build does not start, Main.lua runs this copy again and puts the version into
    getgenv().AtlasXBadVersion. getgenv().AtlasXOptions = { AutoUpdate = false } before starting keeps a copy
    as it is.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local Runner = require("Features/Runner")
local Remotes = require("Game/Remotes")
local VersionWatch = require("Loading/VersionWatch")

local Updater = {}

local WAIT_MOST = 600
local HARMLESS = { Autofarm = true, ["Following player"] = true } -- jobs a restart may interrupt

local watch = nil
local without = "Looks for new versions once everything has loaded"

-- For Settings > ToT Hub.
function Updater.status()
    return watch and watch:Status() or without
end

-- Called once the start is over. launcher: see Loading/Bootstrap.lua.
function Updater.start(launcher, window)
    if launcher.autoUpdate == false or launcher.source == "local" then
        without = "Automatic updates are off for this copy"
        return
    end
    watch = VersionWatch.new({
        Number = Info.Number,
        VersionFile = Info.VersionFile,
        Build = Info.File,
        BadKey = "AtlasXBadVersion",
        Say = Logger.info,
        Ready = function(waited)
            if not Remotes.connected() then
                return false -- joining again brings the new version anyway
            end
            local job = Runner.current()
            return waited >= WAIT_MOST or (job == nil or HARMLESS[job.Name] == true)
                and (window.OverlayPanel == nil or not window.Visible)
                and Services.UserInputService:GetFocusedTextBox() == nil
        end,
        Start = function(chunk)
            Env.globals().AtlasXUpdate = {
                From = Info.Number,
                Hidden = not window.Visible,
                Minimized = window.Minimized,
                Paused = Runner.isPaused(),
                Previous = launcher.reload, -- runs again if the new one does not start
            }
            Env.restoreRights()
            task.defer(chunk) -- on a thread of its own: it ends every thread of this copy first
        end,
    })
    TaskManager:Spawn("updater", function()
        watch:Run()
    end)
end

return Updater
