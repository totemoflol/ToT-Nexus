--[[
    App.lua
    Starts the script: settings, window, features, tabs, the look for new versions. Returns the handle that
    Main.lua keeps in getgenv().ToTLumber.

        launcher = { status = function(text) end, run = Main.lua's run, update = { From, Hidden, Minimized, Select, Farm } or nil }
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AntiAfk = require("Features/AntiAfk")
local ArrangeView = require("UI/ArrangeView")
local AutoBuy = require("Features/AutoBuy")
local Activity = require("Features/Activity")
local BTools = require("Features/BTools")
local Body = require("Features/Body")
local BuyView = require("UI/BuyView")
local Cashier = require("Game/Cashier")
local Config = require("Configuration/ConfigManager")
local Device = require("Core/Device")
local DiceCleaner = require("Features/DiceCleaner")
local Driving = require("Features/Driving")
local Env = require("Core/Env")
local ExpandView = require("UI/ExpandView")
local Fly = require("Features/Fly")
local FlyPanel = require("UI/FlyPanel")
local HardDragger = require("Features/HardDragger")
local Info = require("Configuration/Info")
local Items = require("Game/Items")
local ItemsPanel = require("UI/ItemsPanel")
local Library = require("UI/Library")
local Logger = require("Core/Logger")
local Movement = require("Features/Movement")
local Notify = require("UI/Notify")
local Opener = require("Features/Opener")
local MoveStick = require("UI/MoveStick")
local Organiser = require("Features/Organiser")
local Pacer = require("Loading/Pacer")
local PadSelect = require("Features/PadSelect")
local RangeView = require("Features/RangeView")
local Repainter = require("Features/Repainter")
local Selection = require("Features/Selection")
local Shop = require("Game/Shop")
local Stats = require("Features/Stats")
local TaskManager = require("Core/TaskManager")
local TreeSelect = require("Features/TreeSelect")
local Theme = require("UI/Theme")
local VehiclePanel = require("UI/VehiclePanel")
local VersionWatch = require("Loading/VersionWatch")
local Water = require("Features/Water")
local WoodFarm = require("Features/WoodFarm")
local WoodPanel = require("UI/WoodPanel")
local WoodSeller = require("Features/WoodSeller")
local WoodWorker = require("Features/WoodWorker")
local Woodcutter = require("Features/Woodcutter")
local World = require("Features/World")

local PLACES = { window = "ui.windowplace", button = "ui.buttonspot" }
local TABS = { "Home", "Player", "Game", "Property", "Buy", "Items", "Wood", "Autofarm", "Vehicle", "Gifts", "Settings" }

-- What the window remembers (UI/Library.lua).
local SELECTED = 120 -- s that a selection nobody touches keeps an update waiting
local State = {}
function State.get(kind, key: string?)
    if kind == "tab" then
        return Config.get("ui.lasttab")
    elseif kind == "place" then
        return Config.get(PLACES[key])
    end
    local stored = Config.get("ui.folders")[key]
    if stored == nil then
        return nil
    end
    return stored == "closed"
end
function State.set(kind, key, value)
    if kind == "tab" then
        Config.set("ui.lasttab", value)
    elseif kind == "place" then
        Config.set(PLACES[key], value)
    else
        local folders = table.clone(Config.get("ui.folders"))
        folders[key] = value and "closed" or "open"
        Config.set("ui.folders", folders)
    end
end

return function(launcher)
    local update = launcher.update or {}
    Config.load()
    Config.set("fly.enabled", false)
    Config.set("land.expand", false)
    Config.set("items.select", false)
    Config.set("wood.select", false)
    Config.set("vehicle.select", false)
    if not update.From then
        Config.set("dice.deleteplain", false)
        Config.set("opener.everywhere", false)
        Config.set("opener.enabled", false) -- opened gifts do not come back: only when the player asks for it
    end
    Theme.apply(Config.get("ui.theme"))
    local width, height = Config.get("ui.width"), Config.get("ui.height")
    local window = Library.new({
        Title = Info.Name,
        Version = Info.Version,
        GuiName = "ToTLumber",
        State = State,
        Size = width > 0 and Vector2.new(width, height) or nil,
        Scale = Config.get("ui.scale") / 100,
    })
    window.OnResized = function(size)
        Config.set("ui.width", math.floor(size.X))
        Config.set("ui.height", math.floor(size.Y))
    end
    if update.Hidden then -- as it was before the update
        window:SetVisible(false)
    elseif update.Minimized then
        window:SetMinimized(true)
    end

    local app = {}
    -- What a new version has to wait for, or nil. The panel alone is no reason: left on, it once kept every update away without a word.
    local touched, told = 0, false
    local function chosen()
        touched = os.clock()
    end
    local function busy()
        if Config.get("fly.enabled") then
            return "you stop flying"
        elseif ExpandView.isOpen() then
            return "you close Expand Land"
        elseif AutoBuy.running() then
            return "the buying is done"
        elseif Organiser.running() then
            return "your items are moved"
        elseif Woodcutter.running() then
            return "your trees are here"
        elseif WoodSeller.running() then
            return "your trees are sold"
        elseif WoodFarm.running() then
            return "the farm has put your truck back"
        elseif WoodWorker.running() then
            return "your wood is cut"
        elseif Repainter.running() then
            return "your vehicles have their colour"
        elseif Driving.now.speed > 5 then
            return "you stop driving"
        elseif (Config.get("items.select") and (Selection.count() > 0 or ArrangeView.mode) or Config.get("wood.select") and TreeSelect.count() > 0 or Config.get("vehicle.select") and PadSelect.count() > 0) and os.clock() - touched < SELECTED then
            return "you are done with the items you selected"
        end
        return nil
    end
    local watch = VersionWatch.new({
        Number = Info.Version,
        VersionFile = Info.VersionFile,
        Build = Info.Build,
        BadKey = "ToTLumberBadVersion",
        Say = Logger.info,
        Ready = function()
            if app.updateNow then
                return true
            end
            if WoodFarm.running() then -- it never ends by itself: goes on in the new version
                app.farmOn = true
                WoodFarm.stop()
            end
            local reason = busy() -- always on otherwise (owner: no switch for it)
            if reason and not told and not app.farmOn then
                told = true
                window:Notify(Info.Name, "A new version is ready. It starts when " .. reason, 8)
            end
            return reason == nil
        end,
        Handover = function()
            return { Hidden = not window.Visible, Minimized = window.Minimized, Select = Config.get("items.select"), Farm = app.farmOn }
        end,
        Again = launcher.run,
    })

    local closed = false
    app.watch = watch
    function app.unload()
        if closed then
            return
        end
        closed = true
        ExpandView.close()
        AutoBuy.unload()
        ArrangeView.cancel()
        Organiser.unload()
        Woodcutter.unload()
        WoodSeller.unload()
        WoodWorker.unload()
        WoodFarm.unload()
        Repainter.unload()
        PadSelect.unload()
        Driving.stop()
        TreeSelect.unload()
        Selection.unload()
        Cashier.stop()
        AntiAfk.setEnabled(false)
        Fly.setEnabled(false)
        RangeView.setEnabled(false)
        Opener.unload()
        DiceCleaner.setEnabled(false)
        Body.stop()
        Movement.setNoclip(false)
        Movement.setInfiniteJump(false)
        BTools.setEnabled(false)
        HardDragger.setEnabled(false)
        Water.setWalk(false)
        Water.setRemoved(false)
        World.stop()
        TaskManager:CancelAll()
        Config.shutdown()
        window:Destroy()
        Env.removeGuis()
    end

    Stats.start()
    Cashier.start()
    Selection.build(window)
    Selection.onChanged(chosen)
    ArrangeView.onChanged(chosen)
    TreeSelect.build(window)
    TreeSelect.onChanged(chosen)
    PadSelect.build(window)
    PadSelect.onChanged(chosen)
    ArrangeView.build(window)
    for _, name in ipairs(TABS) do
        local ok, wrong = xpcall(require("Tabs/" .. name), debug.traceback, window, app)
        if not ok then
            Logger.error(name .. ": " .. tostring(wrong))
        end
    end
    local last = window.TabsByName[Config.get("ui.lasttab")]
    if last then
        last:Select()
    end

    Config.watch("misc.antiafk", AntiAfk.setEnabled)
    Config.watch("opener.enabled", Opener.setEnabled)
    Config.watch("dice.deleteplain", DiceCleaner.setEnabled)
    Opener.Hold = DiceCleaner.busyHere
    DiceCleaner.OnGolden = function(name)
        window:Notify("Golden " .. name, "It stays. " .. DiceCleaner.stats.golden .. " so far", 8)
    end
    Config.watch("opener.showrange", RangeView.setEnabled)
    Body.start()
    Config.watch("player.noclip", Movement.setNoclip)
    Config.watch("player.infinitejump", Movement.setInfiniteJump)
    Config.watch("player.btools", BTools.setEnabled)
    Config.watch("player.harddrag", HardDragger.setEnabled)
    Config.watch("game.waterwalk", Water.setWalk)
    Config.watch("game.nowater", Water.setRemoved)
    World.start()
    Driving.start()
    Config.watch("fly.enabled", Fly.setEnabled)
    window.Maid:Give(game:GetService("UserInputService").InputBegan:Connect(function(input, taken)
        local key = Config.get("fly.key")
        if not taken and not window.Capturing and key ~= "None" and input.KeyCode.Name == key then
            Config.set("fly.enabled", not Config.get("fly.enabled"))
        end
        if taken or window.Capturing or input.KeyCode == Enum.KeyCode.Unknown then
            return
        end
        local function pressed(flag)
            return Config.get(flag) == input.KeyCode.Name
        end
        local by = game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.LeftShift) and -1 or 1
        if ArrangeView.rows() and pressed("items.xkey") then
            ArrangeView.wider(by)
        elseif ArrangeView.rows() and pressed("items.ykey") then
            ArrangeView.higher(by)
        elseif ArrangeView.rows() and pressed("items.zkey") then
            ArrangeView.longer(by)
        elseif ArrangeView.ghosts() and pressed("items.turnkey") then
            ArrangeView.turn()
        elseif ArrangeView.ghosts() and pressed("items.donekey") then
            ArrangeView.place()
        elseif Config.get("items.select") and not ArrangeView.mode and pressed("items.deselectkey") then
            Selection.clear()
        elseif pressed("vehicle.flipkey") and (Driving.now.driving or Driving.tipped()) then
            VehiclePanel.flip(window)
        elseif pressed("vehicle.driftkey") then
            Config.set("vehicle.drift", not Config.get("vehicle.drift"))
            window:Notify("Vehicle", Config.get("vehicle.drift") and "Tokyo Drift on" or "Tokyo Drift off", 2)
        elseif pressed("items.selectkey") then
            Config.set("items.select", not Config.get("items.select"))
        end
    end))
    if Device.mobile() then
        local panel = FlyPanel.build(window)
        Config.watch("fly.gui", panel.SetShown)
    end

    Config.watch("ui.theme", Theme.apply)
    Config.watch("ui.animatedbg", function(on)
        window.Backdrop:SetAnimated(on)
    end)
    Config.watch("ui.toggleicon", function(name)
        window:SetToggleIcon(name)
    end)
    Config.watch("ui.scale", function(scale)
        window:SetUserScale(scale / 100)
    end)
    Config.watch("ui.togglekey", function(key)
        window:SetToggleKey(key)
    end)
    Config.watch("ui.notifications", Notify.setEnabled)
    window.Pill.Detail = function()
        return (select(2, Activity.now()))
    end
    Config.watch("ui.ministatus", function(on)
        window.Pill:SetEnabled(on)
    end)
    ItemsPanel.build(window)
    MoveStick.build(window)
    Config.watch("items.select", function(on)
        if on then
            Config.set("wood.select", false)
            Config.set("vehicle.select", false)
            window:SetVisible(false) -- the things are behind it
        else
            ArrangeView.cancel()
        end
        Selection.setEnabled(on)
    end)
    WoodPanel.build(window)
    Config.watch("wood.select", function(on)
        if on then
            Config.set("items.select", false)
            Config.set("vehicle.select", false)
            window:SetVisible(false)
        end
        TreeSelect.setEnabled(on)
    end)
    VehiclePanel.build(window)
    Config.watch("vehicle.select", function(on)
        if on then
            Config.set("items.select", false)
            Config.set("wood.select", false)
            window:SetVisible(false)
        end
        PadSelect.setEnabled(on)
    end)
    Repainter.OnEnd = function(state, text)
        window:Notify("Vehicle", ("%d of %d in your colour, %d spawns for $%s%s"):format(state.done, state.total, state.rolls, Shop.commas(state.spent), text ~= "Done" and ". " .. text or ""), 8)
    end
    WoodSeller.OnEnd = function(state, text)
        window:Notify("Wood", ("%d of %d sold for $%s%s"):format(state.done, state.total, Shop.commas(state.spent), text ~= "Done" and ". " .. text or ""), 7)
    end
    WoodFarm.OnFoot = function()
        window:Notify("Autofarm", "None of your trucks can be used, so it works on foot, which is slower. Park an empty one a little apart from the others, then start again", 10)
    end
    WoodFarm.OnEnd = function(state, text)
        if not app.farmOn then
            window:Notify("Autofarm", ("%s sold for $%s%s"):format(state.count, Shop.commas(state.spent), text ~= "Stopped" and ". " .. text or ""), 8)
        end
    end
    WoodWorker.OnEnd = function(state, text)
        local did = state.mode == "Dismember" and "%d cuts made" or "%d pieces sawn into planks"
        window:Notify("Wood", did:format(state.done) .. (text ~= "Done" and ". " .. text or ""), 7)
    end
    Organiser.OnEnd = function(state, text)
        window:Notify("Items", text == "Done" and state.done .. " in place" or text, 5)
    end
    Woodcutter.OnEnd = function(state, text)
        window:Notify("Wood", ("%d of %d %s here%s"):format(state.done, state.total, state.total == 1 and "tree" or "trees", text ~= "Done" and ". " .. text or ""), 7)
    end
    local buying, job, working = BuyView.build(window), AutoBuy, false
    TaskManager:Loop("buy.view", 0.1, function()
        local now = Activity.job()
        if now then
            job, working = now, true
        elseif working then
            working = false
            Activity.ended(job)
        end
        buying.Update(now ~= nil, job.state)
    end)
    TaskManager:Loop("ui.status", 0.5, function()
        local what, _, kind = Activity.now()
        window:SetStatus(what, kind)
    end)
    if update.Farm then
        task.spawn(function()
            for _ = 1, 10 do
                if WoodFarm.start() then
                    break
                end
                task.wait(1)
            end
        end)
    end
    if update.Select then
        Config.set("items.select", true)
    end
    Pacer.complete()
    if update.From and update.From ~= Info.Version then
        Logger.info(("Updated from version %s to %s"):format(update.From, Info.Version))
        window:Notify(Info.Name, ("Updated to version %s"):format(Info.Version), 6)
    end
    TaskManager:Spawn("updater", function()
        watch:Run()
    end)

    return {
        Version = Info.Version,
        Config = Config,
        Logger = Logger,
        Window = window,
        AutoBuy = AutoBuy,
        BTools = BTools,
        DiceCleaner = DiceCleaner,
        ExpandView = ExpandView,
        Fly = Fly,
        Items = Items,
        Organiser = Organiser,
        ArrangeView = ArrangeView,
        Selection = Selection,
        Woodcutter = Woodcutter,
        WoodSeller = WoodSeller,
        WoodWorker = WoodWorker,
        WoodFarm = WoodFarm,
        TreeSelect = TreeSelect,
        Driving = Driving,
        PadSelect = PadSelect,
        Repainter = Repainter,
        Opener = Opener,
        Stats = Stats,
        Busy = busy, -- what an update waits for
        Stop = app.unload,
    }
end
