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

local Env = require("Core/Env")
local Services = require("Core/Services")
local Logger = require("Core/Logger")

local GameModules = {}

local RETRY_SECONDS = 30 -- a module that was not there (yet) or did not load is tried again after this

local cache = {} -- path -> module table
local missingAt = {} -- path -> os.clock() of the last failed try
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
        return cached
    end
    local missed = missingAt[path]
    if missed and os.clock() - missed < RETRY_SECONDS then
        return nil
    end
    local node = Services.ReplicatedStorage
    for part in string.gmatch(path, "[^/]+") do
        node = node and node:FindFirstChild(part)
    end
    if not node or not node:IsA("ModuleScript") then
        missingAt[path] = os.clock()
        Logger.debug("Game module not found: " .. path)
        return nil
    end
    local ok, result = Env.gameCall(require, node)
    if not ok or type(result) ~= "table" then
        missingAt[path] = os.clock()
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
    local ok, result = Env.gameCall(fn, module, ...)
    if ok and result ~= nil then
        return true, result
    end
    local okPlain, plainResult = Env.gameCall(fn, ...)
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

--[[
    How many of the inventory item `name` the player holds ("Red Extract" is
    kept as "RedExtract"). 0 also when the stats cannot be read or the item is
    not in the game's list; the second result says whether it was in there.
]]
function GameModules.itemCount(name)
    local stats = GameModules.stats()
    local items = stats and stats.Eggs
    if type(items) ~= "table" then
        return 0, false
    end
    local count = items[name]
    if count == nil then
        count = items[(string.gsub(name, "%W", ""))]
    end
    return tonumber(count) or 0, count ~= nil
end

--[[
    The game's own name of an inventory item and its record (EggTypes: DisplayName, TreatValue ...):
    "Cloud Vial" -> "CloudVial", { ... }. The record is nil for something the game does not know.
]]
function GameModules.item(name)
    local plain = (string.gsub(tostring(name), "%W", ""))
    local module = GameModules.get("EggTypes")
    if module and type(module.Get) == "function" then
        for _, key in ipairs({ tostring(name), plain }) do
            local ok, info = Env.gameCall(module.Get, key)
            if ok and type(info) == "table" then
                return key, info
            end
        end
    end
    return plain, nil
end

-- The item as something to use from the hotbar (PlayerActives: Name, Cooldown), nil when it is not
-- one: food is fed to a bee, wax goes on a beequip.
function GameModules.active(name)
    local _, info = GameModules.item(name)
    local module = GameModules.get("PlayerActives")
    if not (module and type(module.Get) == "function") then
        return nil
    end
    local ok, active = Env.gameCall(module.Get, info and info.DisplayName or name)
    return ok and type(active) == "table" and active or nil
end

-- The buff an item gives ({ Dur = seconds, OverriddenBy = { names } }) and its name, nil when the game times
-- none for it (Gumdrops, Glitter, dice).
local function buffOf(name)
    local _, info = GameModules.item(name)
    local module = GameModules.get("Buffs")
    if not (module and type(module.Get) == "function" and type(module.GetStartTime) == "function") then
        return nil
    end
    local shown = info and info.DisplayName or name
    local ok, buff = Env.gameCall(module.Get, shown)
    return ok and type(buff) == "table" and tonumber(buff.Dur) and buff or nil, shown
end

-- How long it lasts, or nil.
function GameModules.buffSeconds(name)
    local buff = buffOf(name)
    return buff and tonumber(buff.Dur)
end

-- Seconds the buff an item gives still runs, or one that covers it (a Super Smoothie has the Oil in it);
-- 0 when none does. nil: it gives none.
function GameModules.buffLeft(name)
    local buff, shown = buffOf(name)
    if not buff then
        return nil
    end
    local names, stats = { shown }, GameModules.stats()
    for _, other in ipairs(type(buff.OverriddenBy) == "table" and buff.OverriddenBy or {}) do
        table.insert(names, other)
    end
    local left = 0
    for _, one in ipairs(names) do
        local seconds = GameModules.buffSeconds(one)
        local ok, start = Env.gameCall(GameModules.get("Buffs").GetStartTime, stats, one)
        if ok and tonumber(start) and seconds then
            left = math.max(left, seconds - (workspace:GetServerTimeNow() - start))
        end
    end
    return left
end

--[[
    What the shop asks for one `itemType` of `category` (or for `amount`:
    some get dearer with each one bought), from
    ItemPackages.GetCost. The game answers with one cost
    ({ Category = "Honey", Amount = n }) or, for crafted items, a list of
    them: honey plus materials ({ Type = "MoonCharm", Category = "Eggs",
    Amount = 1 }). Returns { honey = n, materials = { { Type, Amount } } },
    or nil when the item is not sold for that category.
]]
function GameModules.price(itemType, category, amount)
    local module = GameModules.get("ItemPackages")
    if not module or type(module.GetCost) ~= "function" then
        return nil
    end
    local package = { Type = itemType, Category = category, Amount = amount or 1 }
    local ok, result = Env.gameCall(module.GetCost, package, GameModules.stats())
    if not ok or type(result) ~= "table" then
        return nil
    end
    local entries = result.Amount ~= nil and { result } or result
    local price = { honey = 0, materials = {} }
    local any = false
    for _, entry in ipairs(entries) do
        if type(entry) == "table" and type(entry.Amount) == "number" then
            any = true
            local kind = entry.Type or entry.Category
            if kind == nil or kind == "Honey" then
                price.honey += entry.Amount
            else
                table.insert(price.materials, { Type = kind, Amount = entry.Amount })
            end
        end
    end
    return any and price or nil
end

-- Honey cost of one `itemType`, or nil when it is not sold (or costs
-- something other than honey only).
function GameModules.cost(itemType, category)
    local price = GameModules.price(itemType, category)
    if price and (price.honey > 0 or #price.materials == 0) then
        return price.honey
    end
    return nil
end

-- The player's planters standing in fields: the list the game keeps for
-- LocalPlanters.CheckForNearbyHarvestablePlanters (its first upvalue, as
-- Atlas reads it; entries have Type = "Red Clay", IsMine, GrowthPercent).
function GameModules.myPlacedPlanters()
    local module = GameModules.get("LocalPlanters")
    local fn = module and module.CheckForNearbyHarvestablePlanters
    local getupvalue = debug and debug.getupvalue
    if type(fn) ~= "function" or type(getupvalue) ~= "function" then
        return {}
    end
    local ok, list = pcall(getupvalue, fn, 1)
    local mine = {}
    if ok and type(list) == "table" then
        for _, planter in pairs(list) do
            if type(planter) == "table" and planter.IsMine then
                table.insert(mine, planter)
            end
        end
    end
    return mine
end

-- Whether that list can be read here (an executor without getupvalue, a changed game: no).
function GameModules.canListPlanters()
    local module = GameModules.get("LocalPlanters")
    local fn = module and module.CheckForNearbyHarvestablePlanters
    local getupvalue = debug and debug.getupvalue
    if type(fn) ~= "function" or type(getupvalue) ~= "function" then
        return false
    end
    local ok, list = pcall(getupvalue, fn, 1)
    return ok and type(list) == "table"
end

-- Clears the cache (ToT Hub reload).
function GameModules.reset()
    cache = {}
    missingAt = {}
    warned = {}
end

return GameModules
