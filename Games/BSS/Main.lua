--[[
    ToT Hub - entry point
    =====================

    Run (executor):
        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/dist/ToTHub.lua"))()
      or, loading the separate module files from GitHub:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/Main.lua"))()

    Options (all optional, set before running):
        getgenv().AtlasXOptions = {
            Source = "remote",  -- "remote": fetch src/ files from BaseUrl
                                -- "local":  read src/ files from the executor
                                --           workspace (edit on device, re-run)
            BaseUrl = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/src/",
            LocalFolder = "AtlasX/src/",
            AutoUpdate = true,  -- false: stay on this version while it runs
        }
    dist/ToTHub.lua is this file with every module embedded (built by
    Research/BSS/tools/atlasx_build.py); it ignores Source and needs no extra downloads.
    Test/ToTHub.lua is the test build: the same, with the features of Configuration/Beta.lua, the same
    configs and a version number of its own (Test/Version.lua), so it is the first to get what is new.
    When it does not start, the stable build runs instead.

    How modules work
        Every file in src/ is a module. The loader below runs it with its own
        `require` as the first argument, which is why modules start with
            local require = ...
        `require("Features/Farming/Autofarm")` loads src/Features/Farming/Autofarm.lua
        once and returns the cached result afterwards.

    Duplicate protection
        Running ToT Hub while it is loading does nothing; running it while it
        is loaded unloads the old copy first (clean reload). A load that has
        been stuck for STALE_LOAD_SECONDS (for example a download that never
        answered) no longer blocks new runs: the new run takes over and the
        stuck one stops at its next checkpoint.

    New versions
        A running copy looks at GitHub for a new version and starts it in its
        place (src/Loading/Updater.lua). What it hands over is in
        getgenv().AtlasXUpdate: the copy that ran before, and how its window was.

    When the bundle does not start
        The copy that ran before the update goes on, else the build in
        PREVIOUS_BUILD runs instead, so that farming goes on. The reason is
        written to AtlasX/start-error.txt (executor workspace), and the version
        to getgenv().AtlasXBadVersion, so that no copy updates to it again.
]]

-- Replaced by Research/BSS/tools/atlasx_build.py with a table of embedded modules in dist/ToTHub.lua.
local BUNDLED_MODULES = nil -- @@ATLASX_BUNDLE@@

local DEFAULT_OPTIONS = {
    Source = "remote",
    BaseUrl = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/src/",
    LocalFolder = "AtlasX/src/",
    AutoUpdate = true,
}

local MAX_PARALLEL_DOWNLOADS = 8
local DOWNLOAD_TIMEOUT_SECONDS = 60 -- whole remote prefetch, all modules
local STALE_LOAD_SECONDS = 120 -- a load older than this may be taken over
local ENTRY_MODULE = "Loading/Bootstrap"
-- A build that has been in use, by commit (the test build falls back to the stable one): raised once a newer one has proved itself in the game.
local PREVIOUS_BUILD = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/20a020ed913ffc5b6fbe4b696737c5fe5a90b097/Games/BSS/dist/ToTHub.lua"

local globals = (type(getgenv) == "function" and getgenv()) or _G

local function notify(message)
    warn("[ToT Hub] " .. message)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "ToT Hub",
            Text = string.sub(message, 1, 180),
            Duration = 10,
        })
    end)
end

local function readOptions()
    local options = {}
    for key, value in pairs(DEFAULT_OPTIONS) do
        options[key] = value
    end
    if type(globals.AtlasXOptions) == "table" then
        for key, value in pairs(globals.AtlasXOptions) do
            options[key] = value
        end
    end
    for _, key in ipairs({ "Source", "BaseUrl", "LocalFolder" }) do
        if type(options[key]) ~= "string" or options[key] == "" then
            error(("AtlasXOptions.%s must be a non-empty string"):format(key), 0)
        end
    end
    if options.Source ~= "remote" and options.Source ~= "local" then
        error('AtlasXOptions.Source must be "remote" or "local", got "' .. options.Source .. '"', 0)
    end
    if string.sub(options.BaseUrl, -1) ~= "/" then
        options.BaseUrl = options.BaseUrl .. "/"
    end
    if string.sub(options.LocalFolder, -1) ~= "/" then
        options.LocalFolder = options.LocalFolder .. "/"
    end
    return options
end

local function httpGet(url)
    local ok, result = pcall(function()
        return game:HttpGet(url, true)
    end)
    if ok and type(result) == "string" then
        return result
    end
    local requestFunction = (type(request) == "function" and request)
        or (type(http_request) == "function" and http_request)
        or nil
    if requestFunction then
        local okRequest, response = pcall(requestFunction, { Url = url, Method = "GET" })
        if okRequest and type(response) == "table" and type(response.Body) == "string" then
            local status = tonumber(response.StatusCode) or 200
            if status >= 200 and status < 300 then
                return response.Body
            end
            error(("HTTP %d for %s"):format(status, url), 0)
        end
    end
    error("cannot download " .. url .. " (" .. tostring(result) .. ")", 0)
end

--[[
    Source readers: return the Lua source of a module path ("Core/Env").
]]
local function makeRemoteReader(options)
    local cache = {}

    -- Downloads every module listed in src/Manifest.lua in parallel batches.
    local function prefetch()
        local manifestSource = httpGet(options.BaseUrl .. "Manifest.lua")
        local manifestChunk, err = loadstring(manifestSource, "=AtlasX/Manifest")
        if not manifestChunk then
            error("bad manifest: " .. tostring(err), 0)
        end
        local names = manifestChunk()
        if type(names) ~= "table" or #names == 0 then
            error("bad manifest: expected a list of module names", 0)
        end
        local index, failures = 0, {}
        local finished = 0
        local function worker()
            while true do
                index += 1
                local name = names[index]
                if not name then
                    return
                end
                local ok, result = pcall(httpGet, options.BaseUrl .. name .. ".lua")
                if ok then
                    cache[name] = result
                else
                    table.insert(failures, name .. ": " .. tostring(result))
                end
                finished += 1
            end
        end
        for _ = 1, math.min(MAX_PARALLEL_DOWNLOADS, #names) do
            task.spawn(worker)
        end
        local deadline = os.clock() + DOWNLOAD_TIMEOUT_SECONDS
        while finished < #names do
            if os.clock() > deadline then
                error(("download timed out after %d s (%d of %d modules)"):format(DOWNLOAD_TIMEOUT_SECONDS, finished, #names), 0)
            end
            task.wait()
        end
        if #failures > 0 then
            error("download failed: " .. table.concat(failures, "; "), 0)
        end
    end

    return {
        prefetch = prefetch,
        read = function(name)
            if cache[name] == nil then
                cache[name] = httpGet(options.BaseUrl .. name .. ".lua")
            end
            return cache[name]
        end,
    }
end

local function makeLocalReader(options)
    return {
        prefetch = function() end,
        read = function(name)
            local path = options.LocalFolder .. name .. ".lua"
            if type(isfile) ~= "function" or not isfile(path) then
                error("module file not found: " .. path, 0)
            end
            return readfile(path)
        end,
    }
end

--[[
    Creates a fresh `require` with its own module cache. A new cache per
    launch means Reload really reloads every module.
]]
local robloxRequire = require -- the game's own require, for ModuleScripts

local function createRequire(reader)
    local loaded = {}
    local loading = {}

    local function require(name)
        if type(name) ~= "string" then
            -- A ModuleScript from the game (Game/GameModules.lua).
            return robloxRequire(name)
        end
        local cached = loaded[name]
        if cached ~= nil then
            return cached
        end
        if loading[name] then
            error("circular require of " .. name, 2)
        end
        loading[name] = true

        local chunk
        if BUNDLED_MODULES then
            chunk = BUNDLED_MODULES[name]
            if not chunk then
                loading[name] = nil
                error("module not in bundle: " .. name, 2)
            end
        else
            local source = reader.read(name)
            local compileError
            chunk, compileError = loadstring(source, "=AtlasX/" .. name)
            if not chunk then
                loading[name] = nil
                error("compile error in " .. name .. ": " .. tostring(compileError), 2)
            end
        end

        local ok, result = xpcall(chunk, debug.traceback, require)
        loading[name] = nil
        if not ok then
            error("error loading " .. name .. ": " .. tostring(result), 2)
        end
        if result == nil then
            result = true
        end
        loaded[name] = result
        return result
    end

    return require
end

-- `placeholder` is this run's entry in getgenv().AtlasX until Bootstrap
-- replaces it with the real handle. If another run has taken over in the
-- meantime, this run stops before building anything. `update`: what the copy
-- this one replaces handed over, or nil.
local function launch(placeholder, run, update)
    local options = readOptions()
    local sourceName = BUNDLED_MODULES and "bundle" or options.Source
    local reader = nil
    if not BUNDLED_MODULES then
        reader = options.Source == "local" and makeLocalReader(options) or makeRemoteReader(options)
        reader.prefetch()
    end
    local require = createRequire(reader)
    local Bootstrap = require(ENTRY_MODULE)
    if globals.AtlasX ~= placeholder then
        warn("[ToT Hub] a newer run took over; this run stops")
        return nil
    end
    return Bootstrap.start({
        reload = run,
        source = sourceName,
        token = placeholder.LaunchToken,
        startedAt = placeholder.LoadingStartedAt,
        autoUpdate = options.AutoUpdate ~= false,
        update = update,
    })
end

-- This build could not start: keeps the reason and runs the copy it was to replace, else PREVIOUS_BUILD.
-- False when neither is possible.
local function startPrevious(reason, update)
    pcall(function()
        if not isfolder("AtlasX") then
            makefolder("AtlasX")
        end
        writefile("AtlasX/start-error.txt", reason)
    end)
    local okVersion, version = pcall(BUNDLED_MODULES["Configuration/Version"])
    globals.AtlasXBadVersion = okVersion and version or nil
    if update and type(update.Previous) == "function" then
        notify(("Version %s did not start, so %s goes on. The reason is in AtlasX/start-error.txt"):format(tostring(version), tostring(update.From)))
        globals.AtlasXUpdate = { Hidden = update.Hidden, Minimized = update.Minimized, Paused = update.Paused }
        update.Previous()
        return true
    end
    local ok, chunk = pcall(function()
        return loadstring(httpGet(PREVIOUS_BUILD), "=AtlasX/previous")
    end)
    if not ok or type(chunk) ~= "function" then
        return false
    end
    notify("This version did not start, so the last good one runs. The reason is in AtlasX/start-error.txt")
    chunk()
    return true
end

-- True when `handle` belongs to the run that owns `token`.
local function ownedBy(handle, token)
    return type(handle) == "table" and handle.LaunchToken == token
end

local function run()
    local update = type(globals.AtlasXUpdate) == "table" and globals.AtlasXUpdate or nil
    globals.AtlasXUpdate = nil

    -- Duplicate-load guard ---------------------------------------------------
    local existing = globals.AtlasX
    if type(existing) == "table" then
        if existing.Loading then
            local startedAt = tonumber(existing.LoadingStartedAt)
            local stale = startedAt ~= nil and os.clock() - startedAt > STALE_LOAD_SECONDS
            if not stale then
                notify("ToT Hub is already loading")
                return
            end
            warn("[ToT Hub] previous load is stuck; starting a new one")
        end
        if type(existing.Unload) == "function" then
            pcall(existing.Unload)
        end
    end

    local token = {}
    local placeholder = { Loading = true, LoadingStartedAt = os.clock(), LaunchToken = token }
    globals.AtlasX = placeholder

    local ok, err = xpcall(launch, debug.traceback, placeholder, run, update)
    if not ok then
        -- Clean up only what this run created; a newer run may own the handle.
        local current = globals.AtlasX
        if ownedBy(current, token) then
            if type(current.Unload) == "function" then
                pcall(current.Unload)
            end
            if globals.AtlasX == current then
                globals.AtlasX = nil
            end
        end
        warn("[ToT Hub] failed to start: " .. tostring(err))
        if not (BUNDLED_MODULES and startPrevious(tostring(err), update)) then
            notify("failed to start: " .. tostring(err))
        end
    end
end

run()
