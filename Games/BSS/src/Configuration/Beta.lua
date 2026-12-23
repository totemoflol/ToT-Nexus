--[[
    Configuration/Beta.lua
    Features only the test build (Games/BSS/Test/ToTHub.lua) has. A feature that has proved itself
    is taken off the list; then every build has it.

        Beta.ONLY = { ["Hive Editor"] = true }
        if Beta.has("Hive Editor") then ... end
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")

local Beta = {}

Beta.ONLY = {} -- nothing right now: both builds have the same features

function Beta.has(feature)
    return Info.Beta or not Beta.ONLY[feature]
end

return Beta
