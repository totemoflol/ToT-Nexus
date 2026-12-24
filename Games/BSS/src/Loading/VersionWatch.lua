--[[
    Loading/VersionWatch.lua
    Looks on GitHub for a new version of one build and starts it in the place of the copy that runs. The
    script of every game uses it, each with a version file of its own, so a push for one game leaves the
    others alone:

        Bee Swarm          Games/BSS/src/Configuration/Version.lua, the test build Games/BSS/Test/Version.lua
        AFK Clone Obby     Games/ACO/Version.lua
        Idle Potato Game   Games/IPG/Version.lua

    Every CHECK_EVERY seconds it asks which commit the main branch is at (1 KB; GitHub hands out the raw files
    up to five minutes old, but never this). Only when that has changed does it read this build's version
    file, as it is in that commit, and only when that names another version does it download the build, from
    the same commit. When GitHub refuses the question it asks less and less often, and takes the version file
    of the main branch instead.

    The copy that runs lets go only when the new build is there, is the one that was announced and compiles,
    and when a restart spoils nothing (options.Ready). A build that does not start is not tried again. A lower
    number counts too, for taking a version back, but only after a while: it could be an old answer.

    The accounts on one device share the answer (ToTHub/main.txt of the executor's folder).

    It uses no other module: the script of Idle Potato, which has none of them, holds it as well.
]]

local VersionWatch = {}
VersionWatch.__index = VersionWatch

local HEAD = "https://github.com/totemoflol/ToT-Nexus/info/refs?service=git-upload-pack"
local RAW = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/"
local COMMIT = "(" .. string.rep("%x", 40) .. ")"

local FIRST_CHECK = 15 -- s after the start
local CHECK_EVERY = 20
local LEAST_OFTEN = 300 -- s between two questions when GitHub does not answer, or a build cannot be had
local ANSWER_SECONDS = 90
local OLDER_FOR, OLDER_FILE_FOR = 60, 900 -- s a lower number has to stay; of the main branch's file, which can be an old one
local FOLDER, NOTE = "ToTHub", "ToTHub/main.txt" -- "<commit> <os.time() of the answer>"

local UP_TO_DATE = "Up to date"

local globals = (type(getgenv) == "function" and getgenv()) or _G

--[[
    options = {
        Number = "1.1.0",                          of the copy that runs
        VersionFile = "Games/IPG/Version.lua",     in the repository
        Build = "Games/IPG/MainScript.lua",        its first line begins "-- ToT Hub <version>,"
        BadKey = "ToTIdlePotatoBadVersion",        name in getgenv(): the version that does not start here
        Say = function(text) end,                  for the console
        Ready = function(waited) end,              true when a restart spoils nothing; seconds waited so far
        Alive = function() end,                    optional: false ends the watch

        -- a script that is one function which gets { update = ... }:
        Again = function(context) end,             this copy's code, for when the new one does not start
        Handover = function() end,                 optional: what `update` holds, besides From
        -- or its own way:
        Start = function(chunk, version) end,
    }
]]
function VersionWatch.new(options)
    return setmetatable({
        options = options,
        status = ("Looks for a new version every %d seconds"):format(CHECK_EVERY),
        failures = 0, -- questions in a row that GitHub did not answer
        commit = nil, -- the last one seen, and this build's version in it
        version = nil,
        olderSince = nil,
        tries = 0, -- failed downloads of the build that is wanted
        wantedBuild = nil,
        notBefore = 0,
        checkedAt = nil, -- os.clock() of the last answer
        said = nil,
    }, VersionWatch)
end

-- -1, 0 or 1: `a` before, the same as, or after `b`; "1.0.12" comes after "1.0.9".
function VersionWatch.order(a, b)
    local left, right = string.split(a, "."), string.split(b, ".")
    for index = 1, math.max(#left, #right) do
        local x, y = tonumber(left[index]) or 0, tonumber(right[index]) or 0
        if x ~= y then
            return x < y and -1 or 1
        end
    end
    return 0
end

-- The text at that address, or nil and why not. Asked on a thread of its own: an answer that never comes
-- must not end the watch.
local function get(url)
    local done, ok, body = false, false, "no answer"
    task.spawn(function()
        ok, body = pcall(function()
            return game:HttpGet(url, true)
        end)
        done = true
    end)
    local deadline = os.clock() + ANSWER_SECONDS
    while not done and os.clock() < deadline do
        task.wait(0.1)
    end
    if ok and type(body) == "string" then
        return body
    end
    return nil, tostring(body)
end

local function readNote()
    local ok, text = pcall(function()
        return isfile(NOTE) and readfile(NOTE) or ""
    end)
    local commit, at = string.match(ok and text or "", "^" .. COMMIT .. " (%d+)$")
    return commit, tonumber(at) or 0
end

local function writeNote(commit)
    pcall(function()
        if not isfolder(FOLDER) then
            makefolder(FOLDER)
        end
        writefile(NOTE, commit .. " " .. os.time())
    end)
end

-- The commit the main branch is at, or nil and why it is not known.
local function head()
    local known, at = readNote()
    if known and math.abs(os.time() - at) < CHECK_EVERY - 2 then
        return known
    end
    local body, problem = get(HEAD)
    local commit = body and (string.match(body, COMMIT .. " refs/heads/main\n") or string.match(body, COMMIT .. " HEAD"))
    if not commit then
        return nil, problem or "an answer without the main branch"
    end
    writeNote(commit)
    return commit
end

local function readVersion(where, path)
    local body, problem = get(RAW .. where .. "/" .. path)
    local version = body and string.match(body, 'return%s+"([%d%.]+)"')
    return version, problem or "the file names no version"
end

-- This build's version on GitHub and the commit it was read from (nil: from the main branch's file, which
-- can be an old one); nil, nil and the reason when it is not known.
function VersionWatch:_published()
    local commit, problem = head()
    if not commit then
        local version = readVersion("main", self.options.VersionFile)
        return version, nil, problem
    end
    if commit ~= self.commit then
        local version, why = readVersion(commit, self.options.VersionFile)
        if not version then
            return nil, nil, why
        end
        self.commit, self.version = commit, version
    end
    return self.version, commit
end

-- True when that version is to replace this one.
function VersionWatch:_wanted(version, commit)
    local order = VersionWatch.order(version, self.options.Number)
    if order >= 0 then
        self.olderSince = nil
        return order > 0
    end
    self.olderSince = self.olderSince or os.clock()
    return os.clock() - self.olderSince >= (commit and OLDER_FOR or OLDER_FILE_FOR)
end

-- That version, ready to run; nil and the reason when it cannot be had (yet).
function VersionWatch:_download(version, commit)
    local source, problem = get(RAW .. (commit or "main") .. "/" .. self.options.Build)
    if not source then
        return nil, "the download failed (" .. problem .. ")"
    end
    if string.match(string.sub(source, 1, 200), "^%-%- ToT Hub ([%d%.]+),") ~= version then
        return nil, "its build is not on GitHub yet"
    end
    local chunk, wrong = loadstring(source, "=ToT Hub " .. version)
    if not chunk then
        globals[self.options.BadKey] = version
        return nil, "it does not compile: " .. tostring(wrong)
    end
    return chunk
end

function VersionWatch:_say(text)
    if text ~= self.said then
        self.said = text
        self.options.Say(text)
    end
end

function VersionWatch:_start(chunk, version)
    local options = self.options
    if options.Start then
        options.Start(chunk, version)
        return
    end
    local update = options.Handover and options.Handover() or {}
    update.From = options.Number
    task.defer(function() -- on a thread of its own: the new build ends every thread of this copy first
        local ok, problem = pcall(chunk, { update = update })
        if not ok then
            globals[options.BadKey] = version
            warn(("[ToT Hub] Version %s did not start, so %s goes on: %s"):format(version, options.Number, tostring(problem)))
            options.Again({ update = update })
        end
    end)
end

-- One look. True once the new version has been started.
function VersionWatch:_look()
    local options = self.options
    local version, commit = self:_published()
    self.failures = commit and 0 or self.failures + 1
    if not version then
        self.status = "GitHub cannot be reached, trying again"
        return false
    end
    self.checkedAt, self.status = os.clock(), UP_TO_DATE
    if version == globals[options.BadKey] then
        self.status = ("Version %s does not start here, waiting for the next one"):format(version)
        return false
    elseif not self:_wanted(version, commit) then
        return false
    end

    self:_say(("Version %s is out (this is %s)"):format(version, options.Number))
    local wantedBuild = version .. " " .. (commit or "main")
    if wantedBuild ~= self.wantedBuild then
        self.wantedBuild, self.tries, self.notBefore = wantedBuild, 0, 0
    end
    if os.clock() < self.notBefore then
        self.status = ("Version %s is out, but could not be downloaded yet"):format(version)
        return false
    end
    self.status = ("Getting version %s"):format(version)
    local chunk, why = self:_download(version, commit)
    if not chunk then
        self.tries += 1
        self.notBefore = os.clock() + math.min(CHECK_EVERY * 2 ^ self.tries, LEAST_OFTEN) - 1
        self.status = ("Version %s is out: %s"):format(version, why)
        self:_say(self.status)
        return false
    end
    self.status = ("Version %s is ready and starts as soon as the character is done"):format(version)
    local since = os.clock()
    while not options.Ready(os.clock() - since) do
        task.wait(0.5)
        if options.Alive and not options.Alive() then
            return true
        end
    end
    self:_say(("Starting version %s"):format(version))
    self:_start(chunk, version)
    return true
end

-- Looks again and again until a new version has been started. Call it on a thread of its own.
function VersionWatch:Run()
    task.wait(FIRST_CHECK + math.random() * 5) -- accounts started together do not ask together
    while not self.options.Alive or self.options.Alive() do
        local ok, result = pcall(self._look, self)
        if not ok then
            self.failures += 1
            self:_say("The look for a new version failed: " .. tostring(result))
        elseif result then
            return
        end
        task.wait(math.min(CHECK_EVERY * 2 ^ self.failures, LEAST_OFTEN))
    end
end

-- For the settings page.
function VersionWatch:Status()
    if self.status == UP_TO_DATE then
        local minutes = (os.clock() - self.checkedAt) // 60
        return minutes < 1 and ("Up to date, looks again every %d seconds"):format(CHECK_EVERY)
            or ("Up to date, checked %d min ago"):format(minutes)
    end
    return self.status
end

return VersionWatch
