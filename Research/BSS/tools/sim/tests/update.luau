-- A copy that runs, and what GitHub has (src/Loading/VersionWatch.lua, Updater.lua, Main.lua). CASE = its name; BETA: the test build.
SIM.layoutEvery = 0
DIST = true
local NORMAL = { build = "Games/BSS/dist/ToTHub.lua", version = "Games/BSS/src/Configuration/Version.lua" }
local TEST = { build = "Games/BSS/Test/ToTHub.lua", version = "Games/BSS/Test/Version.lua" }
local mine, other = NORMAL, TEST -- each build has its own number
if BETA then
    mine, other = TEST, NORMAL
end
local GOOD = "99.0.1"
local MAIN = SIM.RAW .. "main/"
local current = SIM.http[MAIN .. mine.build]
local number = current:match("^%-%- ToT Hub ([%d%.]+),")

-- the build that runs, with another number
local function numbered(version)
    return (current:gsub(number:gsub("%.", "%%."), version))
end
local function versionFile(version)
    return (SIM.http[MAIN .. mine.version]:gsub('return "[%d%.]+"', 'return "' .. version .. '"'))
end
-- what a release does; the raw files of the main branch are old for five minutes more
local function release(version, build)
    SIM.push({ [mine.version] = versionFile(version), [mine.build] = build or numbered(version) }, 300)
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
local function asked(address, commit)
    return SIM.asked[commit and SIM.RAW .. commit .. "/" .. address or address] or 0
end
local function status()
    return SIM.require("Loading/Updater").status()
end

local CASES = {}

function CASES.same()
    minutes(30)
    SIM.check("it goes on", running() == number and not SIM.logged("Unloading"))
    SIM.print("asked", asked(SIM.HEAD))
    SIM.check("one question every 20 seconds", asked(SIM.HEAD) >= 82 and asked(SIM.HEAD) <= 91)
    SIM.check("and the version file once", asked(mine.version, SIM.commit) == 1 and asked(mine.build, SIM.commit) == 0)
    SIM.check("nothing of what can be old", asked(MAIN .. mine.version) == 0 and asked(MAIN .. mine.build) == 0)
    SIM.check("Settings says so", status():find("Up to date", 1, true) ~= nil)
end

function CASES.new()
    local config = SIM.settings("autofarm.field1=Rose Field;ui.theme=Galaxy;vars.walkspeed=61;autofarm.enabled=true")
    local tab = SIM.window().TabsByName.Quests
    tab:Select(true)
    SIM.window().State.set("tab", "selected", "Quests")
    minutes(1)
    local connections, name = STAT.connected, config.currentName()
    local files = FILESYS["AtlasX/configs/" .. name .. ".json"]
    local first = getgenv().AtlasX
    release(GOOD)
    local at = NOW
    SIM.runUntil(function()
        return getgenv().AtlasX ~= first and running() == GOOD
    end, 60)
    SIM.print(("it runs %.0f s after the push"):format(NOW - at))
    SIM.check("the new version runs, half a minute after the push", running() == GOOD and NOW - at <= 30)
    SIM.check("while the raw files are still the old ones", SIM.http[MAIN .. mine.build] == current)
    minutes(1)
    local handle = getgenv().AtlasX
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

-- another game, the notes, the other build of this one: not ours
function CASES.other()
    local handle = getgenv().AtlasX
    minutes(1)
    local pushes = {
        { ["Games/ACO/Version.lua"] = 'return "' .. GOOD .. '"', ["Games/ACO/Main.lua"] = "-- ToT Hub " .. GOOD .. ", AFK Clone Obby" },
        { ["Games/IPG/Version.lua"] = 'return "' .. GOOD .. '"', ["Games/IPG/MainScript.lua"] = "-- ToT Hub " .. GOOD .. ", Idle Potato Game" },
        { ["README.md"] = "words", ["Loader.lua"] = "-- another one" },
        { [other.version] = 'return "' .. GOOD .. '"', [other.build] = numbered(GOOD) },
    }
    for _, files in ipairs(pushes) do
        local commit = SIM.push(files)
        minutes(1)
        SIM.check("a push of something else", getgenv().AtlasX == handle and asked(mine.version, commit) == 1 and asked(mine.build, commit) == 0)
    end
    release(GOOD)
    minutes(1)
    SIM.check("ours", running() == GOOD)
end

-- a hidden window stays hidden, Stop Everything stays on
function CASES.quiet()
    SIM.window():SetVisible(false)
    SIM.require("Features/Runner").setPaused(true)
    release(GOOD)
    minutes(1)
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
    release(GOOD)
    minutes(6)
    SIM.check("a game is on: it waits", running() == number and status():find("ready", 1, true) ~= nil)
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
    release(GOOD)
    minutes(3)
    SIM.check("somebody is typing: it waits", running() == number)
    box:ReleaseFocus()
    SIM.run(8)
    SIM.check("then it goes on", running() == GOOD)
end

-- a build that is no Lua, and one that breaks while it starts
function CASES.broken()
    release(GOOD, BREAKS == "compile" and "-- ToT Hub " .. GOOD .. ", oops\nlocal function (" or (function()
        local text = numbered(GOOD)
        local _, last = text:find('BUNDLED_MODULES["Loading/Bootstrap"] = function(...)', 1, true)
        return text:sub(1, last) .. ' Instance.new("Frame").NoSuchProperty = 1 ' .. text:sub(last + 1)
    end)())
    local commit = SIM.commit
    minutes(2)
    SIM.check("the version before goes on", running() == number and windows() == 1)
    if BREAKS ~= "compile" then
        SIM.check("the reason is kept", tostring(FILESYS["AtlasX/start-error.txt"]):find("NoSuchProperty", 1, true) ~= nil)
    end
    local handle = getgenv().AtlasX
    SIM.push({ ["README.md"] = "words" })
    minutes(25)
    SIM.check("it is not tried again", asked(mine.build, commit) == 1 and asked(mine.build, SIM.commit) == 0 and getgenv().AtlasX == handle)
    release("99.0.2")
    minutes(1)
    SIM.check("the next one is", running() == "99.0.2" and windows() == 1)
end

-- a lower number can be an old answer; when it stays, it is meant
function CASES.older()
    minutes(1)
    release("0.0.1")
    SIM.run(50, 1 / 10)
    SIM.check("not at once", running() == number and asked(mine.build, SIM.commit) == 0)
    minutes(1.2)
    SIM.check("after a minute", running() == "0.0.1")
end

function CASES.off()
    release(GOOD)
    minutes(10)
    SIM.check("switched off: it never asks", running() == number and asked(SIM.HEAD) == 0 and status():find("are off", 1, true) ~= nil)
end

-- what another copy on the device asked counts too
function CASES.shared()
    local old = SIM.commit
    release(GOOD)
    local function note(commit)
        FILESYS["ToTHub/main.txt"] = commit .. " " .. os.time()
    end
    FOLDERS["ToTHub"] = true
    for _ = 1, 70 do
        note(old)
        SIM.run(1, 1 / 10)
    end
    SIM.check("it does not ask itself while another one does", asked(SIM.HEAD) == 0 and running() == number)
    for _ = 1, 30 do
        note(SIM.commit)
        SIM.run(1, 1 / 10)
    end
    SIM.check("and hears of the new version from it", running() == GOOD and asked(SIM.HEAD) == 0)
    FILESYS["ToTHub/main.txt"] = "nonsense"
    minutes(1)
    SIM.check("a note that makes no sense is written anew", asked(SIM.HEAD) >= 1 and FILESYS["ToTHub/main.txt"]:match("^" .. SIM.commit .. " %d+$") ~= nil)
end

function CASES.gone()
    minutes(1.2)
    getgenv().AtlasX.Unload()
    local before = asked(SIM.HEAD)
    release(GOOD)
    minutes(5)
    SIM.check("unloaded is unloaded", getgenv().AtlasX == nil and windows() == 0 and asked(SIM.HEAD) == before)
end

-- no answer at all, then again
function CASES.offline()
    SIM.refused = true
    local file = SIM.http[MAIN .. mine.version]
    SIM.http[MAIN .. mine.version] = nil
    minutes(30)
    SIM.print("asked", asked(SIM.HEAD))
    SIM.check("no answer: it goes on and asks less often", running() == number and not SIM.logged("[Error]") and asked(SIM.HEAD) >= 7 and asked(SIM.HEAD) <= 11)
    SIM.check("Settings says so", status():find("cannot be reached", 1, true) ~= nil)
    SIM.http[MAIN .. mine.version] = "404: Not Found"
    minutes(6)
    SIM.check("nor with nonsense", running() == number and status():find("cannot be reached", 1, true) ~= nil)
    SIM.refused, SIM.http[MAIN .. mine.version] = nil, file
    release(GOOD)
    minutes(6)
    SIM.check("it is back: so is the look", running() == GOOD)
end

-- GitHub refuses the question for the commit: the raw files, five minutes late
function CASES.refused()
    SIM.refused = true
    minutes(2)
    SIM.check("the file of the main branch does", status():find("Up to date", 1, true) ~= nil)
    local handle = getgenv().AtlasX
    release(GOOD)
    SIM.http[MAIN .. mine.version] = versionFile(GOOD) -- each file ages on its own: the number is there first
    minutes(4.5)
    SIM.print("bundles asked for", asked(MAIN .. mine.build))
    SIM.check("the number without its build: it goes on", getgenv().AtlasX == handle and asked(MAIN .. mine.build) <= 3)
    minutes(11)
    SIM.check("then with it", running() == GOOD)
    SIM.check("a few questions only", asked(SIM.HEAD) <= 14)
end

-- a number that was pushed without its build
function CASES.nobuild()
    SIM.push({ [mine.version] = versionFile(GOOD) })
    minutes(19) -- (between two downloads)
    SIM.print("bundles asked for", asked(mine.build, SIM.commit), running(), status())
    SIM.check("it goes on, and does not download it all the time", running() == number and asked(mine.build, SIM.commit) <= 7
        and status():find("99.0.1 is out", 1, true) ~= nil)
    SIM.push({ [mine.build] = numbered(GOOD) })
    minutes(1)
    SIM.check("until the build is there", running() == GOOD)
end

if CASE == "off" then
    getgenv().AtlasXOptions = { AutoUpdate = false }
end
SIM.boot()
SIM.run(3)
table.clear(SIM.asked)
CASES[CASE]()
SIM.printLogs(LOG_FROM or 1, LOG_LINES or 40)
SIM.report()
