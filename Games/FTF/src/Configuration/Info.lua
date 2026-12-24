--[[
    Configuration/Info.lua
    What this script is called and where it lives. The version is in Games/FTF/Version.lua: Research/build.py
    writes it and puts it here.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

return {
    Name = "ToT Hub",
    Version = require("Configuration/Version"),
    PlaceIds = { 893973440 },
    -- in the repository: this build and the version it has there (Loading/VersionWatch)
    Build = "Games/FTF/Main.lua",
    VersionFile = "Games/FTF/Version.lua",
    Folder = "ToTHub",
    File = "ToTHub/flee-facility.json",
}
