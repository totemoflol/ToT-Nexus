--[[
    Loading/Bootstrap.lua
    Starts ToT Hub in stages and owns unload / reload.

    Load order (each stage is protected; a failing tab or feature is logged
    and skipped instead of stopping the whole load):
      1. Wait for the game and the local player.
      2. Configuration: read the autoload profile for this player.
      3. Window: in its saved theme, size and place, with every sidebar
         button (Window:ReserveTab).
      4. The Home tab is opened and built: always that one, whatever was open before.
      5. Features: each module's init() (Features/Registry.lua), then the
         Runner starts: farming begins before the rest of the UI is built.
      6. The other tabs are built in the background, one at a time, in
         sidebar order; a tab you click that is not built yet is built
         next. Stages 4 to 6 are paced by Loading/Pacer.lua: a little work
         per frame, so the game never freezes.
      7. The load latch flips (config saving is unblocked), a new player
         gets two questions (UI/Setup.lua) and the updater starts to look
         for new versions (Loading/Updater.lua).

    The public handle getgenv().AtlasX exposes Unload(), Reload(), Version,
    Config and Logger.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")
local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Maid = require("Core/Maid")
local TaskManager = require("Core/TaskManager")
local Services = require("Core/Services")
local Pacer = require("Loading/Pacer")
local Updater = require("Loading/Updater")
local Library = require("UI/Library")
local Preferences = require("UI/Preferences")
local Setup = require("UI/Setup")
local TabOrder = require("Tabs/Order")
local FeatureRegistry = require("Features/Registry")
local Runner = require("Features/Runner")
local Binder = require("Features/Binder")
local Stats = require("Features/Home/Stats")
local Movement = require("Game/Movement")

local Bootstrap = {}

local function protect(label, fn, ...)
    local ok, err = xpcall(fn, debug.traceback, ...)
    if not ok then
        Logger.error(label .. " failed: " .. tostring(err))
    end
    return ok, err
end

-- Short name of a module path: "Tabs/Farming" -> "Farming".
local function shortName(path)
    return string.match(path, "([^/]+)$") or path
end

--[[
    launcher = {
        reload = function() ... end,  -- re-runs Main.lua (fresh modules, same guard)
        source = "bundle" | "remote" | "local",
        token = {},                   -- identifies the Main.lua run that owns the handle
        startedAt = number,           -- os.clock() when that run began
        autoUpdate = true,            -- false: no new version is looked for
        update = { From, Hidden, Minimized, Paused },  -- when it takes the place of another copy
    }
]]
function Bootstrap.start(launcher)
    launcher = launcher or {}
    local startedAt = tonumber(launcher.startedAt) or os.clock()
    local globals = Env.globals()
    local maid = Maid.new()
    local update = launcher.update or {}
    launcher.update = nil -- it holds the whole copy before
    local unloaded = false
    local app = {}

    local handle = {
        Name = Info.Name,
        Version = Info.Version,
        Loading = true,
        LoadingStartedAt = startedAt,
        LaunchToken = launcher.token,
        Config = Config,
        Logger = Logger,
    }
    globals.AtlasX = handle

    function app.unload()
        if unloaded then
            return
        end
        unloaded = true
        Logger.info("Unloading " .. Info.Name)
        protect("Stop runner", Runner.stop)
        protect("Stop features", Binder.stopAll)
        protect("Cancel tasks", function()
            TaskManager:CancelAll()
        end)
        protect("Stop movement", Movement.stop)
        protect("Save config", Config.shutdown)
        maid:Clean()
        Env.removeGuis()
        if globals.AtlasX == handle then
            globals.AtlasX = nil
        end
    end

    function app.reload()
        app.unload()
        if type(launcher.reload) == "function" then
            task.spawn(launcher.reload)
        else
            Logger.warn("Reload is not available for this launch mode; run the script again")
        end
    end

    handle.Unload = app.unload
    handle.Reload = app.reload

    -- 1. Game and player ------------------------------------------------------
    if not game:IsLoaded() then
        game.Loaded:Wait()
    end
    local player = Services.Players.LocalPlayer
    while not player do
        task.wait(0.1)
        player = Services.Players.LocalPlayer
    end
    if unloaded then
        -- A newer run took over while this one waited for the game.
        return
    end

    local placeOk = table.find(Info.PlaceIds, game.PlaceId) ~= nil
    Logger.info(("%s v%s starting (%s, executor: %s)"):format(Info.Name, Info.Version, launcher.source or "?", Env.executorName()))
    if not placeOk then
        Logger.warn("This is not Bee Swarm Simulator; most features will not find what they need")
    end

    maid:Give(Pacer.startWatchdog())

    -- 2. Configuration ---------------------------------------------------------
    protect("Configuration", Config.initialize, player.Name)

    -- 3. Window and sidebar ------------------------------------------------------
    local window = Library.new(Preferences.windowOptions())
    maid:Give(window)
    app.window = window
    handle.Window = window
    protect("Window settings", Preferences.attach, window)
    if update.Hidden then -- as it was before the update
        window:SetVisible(false)
    elseif update.Minimized then
        window:SetMinimized(true)
    end

    local entries = {}
    for _, entry in ipairs(TabOrder) do
        local tab = window:ReserveTab({ Name = entry.Name, Title = entry.Title, Split = entry.Split ~= false, Custom = entry.Custom == true })
        table.insert(entries, { Module = entry.Module, Name = entry.Name, Tab = tab })
    end

    local stages, done = #entries + #FeatureRegistry, 0
    local function progress(text)
        handle.Stage, handle.Progress = text, done / stages -- read by Games/BSS/Loader.lua
        window:SetProgress(handle.Progress)
        window:SetStatus(text, "load")
        done += 1
    end

    local function buildTab(entry)
        if entry.Done or unloaded then
            return
        end
        entry.Done = true
        progress("Loading " .. (entry.Title or entry.Name))
        protect("Tab " .. entry.Name, function()
            local build = require(entry.Module)
            build(window, app)
        end)
        if not entry.Tab.Built then
            -- the module failed before AddTab: drop the placeholder text
            entry.Tab.Built = true
            if entry.Tab.Placeholder then
                entry.Tab.Placeholder.Text = "This tab failed to load (see Settings > Console)"
            end
        end
    end

    -- A click on a tab that is not built yet puts it first in the queue.
    local requested = nil
    window.OnTabRequested = function(tab)
        requested = tab.Name
    end

    -- 4. The Home tab ---------------------------------------------------------------
    local first = entries[1]
    first.Tab:Select()
    requested = nil
    buildTab(first)

    -- 5. Features (farming starts before the rest of the UI) ----------------------
    if update.Paused then
        Runner.setPaused(true) -- Stop Everything was on
    end
    for _, path in ipairs(FeatureRegistry) do
        if unloaded then
            return
        end
        progress("Starting " .. shortName(path))
        protect("Feature " .. shortName(path), function()
            local feature = require(path)
            if type(feature.init) == "function" then
                feature.init()
            end
        end)
        Pacer.breathe()
    end
    Stats.reset()
    Runner.start()

    -- 6. The other tabs, in the background --------------------------------------------
    while true do
        if unloaded then
            return
        end
        local nextEntry = nil
        for _, entry in ipairs(entries) do
            if not entry.Done and (requested == nil or entry.Name == requested) then
                nextEntry = entry
                break
            end
        end
        requested = nil
        if not nextEntry then
            for _, entry in ipairs(entries) do
                if not entry.Done then
                    nextEntry = entry
                    break
                end
            end
        end
        if not nextEntry then
            break
        end
        buildTab(nextEntry)
        task.wait(Pacer.TAB_STAGGER)
    end

    -- 7. Run ----------------------------------------------------------------------
    local Autofarm = require("Features/Farming/Autofarm")
    local function showStatus()
        local text = Autofarm.statusText()
        window:SetStatus(text ~= "" and text or "Ready", Runner.isPaused() and "pause" or Runner.current() and "run" or "idle")
    end
    maid:Give(Runner.onStatus(showStatus))
    Pacer.complete()
    handle.Loading = false
    window:SetProgress(nil)
    showStatus()
    TaskManager:Loop("ui.status", 1, showStatus) -- the reason can change while the field stays

    local seconds = os.clock() - startedAt
    Logger.success(("Loaded in %.1f s (%d UI ops)"):format(seconds, Pacer.opsBuilt()))
    local way = Services.UserInputService.KeyboardEnabled and window.ToggleKey.Name or "The cross at the top"
    if update.From then
        Logger.success(("Updated from version %s to %s"):format(update.From, Info.Number))
        window:Notify(Info.Name, ("Updated to version %s"):format(Info.Number), 6)
    else
        window:Notify(Info.Name, ("Loaded in %.1f s. %s hides this window."):format(seconds, way), 5)
    end
    protect("First start", Setup.offer, window, player.Name)
    Updater.start(launcher, window)
    return app
end

return Bootstrap
