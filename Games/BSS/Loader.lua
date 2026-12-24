--[[
    Games/BSS/Loader.lua
    Starts ToT Hub. ToT Hub itself stays in Games/BSS: this file only
    downloads and runs its bundle, so both ways of starting it always give the
    same version.

    It also decides which build an account gets: the test build for the accounts
    in TESTERS, the normal one for everybody else. Settings are shared by both.

    Run by the hub (Loader.lua), or on its own:
        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/Loader.lua"))()

    Running it while ToT Hub is loaded reloads ToT Hub (its own rule, see
    Games/BSS/Main.lua).
]]

local context = ... -- from the hub; nil when run on its own

local BASE = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/"
-- Who gets the test build, by user id (a name can change).
local TESTERS = {
    [4862936905] = true,
}
-- The bundle first; Main.lua (downloads the modules one by one) when it is unusable.
local SOURCES = { "dist/ToTHub.lua", "Main.lua" }
local TEST_BUILD = "Test/ToTHub.lua"
local DOWNLOAD_SECONDS = 60 -- how long the hub waits for each step
local START_SECONDS = 8

local globals = (type(getgenv) == "function" and getgenv()) or _G

local function report(text, seconds, share)
    if type(context) == "table" and type(context.status) == "function" then
        context.status(text, seconds, share)
    end
end

local function download(path)
    local ok, source = pcall(function()
        return game:HttpGet(BASE .. path)
    end)
    if not ok or type(source) ~= "string" then
        return nil, "download failed: " .. tostring(source)
    end
    local chunk, problem = loadstring(source, "=AtlasX")
    if not chunk then
        return nil, "bad file: " .. tostring(problem)
    end
    return chunk
end

if not game:IsLoaded() then
    game.Loaded:Wait()
end
local tester = TESTERS[game:GetService("Players").LocalPlayer.UserId] == true
if tester then
    table.insert(SOURCES, 1, TEST_BUILD) -- when it cannot be used the normal one runs
end

report(tester and "Downloading ToT Hub Beta" or "Downloading ToT Hub", DOWNLOAD_SECONDS)
local chunk, problems = nil, {}
for _, path in ipairs(SOURCES) do
    local problem
    chunk, problem = download(path)
    if chunk then
        break
    end
    table.insert(problems, path .. ": " .. problem)
end
if not chunk then
    error("ToT Hub could not be downloaded.\n" .. table.concat(problems, "\n"), 0)
end
if type(context) == "table" and context.cancelled and context.cancelled() then
    return
end

report(tester and "Starting ToT Hub Beta" or "Starting ToT Hub", START_SECONDS)
local starting, startedAt = true, os.clock()
task.spawn(function() -- what ToT Hub says it is doing (Loading/Bootstrap.lua)
    while starting do
        local handle = globals.AtlasX
        if type(handle) == "table" and handle.Loading and handle.Stage then
            report(handle.Stage, startedAt + START_SECONDS - os.clock(), handle.Progress)
        end
        task.wait(0.1)
    end
end)
local ok, problem = pcall(chunk)
starting = false
if not ok then
    error(problem, 0)
end

-- ToT Hub catches its own start errors and clears its handle.
if globals.AtlasX == nil then
    error("ToT Hub stopped while starting. The console has the reason.", 0)
end
