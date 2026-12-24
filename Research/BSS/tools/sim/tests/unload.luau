-- Unload and Reload leave nothing behind.
SIM.layoutEvery = 0
local guis, connections = SIM.guis(), STAT.connected
SIM.boot()
SIM.settings("autofarm.enabled=true;vars.walkspeedenabled=true;special.lite=true;misc.anonymous=true")
SIM.settings("antilag.enabled=true;antilag.hidebssui=true;antilag.hidetokens=true")
SIM.run(8)
local loadedGuis, loadedConnections = SIM.guis(), STAT.connected
local function openQuests()
    SIM.press(SIM.window().TabsByName.Quests.Button)
    SIM.run(4)
    SIM.check("another tab is open", SIM.window().SelectedTab.Name == "Quests")
end
openQuests()
local own = "AtlasX/cache/own-" .. SIM.require("Game/Player").get().Name .. ".json"
getgenv().AtlasX.Unload()
SIM.run(1)
local text = FILESYS[own] or "{}"
if not text:find('"ui.lasttab"', 1, true) then -- as older versions wrote it
    FILESYS[own] = '{"ui.lasttab":"Quests"' .. (text ~= "{}" and "," or "") .. text:sub(2)
end
SIM.boot()
SIM.run(3)
SIM.check("it opens on Home, whatever was written down", SIM.window().SelectedTab.Name == "Home")
openQuests()
getgenv().AtlasX.Reload()
SIM.run(8)
SIM.check("it opens on Home after a reload", SIM.window().SelectedTab.Name == "Home")
SIM.check("reloaded", getgenv().AtlasX ~= nil and not getgenv().AtlasX.Loading)
SIM.check("one window", SIM.guis() == loadedGuis)
SIM.check("as many connections as before", STAT.connected == loadedConnections)
getgenv().AtlasX.Unload()
SIM.run(3)
SIM.check("no window left", SIM.guis() == guis)
SIM.check("no connection left", STAT.connected == connections)
SIM.check("the graphics are back", game:GetService("Lighting").GlobalShadows == true)
SIM.report()
