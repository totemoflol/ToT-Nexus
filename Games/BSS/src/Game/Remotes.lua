--[[
    Game/Remotes.lua
    Calls Bee Swarm remotes in ReplicatedStorage.Events.

    Remotes.event(name, ...) is the readable port of Atlas's remote helper
    (handler 265): it looks the remote up by name and uses FireServer for a
    RemoteEvent or InvokeServer for a RemoteFunction.

    Remote names and argument shapes used by ToT Hub:
      seen in the recovered Atlas source
        ItemPackageEvent      ("Purchase", { Type, Category, Amount }) / ("Equip", {...})
        PlayerActivesCommand  ({ Name = itemName })
        ConstructHiveCellFromEgg (x, y, itemType, amount, false)
        PlayerSettingsEvent   (settingName, value)
        PlanterModelCollect   (actorId)
        WindShrineDonation    (item, amount)
        StickerStackActivate  (itemName)
        PromoCodeEvent        (code)
        CompleteQuestFromPool (npcName)
      not seen in the recovered source (standard BSS names, unverified)
        GiveQuestFromPool     (npcName)
        ClaimHive             (hiveId)
        ToyEvent              (toyName)         -- fallback only
        PlayerHiveCommand     ("ToggleHoneyMaking") -- fallback only
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Services = require("Core/Services")
local Logger = require("Core/Logger")

local Remotes = {}

function Remotes.find(name)
    local events = Services.ReplicatedStorage:FindFirstChild("Events")
    return events and events:FindFirstChild(name)
end

function Remotes.exists(name)
    return Remotes.find(name) ~= nil
end

-- False once the client has lost the server: nothing sent arrives and a call never returns.
function Remotes.connected()
    local ok, count = pcall(function()
        return #game:GetService("NetworkClient"):GetChildren()
    end)
    return not ok or count > 0
end

-- The last remote calls ToT Hub made (name, first argument), newest last.
-- Session recorder (Features/Misc/SessionLog.lua) reads it after a kick.
local RECENT_MAX = 25
local recent = {}

function Remotes.recent()
    return recent
end

local function remember(name, first)
    local text = type(first) == "table" and (first.Name or first.Type or first.Recipe) or first
    table.insert(recent, ("%s %s%s"):format(os.date("%H:%M:%S"), tostring(name), text ~= nil and (" " .. tostring(text)) or ""))
    if #recent > RECENT_MAX then
        table.remove(recent, 1)
    end
end

-- The game's own client writes the reply to a hatch or jelly roll into its stat cache and recolours
-- the gates (which decide from that cache which doors are solid). Without this a hive that just grew
-- is still locked out of the next zone until a rejoin.
local function mirrorHive(item, left, success, honeycomb, discovered, uses)
    if not success then
        return
    end
    local GameModules = require("Game/GameModules")
    local cache = GameModules.get("ClientStatCache")
    if not cache or type(cache.Set) ~= "function" then
        return
    end
    local function set(key, value)
        if value ~= nil then
            pcall(cache.Set, cache, key, value)
        end
    end
    set({ "Eggs", item }, left)
    set("Honeycomb", type(honeycomb) == "table" and honeycomb or nil)
    set("DiscoveredBees", discovered)
    set({ "Totals", "EggUses" }, uses)
    local gates = GameModules.get("GateManager")
    if gates and type(gates.UpdateGateColors) == "function" then
        pcall(gates.UpdateGateColors)
    end
end

-- Returns (ok, result, ...). Never throws.
function Remotes.event(name, ...)
    remember(name, (...))
    local remote = Remotes.find(name)
    if not remote then
        Logger.debug("Remote not found: " .. tostring(name))
        return false, "remote not found: " .. tostring(name)
    end
    local args = table.pack(...)
    if remote:IsA("RemoteEvent") then
        local ok, err = pcall(function()
            remote:FireServer(table.unpack(args, 1, args.n))
        end)
        return ok, err
    end
    local reply = table.pack(pcall(function()
        return remote:InvokeServer(table.unpack(args, 1, args.n))
    end))
    if name == "ConstructHiveCellFromEgg" and reply[1] then
        pcall(mirrorHive, args[3], table.unpack(reply, 2, reply.n))
    end
    return table.unpack(reply, 1, reply.n)
end

-- Uses an inventory item ("Gumdrops", "Sprinkler Builder", "Micro-Converter" ...).
function Remotes.useItem(itemName)
    return Remotes.event("PlayerActivesCommand", { Name = itemName })
end

-- Buys from a shop through ItemPackageEvent.
function Remotes.purchase(itemType, category, amount)
    return Remotes.event("ItemPackageEvent", "Purchase", {
        Type = itemType,
        Category = category,
        Amount = amount or 1,
    })
end

-- Writes into the local stat cache what the server has put on, the way the game's own shop does
-- (ItemPackages.Equip(package, stats)), so the stats ToT Hub reads agree with what is worn: a purchase through
-- the remote is worn at once (accessory, collector, sprinkler, glider), but only its owner list is told.
-- The local call may throw inside the game's gate-colour refresh; the cache is already changed by then.
function Remotes.noteWorn(itemType, category)
    local GameModules = require("Game/GameModules")
    local module = GameModules.get("ItemPackages")
    local stats = GameModules.stats()
    if module and type(module.Equip) == "function" and stats then
        Env.gameCall(module.Equip, { Type = itemType, Category = category }, stats)
    end
end

-- Equips an accessory (mask) or collector.
function Remotes.equip(itemType, category)
    category = category or "Accessory"
    local ok, result = Remotes.event("ItemPackageEvent", "Equip", { Mute = true, Type = itemType, Category = category })
    if ok and result then
        Remotes.noteWorn(itemType, category)
    end
    return ok, result
end

function Remotes.setPlayerSetting(name, value)
    return Remotes.event("PlayerSettingsEvent", name, value)
end

return Remotes
