-- Unload and Reload leave nothing behind.
SIM.layoutEvery = 0
local guis, connections = SIM.guis(), STAT.connected
SIM.boot()
SIM.settings("autofarm.enabled=true;vars.walkspeedenabled=true;special.lite=true;misc.anonymous=true")
SIM.settings("antilag.enabled=true;antilag.hidebssui=true;antilag.hidetokens=true")
SIM.run(8)
local loadedGuis, loadedConnections = SIM.guis(), STAT.connected
getgenv().AtlasX.Reload()
SIM.run(8)
SIM.check("reloaded", getgenv().AtlasX ~= nil and not getgenv().AtlasX.Loading)
SIM.check("one window", SIM.guis() == loadedGuis)
SIM.check("as many connections as before", STAT.connected == loadedConnections)
getgenv().AtlasX.Unload()
SIM.run(3)
SIM.check("no window left", SIM.guis() == guis)
SIM.check("no connection left", STAT.connected == connections)
SIM.check("the graphics are back", game:GetService("Lighting").GlobalShadows == true)
SIM.report()
