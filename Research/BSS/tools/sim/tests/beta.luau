-- The test build beside the normal one: the same configs, its own notes; and the configs it had for itself
-- until 2026-12-24 move over once.
SIM.layoutEvery = 0
local PLAYER = game:GetService("Players").LocalPlayer.Name
local MAIN = '{"autofarm":{"enabled":false,"field1":"Clover Field"},"atlasx":{"hive":{"saved":{"Mine":{"1,1":"RadBee"}}}}}'
local OLD = '{"autofarm":{"enabled":false,"field1":"%s"},"atlasx":{"hive":{"saved":{"Mine":{"1,1":"RadBee"}},"rjused":7}}}'
for _, folder in ipairs({ "AtlasX", "AtlasX/configs", "AtlasX/cache", "AtlasXBeta", "AtlasXBeta/configs", "AtlasXBeta/cache" }) do
    FOLDERS[folder] = true
end
FILESYS["AtlasX/configs/Main One.json"] = MAIN
FILESYS["AtlasX/configs/Same.json"] = MAIN
FILESYS["AtlasX/autoload-" .. PLAYER .. ".json"] = "Main One.json"
FILESYS["AtlasX/cache/progression-" .. PLAYER .. ".json"] = '{"codes":{"Wax":true},"skipped":{},"attempts":{}}'
FILESYS["AtlasX/cache/toys-" .. PLAYER .. ".json"] = '{"old":1}'
-- as the test build left them
FILESYS["AtlasXBeta/configs/Main One.json"] = OLD:format("Rose Field")
FILESYS["AtlasXBeta/configs/Same.json"] = MAIN
FILESYS["AtlasXBeta/configs/Blue.json"] = OLD:format("Pine Tree Forest")
FILESYS["AtlasXBeta/autoload-" .. PLAYER .. ".json"] = "Main One.json"
FILESYS["AtlasXBeta/cache/toys-" .. PLAYER .. ".json"] = '{"new":1}'
local before = {}
for path, text in pairs(FILESYS) do
    before[path] = text
end
SIM.boot()
SIM.run(3)
local config = SIM.require("Configuration/ConfigManager")
local Beta = SIM.require("Configuration/Beta")
SIM.print("config: " .. config.currentName())
SIM.check("it says BETA", SIM.window().Version:find("BETA") ~= nil)
SIM.check("it has the test features", Beta.has("Hive Editor") and Beta.has("anything else"))
SIM.check("the settings the player had in it", config.currentName() == "Main One Beta" and config.get("autofarm.field1") == "Rose Field")
SIM.check("their hives and counters", config.get("hive.saved").Mine ~= nil and config.get("hive.rjused") == 7)
SIM.check("a config of the same name is as it was", FILESYS["AtlasX/configs/Main One.json"] == MAIN)
SIM.check("an equal one is not doubled", FILESYS["AtlasX/configs/Same Beta.json"] == nil)
SIM.check("the others came along", FILESYS["AtlasX/configs/Blue.json"] == before["AtlasXBeta/configs/Blue.json"])
local list = config.list()
table.sort(list)
SIM.check("all in the list: " .. table.concat(list, ", "), table.concat(list, ", ") == "Blue, Main One, Main One Beta, Same")
SIM.check("the normal build starts it with the same", FILESYS["AtlasX/autoload-" .. PLAYER .. ".json"] == "Main One Beta.json")
SIM.check("its notes: copied where it had none, else its own", FILESYS["AtlasXBeta/cache/progression-" .. PLAYER .. ".json"] ~= nil
    and FILESYS["AtlasXBeta/cache/toys-" .. PLAYER .. ".json"]:find("new", 1, true) ~= nil)
SIM.settings("autofarm.field1=Mushroom Field")
SIM.run(5)
SIM.check("a change goes into the shared config", FILESYS["AtlasX/configs/Main One Beta.json"]:find("Mushroom Field") ~= nil)
local touched = {}
for path in pairs(before) do
    if path:sub(1, 19) == "AtlasXBeta/configs/" and FILESYS[path] ~= before[path] then
        table.insert(touched, path)
    end
end
SIM.check("the old files stay as they were " .. table.concat(touched, ", "), #touched == 0)

-- the next start does not move anything again
SIM.check("another config", config.load("Blue"))
SIM.run(3)
getgenv().AtlasX.Unload()
SIM.run(1)
FILESYS["AtlasX/configs/Same.json"] = nil
local logged = #LOGS
task.spawn(loadstring(SIM.http["https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/Test/ToTHub.lua"]))
SIM.runUntil(function()
    for index = logged + 1, #LOGS do
        if LOGS[index].text:find("Loaded in", 1, true) then
            return true
        end
    end
    return false
end, 60)
SIM.run(3)
SIM.check("started again on the config chosen last", getgenv().AtlasX.Config.currentName() == "Blue")
SIM.check("nothing was moved twice", FILESYS["AtlasX/configs/Same.json"] == nil and FILESYS["AtlasX/configs/Main One Beta 2.json"] == nil)
SIM.printLogs(2, 20)
SIM.report()
