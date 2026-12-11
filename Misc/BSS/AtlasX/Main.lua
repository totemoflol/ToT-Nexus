--[[
    Atlas X - entry point
    =====================

    Run (executor):
        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/dist/AtlasX.lua"))()
      or, loading the separate module files from GitHub:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/Main.lua"))()

    Options (all optional, set before running):
        getgenv().AtlasXOptions = {
            Source = "remote",  -- "remote": fetch src/ files from BaseUrl
                                -- "local":  read src/ files from the executor
                                --           workspace (edit on device, re-run)
            BaseUrl = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/src/",
            LocalFolder = "AtlasX/src/",
        }
    dist/AtlasX.lua is this file with every module embedded (built by
    tools/build.py); it ignores Source and needs no extra downloads.

    How modules work
        Every file in src/ is a module. The loader below runs it with its own
        `require` as the first argument, which is why modules start with
            local require = ...
        `require("Features/Farming/Autofarm")` loads src/Features/Farming/Autofarm.lua
        once and returns the cached result afterwards.

    Duplicate protection
        Running Atlas X while it is loading does nothing; running it while it
        is loaded unloads the old copy first (clean reload).
]]

-- Replaced by tools/build.py with a table of embedded modules in dist/AtlasX.lua.
local BUNDLED_MODULES = nil -- @@ATLASX_BUNDLE@@

local DEFAULT_OPTIONS = {
    Source = "remote",
    BaseUrl = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/src/",
    LocalFolder = "AtlasX/src/",
}

local MAX_PARALLEL_DOWNLOADS = 8
local ENTRY_MODULE = "Loading/Bootstrap"

local globals = (type(getgenv) == "function" and getgenv()) or _G

local function notifyFailure(message)
    warn("[Atlas X] " .. message)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "Atlas X",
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
        while finished < #names do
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

local function launch()
    local options = readOptions()
    local sourceName = BUNDLED_MODULES and "bundle" or options.Source
    local reader = nil
    if not BUNDLED_MODULES then
        reader = options.Source == "local" and makeLocalReader(options) or makeRemoteReader(options)
        reader.prefetch()
    end
    local require = createRequire(reader)
    local Bootstrap = require(ENTRY_MODULE)
    return Bootstrap.start({ reload = launch, source = sourceName })
end

-- Duplicate-load guard -------------------------------------------------------
local existing = globals.AtlasX
if type(existing) == "table" then
    if existing.Loading then
        notifyFailure("Atlas X is already loading")
        return
    end
    if type(existing.Unload) == "function" then
        pcall(existing.Unload)
    end
end
globals.AtlasX = { Loading = true }

local ok, err = xpcall(launch, debug.traceback)
if not ok then
    if type(globals.AtlasX) == "table" and type(globals.AtlasX.Unload) == "function" then
        pcall(globals.AtlasX.Unload)
    end
    globals.AtlasX = nil
    notifyFailure("failed to start: " .. tostring(err))
end
