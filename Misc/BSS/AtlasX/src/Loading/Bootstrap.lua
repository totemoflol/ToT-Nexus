--[[
    Loading/Bootstrap.lua
    Starts Atlas X in stages and owns unload / reload.

    Load order (each stage is protected; a failing tab or feature is logged
    and skipped instead of stopping the whole load):
      1. Wait for the game and the local player.
      2. Configuration: read the autoload profile for this player.
      3. Window: the empty window appears immediately.
      4. Tabs: built one at a time (Tabs/Order.lua). Home appears first and
         instantly; the others follow with a short stagger, and every UI
         creation is paced by Loading/Pacer.lua so no single frame builds
         more than a handful of controls.
      5. Features: each module's init() (Features/Registry.lua), yielding a
         frame between modules.
      6. Runner starts, the load latch flips (config saving is unblocked).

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
local Library = require("UI/Library")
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
    }
]]
function Bootstrap.start(launcher)
    launcher = launcher or {}
    local startedAt = tonumber(launcher.startedAt) or os.clock()
    local globals = Env.globals()
    local maid = Maid.new()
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
        if globals.AtlasX == handle then
            globals.AtlasX = nil
        end
    end

    function app.reload()
        app.unload()
        if type(launcher.reload) == "function" then
            task.spawn(launcher.reload)
        else
            Logger.warn("Reload is not available for this launch mode; run Atlas X again")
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
    Logger.debugEnabled = Config.get("ui.debuglog") == true

    -- 3. Window -----------------------------------------------------------------
    local window = Library.new({ Title = Info.Name, Version = Info.Version })
    maid:Give(window)
    app.window = window
    handle.Window = window

    -- 4. Tabs (progressive) ------------------------------------------------------
    for index, path in ipairs(TabOrder) do
        if unloaded then
            return
        end
        if index > 1 then
            task.wait(Pacer.TAB_STAGGER)
        end
        window:SetStatus(("Loading %s (%d/%d)"):format(shortName(path), index, #TabOrder))
        protect("Tab " .. shortName(path), function()
            local build = require(path)
            build(window, app)
        end)
    end

    -- 5. Features ---------------------------------------------------------------
    for _, path in ipairs(FeatureRegistry) do
        if unloaded then
            return
        end
        window:SetStatus("Starting " .. shortName(path))
        protect("Feature " .. shortName(path), function()
            local feature = require(path)
            if type(feature.init) == "function" then
                feature.init()
            end
        end)
        task.wait()
    end

    -- 6. Run ----------------------------------------------------------------------
    Stats.reset()
    Runner.start()
    maid:Give(Runner.onStatus(function(text)
        window:SetStatus(text)
    end))
    Pacer.complete()
    handle.Loading = false

    local seconds = os.clock() - startedAt
    window:SetStatus("Ready")
    Logger.success(("Loaded in %.1f s (%d UI ops)"):format(seconds, Pacer.opsBuilt()))
    window:Notify(Info.Name, ("Loaded v%s. Press %s or the AX button to hide."):format(Info.Version, tostring(Config.get("ui.togglekey"))), 5)
    return app
end

return Bootstrap
