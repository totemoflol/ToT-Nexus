--[[
    Configuration/BetaStart.lua
    The test build's first start for a player: copies the config the stable build loads for them, and
    its notes about planters, dispensers and used codes, into the test build's own folder. After that
    the two builds never touch each other's files.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local FileSystem = require("Core/FileSystem")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")

local BetaStart = {}

local CACHES = { "planters", "toys", "progression", "memorymatch" }

local function copy(path)
    local target = Info.Folder .. "/" .. path
    if FileSystem.exists(target) then
        return false
    end
    local ok, text = FileSystem.read(Info.MainFolder .. "/" .. path)
    return ok and FileSystem.write(target, text, false) == true
end

-- `parse(text)` gives the config name in an autoload file; `default` is used without one.
function BetaStart.run(playerName, parse, default)
    local autoload = "autoload-" .. playerName .. ".json"
    if not Info.Beta or FileSystem.exists(Info.Folder .. "/" .. autoload) then
        return
    end
    local ok, text = FileSystem.read(Info.MainFolder .. "/" .. autoload)
    local name = ok and parse(text) or default
    if copy("configs/" .. name .. ".json") or copy("configs/Atlas X.json") then -- (its first name)
        Logger.info("Test build: started with a copy of your config " .. name)
    end
    copy(autoload)
    for _, cache in ipairs(CACHES) do
        copy(("cache/%s-%s.json"):format(cache, playerName))
    end
end

return BetaStart
