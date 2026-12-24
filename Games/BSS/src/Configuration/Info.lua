--[[
    Configuration/Info.lua
    Project identity. The version is in Configuration/Version.lua: the build writes it, and puts the test
    build's own number there in the test build.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local BETA = require("Configuration/Channel") == "beta"
local VERSION = require("Configuration/Version")
local ROOT = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/BSS/"

return {
    Name = "ToT Hub",
    Version = BETA and VERSION .. " BETA" or VERSION, -- as the player sees it
    Number = VERSION,
    -- the test build (Games/BSS/Test); what only it has: Configuration/Beta.lua
    Beta = BETA,
    -- Folders (inside the executor workspace). MainFolder: configs, patterns and each account's own
    -- settings, for both builds, so that all accounts stay in step whichever build they run. Folder: this
    -- build's notes (planters, dispensers, used codes, session records).
    MainFolder = "AtlasX",
    BetaFolder = "AtlasXBeta",
    Folder = BETA and "AtlasXBeta" or "AtlasX",
    -- Where this build is downloaded from (Auto Rejoin and Loading/Updater start it again), and the version
    -- it has there.
    Address = ROOT .. (BETA and "Test/ToTHub.lua" or "dist/ToTHub.lua"),
    VersionAddress = ROOT .. (BETA and "Test/Version.lua" or "src/Configuration/Version.lua"),
    -- Game the feature set targets (Bee Swarm Simulator place id).
    PlaceIds = { 1537690962 },
}
