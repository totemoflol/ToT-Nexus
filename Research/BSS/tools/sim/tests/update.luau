-- A copy that runs, and what GitHub has (src/Loading/Updater.lua, Main.lua). CASE = its name; BETA: the test build.
SIM.layoutEvery = 0
DIST = true
local ROOT = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/"
-- each build has its own number
local BUNDLE, OTHER_BUNDLE = ROOT .. (BETA and "Test" or "dist") .. "/ToTHub.lua", ROOT .. (BETA and "dist" or "Test") .. "/ToTHub.lua"
local VERSION, OTHER_VERSION = ROOT .. "src/Configuration/Version.lua", ROOT .. "Test/Version.lua"
if BETA then
    VERSION, OTHER_VERSION = OTHER_VERSION, VERSION
end
local GOOD = "99.0.1"
local plain, asked = SIM.http, {}
local current = plain[BUNDLE]
local number = current:match("^%-%- ToT Hub ([%d%.]+),")
SIM.http = setmetatable({}, {
    __index = function(_, url)
        asked[url] = (asked[url] or 0) + 1
        return plain[url]
    end,
    __newindex = plain,
})

-- the build that runs, with another number
local function numbered(version)
    return (current:gsub(number:gsub("%.", "%%."), version))
end
local function announce(version, bundle)
    plain[VERSION] = plain[VERSION]:gsub('return "[%d%.]+"', 'return "' .. version .. '"')
    plain[BUNDLE] = bundle or plain[BUNDLE]
end
local function minutes(count)
    SIM.run(count * 60, 1 / 10)
end
local function running()
    local handle = getgenv().AtlasX
    return handle and not handle.Loading and handle.Version:match("^[%d%.]+") or "nothing"
end
local function windows()
    return select(2, SIM.guis():gsub("AtlasX%f[^%w]", ""))
end

local CASES = {}

function CASES.same()
    minutes(30)
    SIM.check("it goes on", running() == number and not SIM.logged("Unloading"))
    SIM.print("asked", asked[VERSION])
    SIM.check("one small file every five minutes", asked[VERSION] >= 5 and asked[VERSION] <= 7 and asked[BUNDLE] == nil)
    SIM.check("Settings says so", SIM.require("Loading/Updater").status():find("Up to date", 1, true) ~= nil)
end

-- the number is there minutes before the build, as GitHub's copies age on their own
function CASES.new()
    local config = SIM.settings("autofarm.field1=Rose Field;ui.theme=Galaxy;vars.walkspeed=61;autofarm.enabled=true")
    local tab = SIM.window().TabsByName.Quests
    tab:Select(true)
    SIM.window().State.set("tab", "selected", "Quests")
    SIM.run(4)
    local connections, name = STAT.connected, config.currentName()
    local files = FILESYS["AtlasX/configs/" .. name .. ".json"]
    local first = getgenv().AtlasX
    announce(GOOD)
    minutes(6)
    SIM.check("the build is not out yet: it goes on", getgenv().AtlasX == first and SIM.logged("still hands out") ~= nil)
    SIM.print("bundles asked for", asked[BUNDLE])
    SIM.check("and asks for it a few times only", asked[BUNDLE] >= 1 and asked[BUNDLE] <= 5)
    announce(GOOD, numbered(GOOD))
    minutes(6)
    local handle = getgenv().AtlasX
    SIM.check("the new version runs", running() == GOOD and handle ~= first)
    SIM.check("...and says so", SIM.logged("Updated from version " .. number .. " to " .. GOOD) ~= nil and SIM.window().Version:find(GOOD, 1, true) ~= nil)
    SIM.check("one window", windows() == 1)
    SIM.print("connections", connections, STAT.connected)
    SIM.check("nothing of the old one is left", math.abs(STAT.connected - connections) <= 40)
    local now = handle.Config
    SIM.check("the same config, as it was", now.currentName() == name and now.get("autofarm.field1") == "Rose Field"
        and now.get("ui.theme") == "Galaxy" and now.get("vars.walkspeed") == 61 and FILESYS["AtlasX/configs/" .. name .. ".json"] == files)
    SIM.check("it opens on Home", SIM.window().SelectedTab.Name == "Home")
    SIM.check("on the screen, and at work", SIM.window().Visible and not SIM.require("Features/Runner").isPaused())
    SIM.check("nothing is handed on for good", getgenv().AtlasXUpdate == nil and getgenv().AtlasXBadVersion == nil)
    minutes(20)
    SIM.check("and stays", getgenv().AtlasX == handle)
end

-- the test build gets something new: the normal one goes on, and the other way round
function CASES.other()
    plain[OTHER_VERSION] = plain[OTHER_VERSION]:gsub('return "[%d%.]+"', 'return "' .. GOOD .. '"')
    plain[OTHER_BUNDLE] = plain[OTHER_BUNDLE]:gsub(number:gsub("%.", "%%."), GOOD, 1)
    minutes(20)
    SIM.check("another build's version is not ours", running() == number and asked[OTHER_VERSION] == nil and asked[BUNDLE] == nil and asked[VERSION] >= 3)
end

-- a hidden window stays hidden, Stop Everything stays on
function CASES.quiet()
    SIM.window():SetVisible(false)
    SIM.require("Features/Runner").setPaused(true)
    announce(GOOD, numbered(GOOD))
    minutes(6)
    SIM.check("the new version runs", running() == GOOD)
    SIM.check("hidden and stopped, as before", not SIM.window().Visible and SIM.require("Features/Runner").isPaused())
end

-- it waits for a job a restart would spoil, but not for ever
function CASES.busy()
    local Runner = SIM.require("Features/Runner")
    local busy = true
    Runner.register({
        Name = "Memory Match",
        Priority = 500,
        Ready = function()
            return busy
        end,
        Run = function()
            while busy do
                task.wait(0.1)
            end
        end,
    })
    SIM.run(1)
    announce(GOOD, numbered(GOOD))
    minutes(6)
    SIM.check("a game is on: it waits", running() == number and SIM.require("Loading/Updater").status():find("ready", 1, true) ~= nil)
    if FOREVER then
        minutes(6)
        SIM.check("after ten minutes it goes on anyway", running() == GOOD)
        return
    end
    busy = false
    SIM.run(8)
    SIM.check("then at once", running() == GOOD)
end

function CASES.typing()
    local box = SIM.find(SIM.window().Gui, function(object)
        return object:IsA("TextBox")
    end)
    box:CaptureFocus()
    announce(GOOD, numbered(GOOD))
    minutes(6)
    SIM.check("somebody is typing: it waits", running() == number)
    box:ReleaseFocus()
    SIM.run(8)
    SIM.check("then it goes on", running() == GOOD)
end

-- a build that is no Lua, and one that breaks while it starts
function CASES.broken()
    announce(GOOD, BREAKS == "compile" and "-- ToT Hub " .. GOOD .. ", oops\nlocal function (" or (function()
        local text = numbered(GOOD)
        local _, last = text:find('BUNDLED_MODULES["Loading/Bootstrap"] = function(...)', 1, true)
        return text:sub(1, last) .. ' Instance.new("Frame").NoSuchProperty = 1 ' .. text:sub(last + 1)
    end)())
    minutes(8)
    SIM.check("the version before goes on", running() == number and windows() == 1)
    if BREAKS ~= "compile" then
        SIM.check("the reason is kept", tostring(FILESYS["AtlasX/start-error.txt"]):find("NoSuchProperty", 1, true) ~= nil)
    end
    local handle = getgenv().AtlasX
    minutes(25)
    SIM.print("bundles asked for", asked[BUNDLE])
    SIM.check("it is not tried again", asked[BUNDLE] == 1 and getgenv().AtlasX == handle)
    announce("99.0.2", numbered("99.0.2"))
    minutes(7)
    SIM.check("the next one is", running() == "99.0.2" and windows() == 1)
end

-- a lower number can be an old copy; when it stays, it is meant
function CASES.older()
    announce("0.0.1", numbered("0.0.1"))
    minutes(13)
    SIM.check("not at once", running() == number and asked[BUNDLE] == nil)
    minutes(12)
    SIM.check("after a quarter of an hour", running() == "0.0.1")
end

function CASES.off()
    announce(GOOD, numbered(GOOD))
    minutes(20)
    SIM.check("switched off: it never asks", running() == number and asked[VERSION] == nil and asked[BUNDLE] == nil)
end

-- what another account on the device found counts too
function CASES.shared()
    FILESYS[(BETA and "AtlasXBeta" or "AtlasX") .. "/cache/version.json"] = '{"version":"' .. GOOD .. '","at":' .. os.time() .. "}"
    plain[BUNDLE] = numbered(GOOD)
    SIM.run(110, 1 / 10)
    SIM.check("it did not ask itself", running() == GOOD and asked[VERSION] == nil)
end

function CASES.gone()
    minutes(1.2)
    getgenv().AtlasX.Unload()
    announce(GOOD, numbered(GOOD))
    minutes(15)
    SIM.check("unloaded is unloaded", getgenv().AtlasX == nil and windows() == 0)
end

function CASES.offline()
    plain[VERSION] = nil
    minutes(12)
    SIM.check("no answer: it goes on", running() == number and not SIM.logged("[Error]"))
    plain[VERSION] = "404: Not Found"
    minutes(6)
    SIM.check("nor with nonsense", running() == number and SIM.require("Loading/Updater").status():find("cannot be reached", 1, true) ~= nil)
end

if CASE == "off" then
    getgenv().AtlasXOptions = { AutoUpdate = false }
end
SIM.boot()
SIM.run(3)
table.clear(asked)
CASES[CASE]()
SIM.printLogs(LOG_FROM or 1, LOG_LINES or 40)
SIM.report()
