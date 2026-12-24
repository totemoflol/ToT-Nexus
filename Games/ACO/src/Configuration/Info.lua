--[[
    Configuration/Info.lua
    What this script is called and where it lives. The version is in Games/ACO/Version.lua: Research/build.py
    writes it and puts it here.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

return {
    Name = "ToT Hub",
    Version = require("Configuration/Version"),
    PlaceIds = { 122834286334543 },
    -- in the repository: this build and the version it has there (Loading/VersionWatch)
    Build = "Games/ACO/Main.lua",
    VersionFile = "Games/ACO/Version.lua",
    Folder = "ToTHub",
    File = "ToTHub/clone-obby.json",
}
