--[[
    Game/GameModules.lua
    Reads Bee Swarm's own client modules in ReplicatedStorage.

    Atlas loaded these same modules at startup (recovered handler 269):
        ClientStatCache   :Get()  -> the player's stats (honey, eggs, quests ...)
        Quests            :Get(name), :Progress(name, stats)
        ItemPackages      .GetCost(package, stats)
        Gui/MemoryMatch, Gui/RoboBearGui, ...
    Every call here is wrapped in pcall. When the game changes a module, the
    feature that needs it gets nil back and logs a warning instead of
    breaking.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Logger = require("Core/Logger")

local GameModules = {}

local cache = {} -- path -> module table, or false when it failed to load
local warned = {}

local function warnOnce(key, message)
    if not warned[key] then
        warned[key] = true
        Logger.warn(message)
    end
end

-- Loads ReplicatedStorage/<path> ("ClientStatCache", "Gui/MemoryMatch" ...).
function GameModules.get(path)
    local cached = cache[path]
    if cached ~= nil then
        return cached or nil
    end
    local node = Services.ReplicatedStorage
    for part in string.gmatch(path, "[^/]+") do
        node = node and node:FindFirstChild(part)
    end
    if not node or not node:IsA("ModuleScript") then
        cache[path] = false
        Logger.debug("Game module not found: " .. path)
        return nil
    end
    local ok, result = pcall(require, node)
    if not ok or type(result) ~= "table" then
        cache[path] = false
        warnOnce(path, "Could not load game module " .. path .. ": " .. tostring(result))
        return nil
    end
    cache[path] = result
    return result
end

-- Calls module[method], first as a method (module:method(...)) and then,
-- if that fails, as a plain function. Returns (ok, result).
function GameModules.call(module, method, ...)
    local fn = module and module[method]
    if type(fn) ~= "function" then
        return false, "missing function " .. tostring(method)
    end
    local ok, result = pcall(fn, module, ...)
    if ok and result ~= nil then
        return true, result
    end
    local okPlain, plainResult = pcall(fn, ...)
    if okPlain then
        return true, plainResult
    end
    return false, ok and "no result" or result
end

-- The player's stat table from ClientStatCache, or nil.
function GameModules.stats()
    local module = GameModules.get("ClientStatCache")
    if not module then
        return nil
    end
    local ok, stats = GameModules.call(module, "Get")
    if ok and type(stats) == "table" then
        return stats
    end
    warnOnce("stats", "ClientStatCache:Get() did not return the player's stats")
    return nil
end

-- Honey cost of a shop item from ItemPackages.GetCost, or nil.
function GameModules.cost(itemType, category)
    local module = GameModules.get("ItemPackages")
    if not module or type(module.GetCost) ~= "function" then
        return nil
    end
    local package = { Type = itemType, Category = category, Amount = 1 }
    local ok, result = pcall(module.GetCost, package, GameModules.stats())
    if ok and type(result) == "table" and type(result.Amount) == "number" then
        if result.Type == nil or result.Type == "Honey" then
            return result.Amount
        end
        return nil, result -- costs something other than honey
    end
    return nil
end

-- Clears the cache (Atlas X reload).
function GameModules.reset()
    cache = {}
    warned = {}
end

return GameModules
