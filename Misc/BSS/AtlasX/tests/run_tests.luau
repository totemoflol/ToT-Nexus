--[[
    tests/run_tests.luau
    Offline tests for Atlas X. Run through tests/run.sh (it generates
    .generated/Sources.luau first).

    Each test installs a fresh mock world (mock/Roblox.luau), loads the real
    dist/AtlasX.lua build (or Main.lua) with loadstring and drives it in
    virtual time.
]]

local Mock = require("./mock/Roblox")
local Json = require("./mock/Json")
local Sources = require("./.generated/Sources")

local VERBOSE = false
local passed, failed = 0, 0
local failures = {}

local function check(condition, message)
    if not condition then
        error(message or "check failed", 2)
    end
end

local function test(name, fn)
    Mock.Scheduler.queue = {}
    Mock.Scheduler.errors = {}
    Mock.Scheduler.now = 0
    local Sim = Mock.install({ verbose = VERBOSE })
    local ok, err = xpcall(fn, debug.traceback, Sim)
    if ok and #Mock.Scheduler.errors > 0 then
        ok = false
        err = "uncaught errors in background threads:\n" .. table.concat(Mock.Scheduler.errors, "\n---\n")
    end
    if ok and Sim.genv.AtlasX and Sim.genv.AtlasX.Logger then
        for _, entry in ipairs(Sim.genv.AtlasX.Logger.history()) do
            if entry.level == "Error" then
                ok = false
                err = "Atlas X logged an error: " .. entry.message
                break
            end
        end
    end
    -- Unload whatever is still running so it cannot leak into the next test.
    if Sim.genv.AtlasX and type(Sim.genv.AtlasX.Unload) == "function" then
        pcall(Sim.genv.AtlasX.Unload)
    end
    if ok then
        passed += 1
        print("PASS  " .. name)
    else
        failed += 1
        print("FAIL  " .. name)
        table.insert(failures, name .. "\n" .. tostring(err))
    end
end

local function run(source, chunkName)
    local chunk, err = Mock.Sim.load(source, "=" .. chunkName)
    assert(chunk, err)
    return Mock.task.spawn(chunk)
end

local function boot(Sim, seconds)
    run(Sources.bundle, "AtlasX")
    Sim.advance(seconds or 15)
    local handle = Sim.genv.AtlasX
    check(handle ~= nil, "getgenv().AtlasX missing after boot")
    check(handle.Loading == false, "Atlas X did not finish loading")
    return handle
end

local function guis(Sim)
    local list = {}
    for _, child in ipairs(Sim.coreGui:GetChildren()) do
        if child.Name == "AtlasX" then
            table.insert(list, child)
        end
    end
    return list
end

local function tabFrame(Sim, tabName)
    local gui = guis(Sim)[1]
    check(gui, "no Atlas X gui")
    return gui.Main.Content:FindFirstChild("Tab_" .. tabName)
end

-- Finds a control in a tab by its label text. kind: "Switch", "Dropdown", "Modal", "Button".
local function findControl(Sim, tabName, kind, text)
    local frame = tabFrame(Sim, tabName)
    check(frame, "tab not found: " .. tabName)
    for _, instance in ipairs(frame:GetDescendants()) do
        if instance.Name == kind then
            if kind == "Button" and instance.Text == text then
                return instance
            end
            local label = instance:FindFirstChild("Label", true)
            if label and label.Text == text then
                return instance
            end
        end
    end
    error(("%s '%s' not found in tab %s"):format(kind, text, tabName), 2)
end

local function click(button)
    button.MouseButton1Click:Fire()
end

local function hasLog(handle, pattern)
    for _, entry in ipairs(handle.Logger.history()) do
        if string.find(entry.message, pattern, 1, true) then
            return true
        end
    end
    return false
end

local function remoteCalls(Sim, name)
    local calls = {}
    for _, call in ipairs(Sim.remoteLog) do
        if call.name == name then
            table.insert(calls, call)
        end
    end
    return calls
end

-- Mini module loader over the src files (unit tests).
local function sourceRequire()
    local cache = {}
    local function require(name)
        if cache[name] == nil then
            local chunk = assert(Mock.Sim.load(Sources.files[name], "=" .. name))
            cache[name] = chunk(require) or true
        end
        return cache[name]
    end
    return require
end

-------------------------------------------------------------------------------
-- Tests
-------------------------------------------------------------------------------

test("boots and builds every tab progressively", function(Sim)
    run(Sources.bundle, "AtlasX")
    Sim.advance(0.05)
    local early = guis(Sim)[1]
    check(early ~= nil, "window should appear immediately")
    check(Sim.genv.AtlasX.Loading == true, "should still be loading after 50 ms")
    Sim.advance(15)
    local handle = Sim.genv.AtlasX
    check(handle.Loading == false, "not loaded")
    check(#guis(Sim) == 1, "expected exactly one gui")
    local sidebar = guis(Sim)[1].Main.Sidebar
    local tabs = 0
    for _, child in ipairs(sidebar:GetChildren()) do
        if child:IsA("TextButton") then
            tabs += 1
        end
    end
    check(tabs == 11, "expected 11 tabs, got " .. tabs)
    for _, name in ipairs({ "Home", "Farming", "Combat", "RBC", "Quests", "Planters", "Toys", "Hive", "Misc", "Config", "Console" }) do
        local frame = tabFrame(Sim, name)
        check(frame and #frame:GetDescendants() > 5, "tab " .. name .. " is empty")
    end
    -- Console structure the Atlas Hive Monitor looks for.
    local console = tabFrame(Sim, "Console"):FindFirstChild("Console")
    check(console and console:FindFirstChild("ScrollingFrame"), "Console > ScrollingFrame missing")
    check(hasLog(handle, "Loaded in"), "no 'Loaded in' log line")
end)

test("claims a hive, farms, collects tokens and converts", function(Sim)
    local handle = boot(Sim)
    local startHoney = Sim.honey.Value
    handle.Config.set("autofarm.enabled", true)
    Sim.advance(240)
    check(Sim.claimed, "hive was not claimed")
    check((Sim.toolActivations or 0) > 0, "collector never swung")
    check((Sim.tokensCollected or 0) > 0, "no tokens collected")
    check(Sim.honey.Value > startHoney, "no honey made (convert failed)")
    check(hasLog(handle, "Converted honey"), "no convert log")
    check(#remoteCalls(Sim, "PlayerActivesCommand") > 0, "sprinkler never placed")
end)

test("switch click writes config; config change updates switch", function(Sim)
    local handle = boot(Sim)
    local switch = findControl(Sim, "Farming", "Switch", "Rotate fields")
    check(handle.Config.get("autofarm.rotate") == false, "default should be false")
    click(switch)
    Sim.advance(0.1)
    check(handle.Config.get("autofarm.rotate") == true, "click did not enable")
    handle.Config.set("autofarm.rotate", false)
    Sim.advance(0.5)
    check(switch.Track.Knob.Position.X.Scale == 0, "switch did not follow config")
end)

test("dropdown selects a field", function(Sim)
    local handle = boot(Sim)
    local dropdown = findControl(Sim, "Farming", "Dropdown", "Field")
    click(dropdown.Header)
    check(dropdown.Panel.Visible, "panel did not open")
    local picked = false
    for _, option in ipairs(dropdown.Panel.List:GetChildren()) do
        if option.Name == "Option" and option.Text == "Rose Field" then
            click(option)
            picked = true
        end
    end
    check(picked, "Rose Field option missing")
    Sim.advance(0.1)
    check(handle.Config.get("autofarm.field1") == "Rose Field", "field not set")
    check(not dropdown.Panel.Visible, "panel should close after a single pick")
end)

test("modal multi-select edits a set", function(Sim)
    local handle = boot(Sim)
    local modal = findControl(Sim, "Toys", "Modal", "Toys")
    click(modal)
    local overlay = guis(Sim)[1].Main.Overlay
    check(overlay.Visible, "overlay not visible")
    local picker = overlay:FindFirstChild("Picker")
    for _, option in ipairs(picker.List:GetChildren()) do
        if option.Name == "Option" and string.find(option.Text, "Blueberry Dispenser", 1, true) then
            click(option)
        end
    end
    Sim.advance(0.1)
    check(handle.Config.isMember("toys.list", "Blueberry Dispenser"), "option not added")
    check(handle.Config.isMember("toys.list", "Wealth Clock"), "existing option lost")
    click(picker:FindFirstChild("Done"))
    check(not overlay.Visible, "overlay not closed")
end)

test("config is not written during startup, then saved and restored", function(Sim)
    run(Sources.bundle, "AtlasX")
    Sim.advance(0.3)
    local handle = Sim.genv.AtlasX
    check(handle.Loading, "expected to still be loading")
    handle.Config.set("ui.theme", "Mint")
    Sim.advance(0.3)
    check(Sim.files["AtlasX/configs/Default.json"] == nil, "config written while loading")
    Sim.advance(15)
    local saved = Sim.files["AtlasX/configs/Default.json"]
    check(saved ~= nil, "config not saved after load")
    check(Json.decode(saved).ui.theme == "Mint", "saved theme wrong")
    handle.Unload()
    Sim.advance(1)
    local second = boot(Sim)
    check(second.Config.get("ui.theme") == "Mint", "theme not restored on next run")
end)

test("damaged config falls back to the backup copy", function(Sim)
    Sim.folders["AtlasX"] = true
    Sim.folders["AtlasX/configs"] = true
    Sim.files["AtlasX/configs/Default.json"] = "{broken"
    Sim.files["AtlasX/configs/Default.json.bak"] = Json.encode({ ui = { theme = "Rose" } })
    local handle = boot(Sim)
    check(handle.Config.get("ui.theme") == "Rose", "backup not used")
    check(handle.Config.get("autofarm.field1") == "Sunflower Field", "defaults not merged")
end)

test("running again while loaded reloads cleanly", function(Sim)
    local first = boot(Sim)
    run(Sources.bundle, "AtlasX")
    Sim.advance(15)
    local second = Sim.genv.AtlasX
    check(second ~= first and second.Loading == false, "second copy not loaded")
    check(#guis(Sim) == 1, "expected exactly one gui, got " .. #guis(Sim))
end)

test("running while loading is ignored", function(Sim)
    run(Sources.bundle, "AtlasX")
    Sim.advance(0.1)
    run(Sources.bundle, "AtlasX")
    Sim.advance(15)
    check(#guis(Sim) == 1, "expected exactly one gui")
    local warned = false
    for _, note in ipairs(Sim.notifications) do
        if string.find(note.data.Text, "already loading") then
            warned = true
        end
    end
    check(warned, "no 'already loading' notification")
end)

test("unload stops every task and restores the player", function(Sim)
    local handle = boot(Sim)
    handle.Config.set("autofarm.enabled", true)
    handle.Config.set("items.autouse", true)
    handle.Config.set("items.list", { Gumdrops = true })
    handle.Config.set("vars.walkspeedenabled", true)
    Sim.advance(10)
    check(Sim.humanoid.WalkSpeed == 70, "walk speed not applied")
    handle.Unload()
    Sim.advance(1)
    local calls = #Sim.remoteLog
    local position = Sim.root.Position
    Sim.advance(30)
    check(#guis(Sim) == 0, "gui not destroyed")
    check(Sim.genv.AtlasX == nil, "handle not cleared")
    check(#Sim.remoteLog == calls, "remotes still firing after unload")
    check((Sim.root.Position - position).Magnitude < 0.01, "character still moving after unload")
    check(Sim.humanoid.WalkSpeed == 16, "walk speed not restored")
end)

test("reload from the handle", function(Sim)
    local handle = boot(Sim)
    handle.Reload()
    Sim.advance(15)
    local second = Sim.genv.AtlasX
    check(second and second ~= handle and second.Loading == false, "reload failed")
    check(#guis(Sim) == 1, "expected one gui after reload")
end)

test("toys are claimed once and respect the cooldown", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("toys.list", { ["Wealth Clock"] = true })
    handle.Config.set("toys.enabled", true)
    Sim.advance(60)
    check(Sim.toyUses["Wealth Clock"] == 1, "Wealth Clock uses: " .. tostring(Sim.toyUses["Wealth Clock"]))
    check(Sim.files["AtlasX/cache/toys-TestPlayer.json"] ~= nil, "toy cache not saved")
    Sim.advance(120)
    check(Sim.toyUses["Wealth Clock"] == 1, "used again during cooldown")
end)

test("royal jelly roller stops at a legendary", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("hive.targets", { ["Any Legendary"] = true })
    handle.Config.set("hive.roller", true)
    Sim.advance(20)
    check(Sim.cell(1, 1).CellType.Value == "LionBee", "cell is " .. Sim.cell(1, 1).CellType.Value)
    check(handle.Config.get("hive.roller") == false, "roller did not stop")
    check(#remoteCalls(Sim, "PlayerSettingsEvent") >= 4, "roll prompts not disabled")
end)

test("gifted basic mode stops when the cell is gifted", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("hive.rollermode", "Gifted Basic")
    handle.Config.set("hive.cellx", 2)
    handle.Config.set("hive.roller", true)
    Sim.advance(20)
    check(Sim.cell(2, 1):FindFirstChild("GiftedCell") ~= nil, "not gifted")
    check(handle.Config.get("hive.roller") == false, "roller did not stop")
end)

test("egg hatcher fills empty cells until eggs run out", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("hive.hatch", true)
    Sim.advance(30)
    check(Sim.eggs == 0, "eggs left: " .. Sim.eggs)
    check(handle.Config.get("hive.hatch") == false, "hatcher did not stop")
end)

test("hive slots are bought and logged for the Hive Monitor", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("hive.buyslots", true)
    Sim.advance(30)
    check(#remoteCalls(Sim, "ItemPackageEvent") >= 5, "not enough purchases")
    check(handle.Config.get("hive.buyslots") == false, "did not stop when out of honey")
    check(hasLog(handle, "Purchasing hive slot"), "no Hive Monitor compatible log line")
end)

test("Stop Everything button switches automation off", function(Sim)
    local handle = boot(Sim)
    local flags = {
        "autofarm.enabled", "toys.enabled", "autoquest.enabled", "items.autouse", "combat.bugrun", "planters.enabled",
        "autoquest.farm", "progression.enabled", "puffshrooms.enabled", "memorymatch.enabled", "rbc.enabled",
    }
    for _, flag in ipairs(flags) do
        handle.Config.set(flag, true)
    end
    Sim.advance(2)
    click(findControl(Sim, "Home", "Button", "Stop Everything"))
    Sim.advance(1)
    for _, flag in ipairs(flags) do
        check(handle.Config.get(flag) == false, flag .. " still on")
    end
    check(handle.Config.get("misc.antiafk") == true, "anti-AFK should not be touched")
end)

test("webhook test button posts an embed", function(Sim)
    local handle = boot(Sim)
    handle.Config.set("webhook.url", "https://discord.com/api/webhooks/123/abc-DEF_1")
    click(findControl(Sim, "Misc", "Button", "Send Test"))
    Sim.advance(1)
    check(#Sim.requests == 1, "expected one request")
    local body = Json.decode(Sim.requests[1].Body)
    check(body.embeds and body.embeds[1].fields, "no embed")
end)

test("hunter goes to a Vicious Bee and reports the kill", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    local monster = Mock.Instance.new("Model", Sim.monsters)
    monster.Name = "Vicious Bee (Lvl 3)"
    local monsterRoot = Mock.Instance.new("Part", monster)
    monsterRoot.Name = "HumanoidRootPart"
    monsterRoot.Position = Mock.Vector3.new(50, 3, 50)
    local monsterHumanoid = Mock.Instance.new("Humanoid", monster)
    handle.Config.set("combat.killvicious", true)
    Sim.advance(15)
    local distance = (Sim.root.Position - monsterRoot.Position).Magnitude
    check(distance < 20, "not near the monster: " .. distance)
    monsterHumanoid.Health = 0
    Sim.advance(5)
    check(hasLog(handle, "Defeated Vicious Bee"), "kill not reported")
end)

test("planter is planted and harvested after its timer", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("planters.slot1", { enabled = true, planter = "Paper Planter", field = "Sunflower Field", hours = 0.5 })
    handle.Config.set("planters.enabled", true)
    Sim.advance(30)
    local planted = false
    for _, call in ipairs(remoteCalls(Sim, "PlayerActivesCommand")) do
        if call.args[1].Name == "Paper Planter" then
            planted = true
        end
    end
    check(planted, "planter not planted")
    check(hasLog(handle, "Planted Paper Planter"), "no plant log")
    Sim.advance(1800)
    check(hasLog(handle, "Harvest") or hasLog(handle, "harvest"), "no harvest attempt")
end)

test("Main.lua remote mode downloads modules and starts", function(Sim)
    local base = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/src/"
    for name, source in pairs(Sources.files) do
        Sim.http[base .. name .. ".lua"] = source
    end
    run(Sources.main, "Main")
    Sim.advance(15)
    local handle = Sim.genv.AtlasX
    check(handle and handle.Loading == false, "remote mode did not load")
    check(#guis(Sim) == 1, "expected one gui")
end)

test("Main.lua local mode reads the workspace copy", function(Sim)
    for name, source in pairs(Sources.files) do
        Sim.files["AtlasX/src/" .. name .. ".lua"] = source
    end
    Sim.genv.AtlasXOptions = { Source = "local" }
    run(Sources.main, "Main")
    Sim.advance(15)
    local handle = Sim.genv.AtlasX
    check(handle and handle.Loading == false, "local mode did not load")
end)

test("Main.lua fails cleanly when modules cannot be downloaded", function(Sim)
    run(Sources.main, "Main")
    Sim.advance(5)
    check(Sim.genv.AtlasX == nil, "handle should be cleared")
    check(#guis(Sim) == 0, "no gui expected")
    local reported = false
    for _, note in ipairs(Sim.notifications) do
        if string.find(note.data.Text, "failed to start") then
            reported = true
        end
    end
    check(reported, "failure not reported")
end)

test("unit: helpers", function(Sim)
    local require = sourceRequire()
    local Util = require("Core/Util")
    check(Util.formatNumber(999) == "999", "999")
    check(Util.formatNumber(1234) == "1.23k", Util.formatNumber(1234))
    check(Util.formatNumber(5.5e9) == "5.5B", Util.formatNumber(5.5e9))
    check(Util.formatNumber(-2500000) == "-2.5M", Util.formatNumber(-2500000))
    local merged = Util.merge({ a = { x = 1, y = 2 }, s = { set = { A = true, B = true } } }, { a = { x = 5 }, s = { set = { B = true } } })
    check(merged.a.x == 5 and merged.a.y == 2, "category merge")
    check(merged.s.set.A == nil and merged.s.set.B == true, "sets must be replaced, not merged")
    local typed = Util.merge({ a = { n = 1 } }, { a = { n = "bad" } })
    check(typed.a.n == 1, "type mismatch should keep default")

    local Patterns = require("Features/Farming/Patterns")
    for name in pairs(Patterns.Builtin) do
        for _, point in ipairs(Patterns.get(name)) do
            check(math.abs(point[1]) <= 1.0001 and math.abs(point[2]) <= 1.0001, name .. " point out of range")
        end
    end
    local Codes = require("Features/Misc/Codes")
    local codes = Codes.parse("AAA, BBB\nCCC")
    check(#codes == 3 and codes[3] == "CCC", "codes parse")
    local Webhook = require("Features/Webhook/Webhook")
    check(Webhook.validUrl("https://discord.com/api/webhooks/1/abc"), "valid url")
    check(not Webhook.validUrl("https://example.com/hook"), "invalid url accepted")
    local Data = require("Game/Data")
    check(Data.bestField("Red", 0) == "Mushroom Field", "best red field at 0 bees")
    check(Data.bestField("Red", 5) == "Strawberry Field", "best red field at 5 bees")
    check(Data.bestField(nil, 40) ~= nil, "best field at 40 bees")
    local RoboChallenge = require("Features/Combat/RoboChallenge")
    local names = RoboChallenge.parseList(" Bee Attack , Pollen\nX ")
    check(#names == 3 and names[1] == "bee attack" and names[3] == "x", "rbc list parse")
    local Config = require("Configuration/ConfigManager")
    check(not Config.validateName("bad/name"), "bad name accepted")
    check(select(2, Config.validateName(string.rep("a", 40))) == "Config name too long", "long name")
end)


local function textboxByPlaceholder(Sim, tabName, placeholder)
    for _, instance in ipairs(tabFrame(Sim, tabName):GetDescendants()) do
        if instance:IsA("TextBox") and instance.PlaceholderText == placeholder then
            return instance
        end
    end
    error("textbox not found: " .. placeholder, 2)
end

local function typeInto(box, text)
    box.Text = text
    box.FocusLost:Fire(true)
end

local function notified(Sim, pattern)
    for _, note in ipairs(Sim.notifications) do
        if string.find(note.data.Text or "", pattern, 1, true) then
            return true
        end
    end
    return false
end

-- Atlas X's own toasts (Notify.lua) are GUI frames, not SetCore notifications.
local function toast(Sim, text)
    for _, instance in ipairs(guis(Sim)[1]:GetDescendants()) do
        if instance:IsA("TextLabel") and string.find(instance.Text, text, 1, true) then
            return true
        end
    end
    return false
end

test("quest farming follows the active quest tasks", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    Sim.addQuest("Bear Quest", "Black Bear", {
        { Type = "Collect Pollen", Zone = "Dandelion Field", Amount = 1000 },
        { Type = "Collect Pollen", Color = "Red", Amount = 1000 },
    })
    handle.Config.set("autoquest.farm", true)
    Sim.advance(60)
    check((Sim.fieldsVisited["Dandelion Field"] or 0) > 5, "did not farm Dandelion Field")
    check(hasLog(handle, "Quest farming: Bear Quest"), "no quest farming log")
    check(Sim.honey.Value > 5000, "did not convert while quest farming")
    Sim.questProgress["Bear Quest"][1] = { 1 }
    Sim.advance(60)
    -- 5 bees in the mock hive: best red field is Strawberry Field (5 bee zone)
    check((Sim.fieldsVisited["Strawberry Field"] or 0) > 5, "did not move on to the red field")
    handle.Config.set("autoquest.farm", false)
    Sim.advance(5)
    local position = Sim.root.Position
    Sim.advance(20)
    check((Sim.root.Position - position).Magnitude < 1, "kept farming after quest farming was switched off")
end)

test("quest farming plays Memory Match for a Match Pairs task", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    Sim.addQuest("Match Quest", "Black Bear", { { Type = "Match Pairs", Amount = 2 } })
    handle.Config.set("autoquest.farm", true)
    Sim.advance(90)
    check(Sim.toyUses["Memory Match"] == 1, "Memory Match uses: " .. tostring(Sim.toyUses["Memory Match"]))
    check(Sim.memoryMatched == 4, "pairs matched: " .. tostring(Sim.memoryMatched))
    -- 4 pairs: an optimal player needs at most 4 + 2 * (4 - 1) = 10 flips... allow some slack
    check(Sim.memoryFlips <= 14, "too many flips: " .. tostring(Sim.memoryFlips))
    check(hasLog(handle, "Memory Match: Memory Match: 4 pairs"), "no result log")
end)

test("memory match respects its cooldown", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("memorymatch.mega", false)
    handle.Config.set("memorymatch.enabled", true)
    Sim.advance(90)
    check(Sim.toyUses["Memory Match"] == 1, "not played once")
    check(Sim.files["AtlasX/cache/memorymatch-TestPlayer.json"] ~= nil, "cooldown not saved")
    Sim.advance(600)
    check(Sim.toyUses["Memory Match"] == 1, "played again during the cooldown")
end)

test("puffshrooms are filtered, found and farmed down", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    local common = Sim.spawnPuffshroom("Sunflower Field", "Common", 2, 20)
    Sim.spawnPuffshroom("Rose Field", "Epic", 5, 40)
    handle.Config.set("puffshrooms.rarities", { Epic = true, Legendary = true })
    handle.Config.set("puffshrooms.enabled", true)
    Sim.advance(90)
    check(hasLog(handle, "Epic Puffshroom (lvl: 5): Found in Rose Field"), "no found log")
    check(Sim.puffshroomsCleared == 1, "cleared: " .. tostring(Sim.puffshroomsCleared))
    check(common.Parent ~= nil, "filtered Common puffshroom was farmed")
    check(hasLog(handle, "cleared"), "no cleared log")
end)

test("auto progression buys the route in order and equips", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("progression.bestfield", true)
    handle.Config.set("progression.enabled", true)
    Sim.advance(30)
    local bought = table.concat(Sim.purchases, ",")
    check(bought == "Jar,Rake,Clippers", "purchases: " .. bought)
    check(Sim.equipped.Collector == "Clippers" and Sim.equipped.Accessory == "Jar", "not equipped")
    check(hasLog(handle, "Saving for Basic Boots"), "not waiting for Basic Boots")
    check(Sim.files["AtlasX/cache/progression-TestPlayer.json"] ~= nil, "progress not saved")
    -- farm best field for 5 bees while saving up
    Sim.advance(30)
    check((Sim.fieldsVisited["Strawberry Field"] or 0) > 3, "did not farm the best field")
    Sim.honey.Value += 5000
    Sim.advance(40)
    check(table.find(Sim.purchases, "Basic Boots") ~= nil, "Basic Boots not bought")
end)

test("progression route import, export and skipping", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    local box = textboxByPlaceholder(Sim, "Quests", "Paste route JSON here")
    typeInto(box, "not a route")
    click(findControl(Sim, "Quests", "Button", "Import"))
    Sim.advance(0.5)
    check(toast(Sim, "Invalid route data"), "invalid route accepted")
    typeInto(box, '[{"Type":"Rake","Category":"Collector"},{"Type":"Mystery","Category":"Collector","Honey":10},{"Type":"Jar","Category":"Accessory"}]')
    click(findControl(Sim, "Quests", "Button", "Import"))
    Sim.advance(0.5)
    check(toast(Sim, "Route imported"), "route not imported")
    check(#handle.Config.get("progression.route") == 3, "route not stored")
    click(findControl(Sim, "Quests", "Button", "Export"))
    Sim.advance(0.5)
    check(Sim.clipboard and string.find(Sim.clipboard, "Mystery", 1, true), "export missing")
    handle.Config.set("progression.interval", 5)
    handle.Config.set("progression.enabled", true)
    Sim.advance(40)
    check(hasLog(handle, "skipped Mystery"), "Mystery not skipped")
    check(table.concat(Sim.purchases, ",") == "Rake,Jar", "purchases: " .. table.concat(Sim.purchases, ","))
end)

test("robo bear challenge: start, fight, upgrade", function(Sim)
    Sim.owner.Value = Sim.player
    local handle = boot(Sim)
    handle.Config.set("rbc.upgrades", "Bee Attack, Pollen")
    handle.Config.set("rbc.upgradesenabled", true)
    handle.Config.set("rbc.usemask", true)
    handle.Config.set("rbc.autostart", true)
    handle.Config.set("rbc.enabled", true)
    Sim.advance(90)
    check(Sim.rbcStarted, "challenge not started")
    check(Sim.rbcKills == 2, "kills: " .. tostring(Sim.rbcKills))
    check(Sim.rbcUpgrade == "Bee Attack Boost", "upgrade: " .. tostring(Sim.rbcUpgrade))
    check(hasLog(handle, "Robo Bear Challenge started"), "no start log")
    check(hasLog(handle, "Robo Bear Challenge ended"), "no end log")
    local maskEquipped = false
    for _, call in ipairs(remoteCalls(Sim, "ItemPackageEvent")) do
        if call.args[1] == "Equip" and call.args[2].Type == "Demon Mask" then
            maskEquipped = true
        end
    end
    check(maskEquipped, "challenge mask not equipped")
end)

test("rbc warns when upgrades are enabled with an empty list", function(Sim)
    local handle = boot(Sim)
    handle.Config.set("rbc.upgradesenabled", true)
    Sim.advance(0.5)
    check(toast(Sim, "No upgrades selected"), "no warning")
end)

-------------------------------------------------------------------------------
-- Maintenance fixes (number format, config names, loops, loader guard, pacer)
-------------------------------------------------------------------------------

test("unit: formatNumber boundaries", function(Sim)
    local Util = sourceRequire()("Core/Util")
    local cases = {
        { 0, "0" },
        { 999.4, "999" },
        { 1000, "1k" },
        { 999500, "999.5k" }, -- used to print "0.99M"
        { 999999, "999.99k" },
        { 1e6, "1M" },
        { -999500, "-999.5k" },
        { 2.5e12, "2.5T" },
    }
    for _, case in ipairs(cases) do
        local got = Util.formatNumber(case[1])
        check(got == case[2], ("formatNumber(%s) = %s, expected %s"):format(tostring(case[1]), got, case[2]))
    end
    local huge = Util.formatNumber(5e33)
    check(string.sub(huge, -1) == "N" and not string.find(huge, "?", 1, true), "largest suffix: " .. huge)
end)

test("unit: config names are validated before touching files", function(Sim)
    local Config = sourceRequire()("Configuration/ConfigManager")
    Sim.files["AtlasX/secret.json"] = "{}"
    local ok, err = Config.delete("../secret")
    check(not ok and err == "Invalid config name", "path traversal delete accepted: " .. tostring(err))
    check(Sim.files["AtlasX/secret.json"] ~= nil, "file outside configs was deleted")
    check(not Config.delete(nil), "nil name accepted")
    check(not Config.load({}), "table name accepted")

    local okSet = Config.setAutoload("Player1", "../../evil")
    check(not okSet, "invalid autoload name stored")
    Sim.files["AtlasX/autoload.json"] = Json.encode({ Player1 = "../../evil", Player2 = " Farm " })
    check(Config.getAutoload("Player1") == nil, "invalid stored autoload name returned")
    check(Config.getAutoload("Player2") == "Farm", "valid autoload name not trimmed")
    check(Config.setAutoload("Player2", nil), "clearing autoload failed")
    check(Config.getAutoload("Player2") == nil, "autoload not cleared")
end)

test("missing config file is restored from its backup", function(Sim)
    Sim.folders["AtlasX"] = true
    Sim.folders["AtlasX/configs"] = true
    Sim.files["AtlasX/configs/Default.json.bak"] = Json.encode({ ui = { theme = "Rose" } })
    local handle = boot(Sim)
    check(handle.Config.get("ui.theme") == "Rose", "backup not used when the main file is missing")
    check(handle.Config.currentName() == "Default", "wrong profile name")
end)

test("invalid autoload entry falls back to Default", function(Sim)
    Sim.folders["AtlasX"] = true
    Sim.files["AtlasX/autoload.json"] = Json.encode({ [Sim.player.Name] = "../../outside" })
    local handle = boot(Sim)
    check(handle.Config.currentName() == "Default", "invalid autoload profile was used: " .. handle.Config.currentName())
    for path in pairs(Sim.files) do
        check(not string.find(path, "outside", 1, true), "wrote outside the configs folder: " .. path)
    end
end)

test("unit: a loop survives an interval function that errors", function(Sim)
    local require = sourceRequire()
    local TaskManager = require("Core/TaskManager")
    local Logger = require("Core/Logger")
    local steps, calls = 0, 0
    TaskManager:Loop("test", function()
        calls += 1
        if calls == 1 then
            error("bad slider value")
        end
        return 0.1
    end, function()
        steps += 1
    end)
    Sim.advance(2)
    TaskManager:Cancel("test")
    check(steps >= 3, "loop stopped after the interval error (steps = " .. steps .. ")")
    local logged = false
    for _, entry in ipairs(Logger.history()) do
        if string.find(entry.message, "interval error", 1, true) then
            logged = true
        end
    end
    check(logged, "interval error not logged")
end)

test("unit: pacer builds within the per-frame budget", function(Sim)
    local Pacer = sourceRequire()("Loading/Pacer")
    -- The mock clock does not move inside a frame, so the hard cap applies.
    Mock.task.spawn(function()
        for _ = 1, 100 do
            Pacer.step()
        end
    end)
    check(Pacer.opsBuilt() == Pacer.MAX_OPS_PER_FRAME, "first frame built " .. Pacer.opsBuilt())
    Sim.advance(1)
    check(Pacer.opsBuilt() == 100, "pacer did not finish")

    -- A frame that has used its CPU budget yields after the minimum count.
    local slow = sourceRequire()("Loading/Pacer")
    slow.FRAME_BUDGET = 0
    Mock.task.spawn(function()
        for _ = 1, 100 do
            slow.step()
        end
    end)
    check(slow.opsBuilt() == slow.OPS_PER_FRAME, "slow frame built " .. slow.opsBuilt())

    -- After loading completes, building is never paced.
    slow.complete()
    local before = slow.opsBuilt()
    Mock.task.spawn(function()
        for _ = 1, 50 do
            slow.step()
        end
    end)
    check(slow.opsBuilt() == before + 50, "pacing after completion")
end)

test("Main.lua fails cleanly when a download hangs", function(Sim)
    local base = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/src/"
    for name, source in pairs(Sources.files) do
        Sim.http[base .. name .. ".lua"] = source
    end
    Sim.http[base .. "Core/Util.lua"] = function()
        Mock.task.wait(1e6) -- never answers
        return ""
    end
    run(Sources.main, "Main")
    Sim.advance(65)
    check(Sim.genv.AtlasX == nil, "handle should be cleared after the timeout")
    check(notified(Sim, "timed out"), "timeout not reported")
    check(#guis(Sim) == 0, "no gui expected")
    -- The guard is released, so running again works.
    Sim.http[base .. "Core/Util.lua"] = Sources.files["Core/Util"]
    run(Sources.main, "Main")
    Sim.advance(15)
    check(Sim.genv.AtlasX and Sim.genv.AtlasX.Loading == false, "second run did not load")
end)

test("Main.lua rejects invalid options with a clear message", function(Sim)
    Sim.genv.AtlasXOptions = { Source = "github" }
    run(Sources.main, "Main")
    Sim.advance(2)
    check(Sim.genv.AtlasX == nil, "handle should be cleared")
    check(notified(Sim, "Source must be"), "bad Source not reported")
end)

test("a stuck load is taken over and cannot start a second copy", function(Sim)
    local base = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/src/"
    for name, source in pairs(Sources.files) do
        Sim.http[base .. name .. ".lua"] = source
    end
    local manifest = Sources.files["Manifest"]
    Sim.http[base .. "Manifest.lua"] = function()
        Mock.task.wait(200) -- the first run's manifest download stalls
        return manifest
    end
    run(Sources.main, "Main")
    Sim.advance(10)
    run(Sources.bundle, "AtlasX")
    Sim.advance(1)
    check(notified(Sim, "already loading"), "a fresh load must still block new runs")

    Sim.advance(125) -- the first run is now older than STALE_LOAD_SECONDS
    run(Sources.bundle, "AtlasX")
    Sim.advance(15)
    local handle = Sim.genv.AtlasX
    check(handle and handle.Loading == false, "takeover run did not load")

    Sim.advance(90) -- the stalled run wakes up, downloads, and must stop
    check(Sim.genv.AtlasX == handle, "the stalled run replaced the handle")
    check(#guis(Sim) == 1, "expected exactly one gui, got " .. #guis(Sim))
end)

test("reload from the handle goes through the guarded entry", function(Sim)
    local first = boot(Sim)
    first.Reload()
    Sim.advance(15)
    local second = Sim.genv.AtlasX
    check(second and second ~= first and second.Loading == false, "reload did not produce a new loaded copy")
    check(second.LaunchToken ~= nil and second.LaunchToken ~= first.LaunchToken, "reload did not get its own launch token")
    check(#guis(Sim) == 1, "expected exactly one gui")
end)

print(("\n%d passed, %d failed"):format(passed, failed))
for _, failure in ipairs(failures) do
    print("\n--- " .. failure)
end
if failed > 0 then
    error("tests failed", 0)
end
