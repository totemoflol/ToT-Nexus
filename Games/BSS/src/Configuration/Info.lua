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
    -- Folders (inside the executor workspace). MainFolder: configs, patterns and each account's own
    -- settings, for both builds, so that all accounts stay in step whichever build they run. Folder: this
    -- build's notes (planters, dispensers, used codes, session records).
    MainFolder = "AtlasX",
    BetaFolder = "AtlasXBeta",
    Folder = BETA and "AtlasXBeta" or "AtlasX",
    -- Where this build is downloaded from (Auto Rejoin starts it again).
    Address = ROOT .. (BETA and "Test/ToTHub.lua" or "dist/ToTHub.lua"),
    -- Game the feature set targets (Bee Swarm Simulator place id).
    PlaceIds = { 1537690962 },
}
