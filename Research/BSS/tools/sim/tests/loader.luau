-- The hub's loader from its one address: which build an account gets. SIM_ID = the account's user id.
SIM.layoutEvery = 0
recOf(game).p.PlaceId = 1537690962
local HUB = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/"
local asked = {}
local plain = SIM.http
SIM.http = setmetatable({}, {
    __index = function(_, url)
        table.insert(asked, url)
        return plain[url]
    end,
    __newindex = plain,
})
if BROKEN_TEST then
    plain[HUB .. "Games/BSS/Test/ToTHub.lua"] = "404: Not Found"
end
task.spawn(loadstring(SIM.http[HUB .. "Loader.lua"], "=Loader"))
SIM.runUntil(function()
    return SIM.logged("Loaded in")
end, 60)
SIM.run(3)
local handle = getgenv().AtlasX
SIM.check("it runs", handle ~= nil and handle.Window ~= nil)
local beta = handle ~= nil and handle.Window.Version:find("BETA") ~= nil
SIM.check(beta and "the test build" or "the normal build", beta == (WANT == "beta"))
local bundles = {}
for _, url in ipairs(asked) do
    if url:find("ToTHub.lua", 1, true) then
        table.insert(bundles, url:match("BSS/(.+)$"))
    end
end
SIM.check("downloaded: " .. table.concat(bundles, ", "), #bundles == (BROKEN_TEST and 2 or 1))
SIM.check("the configs are in the shared folder", FILESYS["AtlasX/configs/ToT Hub.json"] ~= nil and FILESYS["AtlasXBeta/configs/ToT Hub.json"] == nil)
SIM.report()
