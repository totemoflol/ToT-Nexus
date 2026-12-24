--[[
    Configuration/BetaStart.lua
    What the test build does before its settings are read:

      * its notes about planters, dispensers and used codes start as a copy of the stable build's
        (after that each build keeps its own);
      * until 2026-12-24 it also had configs of its own. They move into the shared folder once: a name
        that is taken there by another config becomes "<name> Beta", and each player stays on the config
        the test build loaded for them. The old files are left where they are.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AtlasFormat = require("Configuration/AtlasFormat")
local FileSystem = require("Core/FileSystem")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")
local Util = require("Core/Util")

local BetaStart = {}

local CACHES = { "planters", "toys", "progression", "memorymatch" }
local OLD_CONFIGS = Info.BetaFolder .. "/configs"
local MOVED = Info.BetaFolder .. "/configs-moved.json" -- { names = { [old] = new }, players = { [player] = true } }

local function copyNotes(playerName)
    for _, cache in ipairs(CACHES) do
        local path = ("/cache/%s-%s.json"):format(cache, playerName)
        if not FileSystem.exists(Info.BetaFolder .. path) then
            local ok, text = FileSystem.read(Info.MainFolder .. path)
            if ok then
                FileSystem.write(Info.BetaFolder .. path, text, false)
            end
        end
    end
end

-- Copies one old config into the shared folder. Returns its name there.
local function moveConfig(name, text)
    local ok, there = FileSystem.read(AtlasFormat.configPath(name))
    if ok and there == text then
        return name
    end
    local target, index = name, 1
    while FileSystem.exists(AtlasFormat.configPath(target)) do
        target = string.sub(name, 1, 40) .. " Beta" .. (index > 1 and " " .. index or "")
        index += 1
    end
    return FileSystem.write(AtlasFormat.configPath(target), text, false) and target or nil
end

local function moveConfigs(playerName, default)
    local files = FileSystem.list(OLD_CONFIGS, ".json")
    if #files == 0 then
        return
    end
    local ok, text = FileSystem.read(MOVED)
    local moved = ok and Util.jsonDecode(text) or nil
    if type(moved) ~= "table" then
        moved = { names = {}, players = {} }
        for _, file in ipairs(files) do
            local name = string.gsub(file, "%.json$", "")
            local read, old = FileSystem.read(OLD_CONFIGS .. "/" .. file)
            if read and AtlasFormat.validateName(name) then
                moved.names[name] = moveConfig(name, old)
            end
        end
        Logger.info("The test build's configs are in the normal list now")
    elseif moved.players[playerName] then
        return
    end
    local has, autoload = FileSystem.read(("%s/autoload-%s.json"):format(Info.BetaFolder, playerName))
    if has or FileSystem.exists(("%s/session-%s.json"):format(Info.BetaFolder, playerName)) then
        local name = moved.names[has and AtlasFormat.parseAutoload(autoload) or default]
        if name then
            FileSystem.write(AtlasFormat.autoloadPath(playerName), AtlasFormat.autoloadContent(name), false)
        end
    end
    moved.players[playerName] = true
    FileSystem.write(MOVED, Util.jsonEncode(moved), false)
end

-- `default`: the config of a player without an autoload.
function BetaStart.run(playerName, default)
    if Info.Beta then
        copyNotes(playerName)
        moveConfigs(playerName, default)
    end
end

return BetaStart
