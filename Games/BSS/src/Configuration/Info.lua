--[[
    Configuration/Info.lua
    Project identity. The version is in Configuration/Version.lua: the build writes it, and puts the test
    build's own number there in the test build.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local BETA = require("Configuration/Channel") == "beta"
local VERSION = require("Configuration/Version")
local FILE = BETA and "Games/BSS/Test/ToTHub.lua" or "Games/BSS/dist/ToTHub.lua"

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
    -- Where this build is in the repository, with the version it has there (Loading/Updater), and where it
    -- is started from again (Auto Rejoin).
    File = FILE,
    VersionFile = BETA and "Games/BSS/Test/Version.lua" or "Games/BSS/src/Configuration/Version.lua",
    Address = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/" .. FILE,
    -- Game the feature set targets (Bee Swarm Simulator place id).
    PlaceIds = { 1537690962 },
}
