-- Several accounts on one device, each with its own copy of the config modules, all working on the same
-- files: the test build and the normal one side by side.
SIM.layoutEvery = 0
local SOURCE = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/src/"
local SOON = 7 -- s, after which a change has to be everywhere

local running = {}
local function start(player, beta)
    if running[player] then
        running[player].Config.shutdown()
    end
    local cache = {}
    local function load(name)
        if cache[name] == nil then
            local text = name == "Configuration/Channel" and ('return "%s"'):format(beta and "beta" or "stable") or SIM.http[SOURCE .. name .. ".lua"]
            cache[name] = assert(loadstring(text, "=" .. player .. "/" .. name))(load)
        end
        return cache[name]
    end
    local account = { Player = player, Config = load("Configuration/ConfigManager"), Require = load }
    account.Config.initialize(player)
    load("Loading/Pacer").complete()
    running[player] = account
    return account.Config, account
end
local function file(name)
    return SIM.require("Core/Util").jsonDecode(FILESYS["AtlasX/configs/" .. name .. ".json"] or "")
end
-- seconds until `test` is true (at most `limit`)
local function after(test, limit)
    local from = NOW
    SIM.runUntil(test, limit or 30)
    return test() and NOW - from or math.huge
end

SIM.boot() -- the modules for the helpers; its own files go away again
for path in pairs(FILESYS) do
    if path:sub(1, 6) == "AtlasX" then
        FILESYS[path] = nil
    end
end
getgenv().AtlasX.Unload()
SIM.run(1)
for path in pairs(FILESYS) do
    if path:sub(1, 6) == "AtlasX" then
        FILESYS[path] = nil
    end
end

-- the first account, on the test build; two more on the normal one
local a = start("Current", true)
SIM.run(3)
SIM.check("the first one makes a config", a.currentName() == "ToT Hub" and FILESYS["AtlasX/configs/ToT Hub.json"] ~= nil)
SIM.check("in the folder of both builds", FILESYS["AtlasXBeta/configs/ToT Hub.json"] == nil)
local b, c = start("AltOne"), start("AltTwo")
SIM.run(3)
SIM.check("the others use it too", b.currentName() == "ToT Hub" and c.currentName() == "ToT Hub")

-- an edit on one
local worst = 0
for index, step in ipairs({
    { a, "autofarm.field1", "Rose Field" },
    { b, "vars.walkspeed", 64 },
    { c, "toys.list", { ["Wealth Clock"] = true } },
    { a, "autofarm.fieldchoice", "Best Blue Field" },
    { b, "autofarm.enabled", true },
}) do
    local path, value = step[2], step[3]
    SIM.run(index * 1.3) -- at different moments of the others' rhythm
    step[1].set(path, value)
    local time = after(function()
        for _, account in pairs(running) do
            local now = account.Config.get(path)
            if type(value) == "table" and not now["Wealth Clock"] or type(value) ~= "table" and now ~= value then
                return false
            end
        end
        return true
    end)
    worst = math.max(worst, time)
end
SIM.check(("every edit is on all three, after %.1f s at most"):format(worst), worst <= SOON)

-- two at the same moment, different settings
a.set("vars.jumppower", 90)
b.set("convert.convertAt", 88)
SIM.run(12)
SIM.check("two edits at once: nobody loses one", c.get("vars.jumppower") == 90 and c.get("convert.convertAt") == 88 and a.get("convert.convertAt") == 88 and b.get("vars.jumppower") == 90)

-- a listener hears of it
local heard = nil
c.onChanged("vars.walkspeed", function(value)
    heard = value
end)
a.set("vars.walkspeed", 55)
SIM.run(SOON)
SIM.check("the features and switches there hear of it", heard == 55)

-- what stays each account's own
for path, value in pairs({ ["hive.autobuild"] = true, ["hive.roller"] = true, ["toys.autodelete"] = true, ["amulet.moon"] = true, ["ui.folders"] = { ["Quests/Quests"] = "closed" }, ["hive.rjused"] = 40 }) do
    a.set(path, value)
end
SIM.run(12)
SIM.check("rolling and deleting stays on the account", b.get("hive.autobuild") == false and c.get("hive.roller") == false and c.get("toys.autodelete") == false and b.get("amulet.moon") == false)
SIM.check("its window and its counters too", next(b.get("ui.folders")) == nil and b.get("hive.rjused") == 0)
SIM.check("the config does not hold them", file("ToT Hub").atlasx.hive.autobuild == false and file("ToT Hub").atlasx.hive.roller == false)
SIM.check("nor what is copied out of it", not a.encode():find('"autobuild":true', 1, true))
a = start("Current", true)
SIM.run(3)
SIM.check("they are back after a restart", a.get("hive.autobuild") == true and a.get("ui.folders")["Quests/Quests"] == "closed" and a.get("hive.rjused") == 40)
SIM.check("as is the shared rest", a.get("vars.walkspeed") == 55 and a.get("autofarm.field1") == "Rose Field")
local new = start("Fresh")
SIM.run(3)
SIM.check("a new account does not start rolling", new.get("hive.autobuild") == false and new.get("hive.roller") == false and new.get("vars.walkspeed") == 55)

-- a switch a feature gives up on
a.set("hive.buyslots", true)
SIM.run(SOON)
b.setLocal("hive.buyslots", false)
b.set("vars.jumppower", 70) -- it saves something else
SIM.run(12)
SIM.check("given up on one: the others go on", b.get("hive.buyslots") == false and a.get("hive.buyslots") == true and file("ToT Hub") ~= nil and c.get("hive.buyslots") == true and c.get("vars.jumppower") == 70)

-- the number of sprouts starts its own count everywhere
a.set("sprouts.amount", 5)
a.set("sprouts.left", 5)
SIM.run(SOON)
a.set("sprouts.left", 2)
SIM.run(SOON)
SIM.check("sprouts: each counts for itself", b.get("sprouts.amount") == 5 and b.get("sprouts.left") == 5 and a.get("sprouts.left") == 2)

-- another config
SIM.check("a config of its own", a.create("Blue"))
a.set("autofarm.field1", "Pine Tree Forest")
SIM.run(12)
SIM.check("only for that account", a.currentName() == "Blue" and b.currentName() == "ToT Hub" and b.get("autofarm.field1") == "Rose Field")
local toldName = nil
b.onLoaded(function(name)
    toldName = name
end)
b.set("hive.hatch", true)
SIM.run(3)
c.setAutoload("AltOne", "Blue")
local time = after(function()
    return b.currentName() == "Blue"
end)
SIM.check(("chosen for an account from another one: it switches after %.1f s"):format(time), time <= SOON and toldName == "Blue")
SIM.check("with its settings", b.get("autofarm.field1") == "Pine Tree Forest")
SIM.check("and does not hatch or roll with it", b.get("hive.hatch") == false)
b.set("autofarm.field1", "Bamboo Field")
SIM.run(SOON)
SIM.check("both are in step on it", a.get("autofarm.field1") == "Bamboo Field" and c.get("autofarm.field1") == "Rose Field")
b = start("AltOne")
SIM.run(3)
SIM.check("still on it after a restart", b.currentName() == "Blue" and b.get("autofarm.field1") == "Bamboo Field")
c.load("Blue")
SIM.run(3)
c = start("AltTwo")
SIM.run(3)
SIM.check("Load counts for the next start as well", c.currentName() == "Blue")
local later = start("Later")
SIM.run(3)
SIM.check("a new account starts with the config used last", later.currentName() == "Blue" and later.get("autofarm.field1") == "Bamboo Field")

-- a change made just before another config is loaded
later.set("vars.walkspeed", 77)
later.load("ToT Hub")
SIM.run(SOON)
SIM.check("a change just before loading another one is not lost", a.get("vars.walkspeed") == 77 and later.get("vars.walkspeed") == 55)

-- renamed on one
b.set("vars.jumppower", 101)
SIM.check("renamed", a.rename("Blue", "Sea"))
SIM.run(12)
SIM.check("all that use it follow", b.currentName() == "Sea" and c.currentName() == "Sea" and later.currentName() == "ToT Hub")
SIM.check("the old name does not come back", FILESYS["AtlasX/configs/Blue.json"] == nil and FILESYS["AtlasX/last-config.txt"] ~= "Blue.json")
c.set("autofarm.field1", "Clover Field")
SIM.run(SOON)
SIM.check("still in step", a.get("autofarm.field1") == "Clover Field" and b.get("autofarm.field1") == "Clover Field")
SIM.check("a change that was on its way when it was renamed arrives", a.get("vars.jumppower") == 101 and b.get("vars.jumppower") == 101)

-- the plan of the hive
local HivePlans = { a = running.Current.Require("Features/Hive/HivePlans"), b = running.AltOne.Require("Features/Hive/HivePlans") }
a.set("hive.autobuild", false)
HivePlans.a.set({ ["1,1"] = "CoolBee", ["2,1"] = "RadBee" })
SIM.run(SOON)
SIM.check("the plan is the same everywhere", HivePlans.b.current()["1,1"] == "CoolBee")
b.set("hive.autobuild", true)
HivePlans.a.put("2,1", "HastyBee")
SIM.run(SOON)
SIM.check("one cell changed on another account: it is built here", HivePlans.b.current()["2,1"] == "HastyBee" and b.get("hive.autobuild") == true)
HivePlans.a.put("2,1", nil)
SIM.run(SOON)
SIM.check("a cell taken out as well", HivePlans.b.current()["2,1"] == nil and b.get("hive.autobuild") == true)
HivePlans.a.set({ ["1,1"] = "BuoyantBee", ["2,1"] = "TadpoleBee" })
SIM.run(SOON)
SIM.check("a whole other hive: nothing is rolled for it here unasked", HivePlans.b.current()["1,1"] == "BuoyantBee" and b.get("hive.autobuild") == false)

-- files that are not as they should be
local good = FILESYS["AtlasX/configs/Sea.json"]
FILESYS["AtlasX/configs/Sea.json"] = good:sub(1, #good // 2)
SIM.run(6)
SIM.check("a half written file changes nothing", a.get("autofarm.field1") == "Clover Field" and b.get("vars.walkspeed") == 77)
FILESYS["AtlasX/configs/Sea.json"] = good
SIM.run(6)
local Util = SIM.require("Core/Util")
local newer = Util.jsonDecode(good)
newer.atlasx.autofarm.fromanewerbuild = "kept"
FILESYS["AtlasX/configs/Sea.json"] = Util.jsonEncode(newer)
SIM.run(6)
b.set("vars.walkspeed", 61)
SIM.run(6)
SIM.check("a setting only a newer build knows survives", file("Sea").atlasx.autofarm.fromanewerbuild == "kept" and a.get("vars.walkspeed") == 61)
FILESYS["AtlasX/autoload-AltTwo.json"] = "Gone.json"
SIM.run(6)
SIM.check("a config that does not exist is not switched to", c.currentName() == "Sea")

-- an account from before: its own things were in the config; no autoload: it stays on the first config
FILESYS["AtlasX/configs/Atlas X.json"] = Util.jsonEncode({ autofarm = { field1 = "Pepper Patch" }, atlasx = { hive = { autobuild = true, rjused = 12 }, ui = { folders = { ["Hive/Share"] = "open" } } } })
FILESYS["AtlasX/configs/ToT Hub.json"] = nil
FILESYS["AtlasX/session-Main.json"] = "{}"
running.Later.Config.shutdown()
running.Later = nil
FILESYS["AtlasX/configs/ToT Hub.json"] = nil
local main = start("Main")
SIM.run(3)
SIM.check("the main keeps its config", main.currentName() == "Atlas X" and main.get("autofarm.field1") == "Pepper Patch")
SIM.check("and what was its own in there", main.get("hive.autobuild") == true and main.get("hive.rjused") == 12 and main.get("ui.folders")["Hive/Share"] == "open")
SIM.check("the others keep theirs", a.currentName() == "Sea" and b.currentName() == "Sea")

for _, account in pairs(running) do
    account.Config.shutdown()
end
local writes = STAT.fileWrites
SIM.run(20)
SIM.check("nothing is written after the end", STAT.fileWrites == writes)
SIM.report()
