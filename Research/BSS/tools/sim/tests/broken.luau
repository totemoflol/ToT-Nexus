-- A bundle that breaks at BREAK_AT while it starts: the build before it (Main.lua, PREVIOUS_BUILD) has
-- to run instead, with one window. BETA = true: the test build, which falls back to the stable one. NO_PREVIOUS = that one cannot be downloaded either.
SIM.layoutEvery = 0
local URL = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/" .. (BETA and "Test" or "dist") .. "/ToTHub.lua"
local text = SIM.http[URL]
local _, last = text:find(BREAK_AT, 1, true)
SIM.http[URL] = text:sub(1, last) .. ' Instance.new("Frame").NoSuchProperty = 1 ' .. text:sub(last + 1)
if NO_PREVIOUS then
    for url in pairs(SIM.http) do
        if not url:find("/main/", 1, true) then
            SIM.http[url] = nil
        end
    end
end
task.spawn(loadstring(SIM.http[URL], "=AtlasX/dist"))
SIM.run(20)

local handle = getgenv().AtlasX
local windows = select(2, SIM.guis():gsub("AtlasX%f[^%w]", ""))
SIM.check("the reason is kept", tostring(FILESYS["AtlasX/start-error.txt"]):find("NoSuchProperty", 1, true) ~= nil)
if NO_PREVIOUS then
    SIM.check("nothing half made is left", handle == nil and windows == 0)
else
    SIM.check("the build before it runs", type(handle) == "table" and handle.Loading == false)
    SIM.check("one window", windows == 1)
end
SIM.printLogs(1, 20)
SIM.report()
