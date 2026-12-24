--[[
    Loading/Updater.lua
    Keeps ToT Hub on the version GitHub has. While it runs it looks at its build's version file on the main
    branch (Info.VersionAddress; the test build has its own and gets everything first) every CHECK_EVERY
    seconds. When that names another version than this copy's, the new build is started in its place: it ends
    this copy the way Reload does, so the config is saved and the new copy goes on with the same one.

    Before this copy lets go:
      * the new build is downloaded, is the one that was announced, and compiles. GitHub hands out copies up
        to five minutes old, of each file on its own: started from an old build, the script would find the new
        number again, over and over;
      * the character does nothing a restart would spoil (it farms, or stands), and nobody is typing or
        choosing something in the window. After WAIT_MOST seconds it goes on anyway.

    A build that does not start is not tried again (Main.lua: this copy runs again instead and the version
    goes into getgenv().AtlasXBadVersion). A lower number counts too, for taking a version back, but only
    after OLDER_FOR seconds: until then it can be an old copy.

    Accounts on one device share the answer (cache/version.json of the build's folder): GitHub limits how often one
    address may ask. getgenv().AtlasXOptions = { AutoUpdate = false } before starting keeps a copy as it is.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")
local Env = require("Core/Env")
local FileSystem = require("Core/FileSystem")
local Logger = require("Core/Logger")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local Remotes = require("Game/Remotes")

local Updater = {}

local FIRST_CHECK = 60 -- s after the start: the build it was started from can be an old copy as well
local CHECK_EVERY = 300
local SPREAD = 30 -- s, at random: accounts started together do not ask together
local RETRY, RETRIES = 90, 4 -- s to the next look while GitHub still hands out the build before, and how often
local OLDER_FOR = 900
local WAIT_MOST = 600
local ANSWER_SECONDS = 90
local NOTE = Info.Folder .. "/cache/version.json"
local HARMLESS = { Autofarm = true, ["Following player"] = true } -- jobs a restart may interrupt

local status = "Looks for a new version every few minutes"
local checkedAt = nil -- os.clock() of the last answer
local olderSince = nil
local tries, triedVersion = 0, nil -- downloads of the build that was announced
local lastSaid = nil

local function say(text)
    if text ~= lastSaid then
        lastSaid = text
        Logger.info(text)
    end
end

-- -1, 0 or 1: `a` before, the same as, or after `b`; "1.0.12" comes after "1.0.9".
function Updater.order(a, b)
    local left, right = string.split(a, "."), string.split(b, ".")
    for index = 1, math.max(#left, #right) do
        local x, y = tonumber(left[index]) or 0, tonumber(right[index]) or 0
        if x ~= y then
            return x < y and -1 or 1
        end
    end
    return 0
end

local function download(url)
    local done, ok, body = false, false, "no answer"
    task.spawn(function()
        ok, body = Env.httpGet(url)
        done = true
    end)
    local deadline = os.clock() + ANSWER_SECONDS
    while not done and os.clock() < deadline do
        task.wait(0.2)
    end
    return ok, body
end

-- The version on GitHub, or nil and why it is not known.
local function published()
    local okNote, text = FileSystem.read(NOTE)
    local note = okNote and Util.jsonDecode(text) or nil
    if type(note) == "table" and type(note.version) == "string"
        and math.abs(os.time() - (tonumber(note.at) or 0)) < CHECK_EVERY - 2 * SPREAD then
        return note.version
    end
    local ok, body = download(Info.VersionAddress)
    local version = ok and string.match(body, 'return%s+"([%d%.]+)"') or nil
    if not version then
        return nil, ok and "the file names no version" or tostring(body)
    end
    FileSystem.write(NOTE, Util.jsonEncode({ version = version, at = os.time() }), false)
    return version
end

-- The build of that version, ready to run; nil and the reason when it cannot be had (yet).
local function build(version)
    local ok, source = download(Info.Address)
    if not ok then
        return nil, "the download failed (" .. tostring(source) .. ")"
    end
    local built = string.match(string.sub(source, 1, 200), "^%-%- ToT Hub ([%d%.]+),")
    if built ~= version then
        return nil, "GitHub still hands out the one before"
    end
    local chunk, problem = loadstring(source, "=AtlasX")
    if not chunk then
        Env.globals().AtlasXBadVersion = version
        return nil, "it does not compile: " .. tostring(problem)
    end
    return chunk
end

local function goodMoment(window)
    local job = Runner.current()
    return (job == nil or HARMLESS[job.Name] == true) and (window.OverlayPanel == nil or not window.Visible)
        and Services.UserInputService:GetFocusedTextBox() == nil
end

-- True when the version on GitHub is to replace this one.
local function wanted(version)
    local order = Updater.order(version, Info.Number)
    if order >= 0 then
        olderSince = nil
        return order > 0
    end
    olderSince = olderSince or os.clock()
    return os.clock() - olderSince >= OLDER_FOR
end

-- One look. Returns the seconds to the next one, or nil when the new copy has been started.
local function check(launcher, window)
    local version, problem = published()
    if not version then
        status = "GitHub cannot be reached, trying again"
        Logger.debug("Update check: " .. tostring(problem))
        return CHECK_EVERY
    end
    checkedAt = os.clock()
    status = "Up to date"
    if version == Env.globals().AtlasXBadVersion then
        status = ("Version %s does not start here, waiting for the next one"):format(version)
        return CHECK_EVERY
    elseif not wanted(version) then
        return CHECK_EVERY
    end

    say(("Version %s is out (this is %s)"):format(version, Info.Number))
    status = ("Getting version %s"):format(version)
    local chunk, why = build(version)
    if not chunk then
        status = ("Version %s is out: %s"):format(version, why)
        say(status)
        tries = version == triedVersion and tries + 1 or 1
        triedVersion = version
        return tries <= RETRIES and RETRY or CHECK_EVERY
    end
    status = ("Version %s is ready and starts as soon as the character is done"):format(version)
    local since = os.clock()
    while not Remotes.connected() or not goodMoment(window) and os.clock() - since < WAIT_MOST do
        task.wait(0.5) -- (without a server: joining again brings the new version anyway)
    end
    Logger.info(("Starting version %s"):format(version))
    Env.globals().AtlasXUpdate = {
        From = Info.Number,
        Hidden = not window.Visible,
        Minimized = window.Minimized,
        Paused = Runner.isPaused(),
        Previous = launcher.reload, -- runs again if the new one does not start
    }
    Env.restoreRights()
    task.defer(chunk) -- on a thread of its own: it ends every thread of this copy first
    return nil
end

-- For Settings > ToT Hub.
function Updater.status()
    if status == "Up to date" and checkedAt then
        local minutes = (os.clock() - checkedAt) // 60
        return minutes < 1 and "Up to date, checked just now" or ("Up to date, checked %d min ago"):format(minutes)
    end
    return status
end

-- Called once the start is over. launcher: see Loading/Bootstrap.lua.
function Updater.start(launcher, window)
    if launcher.autoUpdate == false or launcher.source == "local" then
        status = "Automatic updates are off for this copy"
        return
    end
    TaskManager:Spawn("updater", function()
        local pause = FIRST_CHECK
        while pause do
            task.wait(pause + math.random() * SPREAD)
            local ok, result = pcall(check, launcher, window)
            if not ok then
                Logger.warn("Update check failed: " .. tostring(result))
                result = CHECK_EVERY
            end
            pause = result
        end
    end)
end

return Updater
