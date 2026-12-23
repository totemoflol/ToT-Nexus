--[[
    Configuration/Info.lua
    Project identity. Change the version here when you publish an update.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local BETA = require("Configuration/Channel") == "beta"
local ROOT = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/"

return {
    Name = "ToT Hub",
    Version = BETA and "1.0.0 BETA" or "1.0.0",
    -- the test build (Games/BSS/Test); what only it has: Configuration/Beta.lua
    Beta = BETA,
    -- Folder (inside the executor workspace) used for configs and caches. The test build has its own,
    -- so it can never spoil the real settings (Configuration/BetaStart.lua fills it once).
    Folder = BETA and "AtlasXBeta" or "AtlasX",
    -- The stable build's folder: also holds the player's own pattern files, for both builds.
    MainFolder = "AtlasX",
    -- Where this build is downloaded from (Auto Rejoin starts it again).
    Address = ROOT .. (BETA and "Test/ToTHub.lua" or "dist/ToTHub.lua"),
    -- Game the feature set targets (Bee Swarm Simulator place id).
    PlaceIds = { 1537690962 },
}
