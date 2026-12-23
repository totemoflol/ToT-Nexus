-- Starts atlas-loader-v3.lua from its new folder. That file is kept exactly as it was, so its two
-- download addresses still name the old folder (Misc/BSS/atlas); they are corrected here while loading.
local NEW = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Research/BSS/atlas/recovery/"
local source = game:HttpGet(NEW .. "atlas-loader-v3.lua")
source = string.gsub(source, "/main/Misc/BSS/atlas/recovery/", "/main/Research/BSS/atlas/recovery/")
assert(loadstring(source, "=atlas-loader-v3"))()
