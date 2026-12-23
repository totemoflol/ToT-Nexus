-- The test build beside the stable one: it starts with a copy of the player's settings and never writes
-- into the stable build's folder; the stable build has no test features.
SIM.layoutEvery = 0
local PLAYER = game:GetService("Players").LocalPlayer.Name
local KEPT = '{"autofarm":{"enabled":false,"field1":"Clover Field"},"atlasx":{"hive":{"saved":{"Mine":{"1,1":"RadBee"}}}}}'
FOLDERS["AtlasX"], FOLDERS["AtlasX/configs"], FOLDERS["AtlasX/cache"] = true, true, true
FILESYS["AtlasX/configs/Main One.json"] = KEPT
FILESYS["AtlasX/autoload-" .. PLAYER .. ".json"] = "Main One.json"
FILESYS["AtlasX/cache/progression-" .. PLAYER .. ".json"] = '{"codes":{"Wax":true},"skipped":{},"attempts":{}}'
local before = {}
for path, text in pairs(FILESYS) do
    before[path] = text
end
SIM.boot()
SIM.run(3)
local config = SIM.require("Configuration/ConfigManager")
local Beta = SIM.require("Configuration/Beta")
SIM.print("config: " .. config.currentName())
SIM.check("the player's own settings", config.currentName() == "Main One" and config.get("autofarm.field1") == "Clover Field")
SIM.check("and their hives", config.get("hive.saved").Mine ~= nil)
SIM.check("it says BETA", SIM.window().Version:find("BETA") ~= nil)
SIM.check("it has the test features", Beta.has("Hive Editor") and Beta.has("anything else"))
SIM.settings("autofarm.field1=Rose Field")
SIM.run(5)
local changed = {}
for path, text in pairs(FILESYS) do
    if path:sub(1, 7) == "AtlasX/" and before[path] ~= text then
        table.insert(changed, path)
    end
end
SIM.check("the stable build's files are as they were " .. table.concat(changed, ", "), #changed == 0)
SIM.check("its own file has the change", (FILESYS["AtlasXBeta/configs/Main One.json"] or ""):find("Rose Field") ~= nil)
SIM.check("its notes came along", FILESYS["AtlasXBeta/cache/progression-" .. PLAYER .. ".json"] ~= nil)
SIM.printLogs(2, 20)
SIM.report()
