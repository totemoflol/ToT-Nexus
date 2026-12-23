--[[
    Features/Hive/Beequips.lua
    Toys > Hive > Auto BQ Delete: throws away beequips from the storage and the inbox that are
    of a ticked kind and have less potential than Delete Below. A deleted beequip is gone.

    Never touched: beequips on a bee or in the case, waxed ones, permanent ones.
    A beequip file: { T = kind, Q = potential 0..1, IDs = { ... }, W = waxes }.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Binder = require("Features/Binder")
local GameModules = require("Game/GameModules")
local Remotes = require("Game/Remotes")
local Notify = require("UI/Notify")

local Beequips = {}

-- The kinds, without those that never lie in the storage (read in the game 2026-12-23).
Beequips.Names = (
    "Autumn Sunhat|Bandage|Bang Snap|Bead Lizard|Beesmas Top|Beesmas Tree Hat|Beret|Bottle Cap|Bubble Light|"
    .. "Camo Bandana|Camphor Lip Balm|Candy Ring|Charity Bracelet|Charm Bracelet|Demon Talisman|Electric Candle|"
    .. "Elf Cap|Festive Wreath|Fidget Spinner|Horn Ornament|Icicles|Kazoo|Lei|Lump Of Coal|Pan Lid|Paper Angel|"
    .. "Paperclip|Peppermint Antennas|Pinecone|Pink Eraser|Pink Shades|Poinsettia|Reindeer Antlers|Rose Headband|"
    .. "Shell Necklace|Single Mitten|Six-Point Shuriken|Smiley Sticker|Snow Tiara|Snowglobe|Sweatband|Thimble|"
    .. "Thumbtack|Toy Drum|Toy Horn|Warm Scarf|Whistle"
):split("|")

local MAX_IGNORED = 3
local ignored = 0

local function permanent(kind)
    local types = GameModules.get("Beequips/BeequipTypes")
    local ok, definition = pcall(function()
        return types.Get(kind)
    end)
    return ok and type(definition) == "table" and definition.Permanent ~= nil and definition.Permanent ~= false
end

-- The next beequip to delete (its file), or nil.
function Beequips.next()
    local stats = GameModules.stats()
    local bag = stats and stats.Beequips
    local kinds = Config.get("hive.bqdeletetypes") or {}
    local below = (tonumber(Config.get("hive.bqdeletebelow")) or 0) / 100
    for _, list in ipairs(type(bag) == "table" and { bag.Storage or {}, bag.Inbox or {} } or {}) do
        for _, file in pairs(list) do
            if type(file) == "table" and kinds[file.T] == true and type(file.Q) == "number" and file.Q < below
                and type(file.IDs) == "table" and (type(file.W) ~= "table" or #file.W == 0) and not permanent(file.T) then
                return file
            end
        end
    end
    return nil
end

local function key(file)
    return file and table.concat(file.IDs, ":")
end

local function step()
    if Util.countSet(Config.get("hive.bqdeletetypes")) == 0 then
        Notify.show("Delete Beequips", "Tick the beequips to delete first", 6)
        Config.set("hive.bqdelete", false)
        return false
    end
    local file = Beequips.next()
    if not file then
        return true
    end
    local name, potential, id = file.T, math.floor(file.Q * 100), key(file)
    Remotes.event("BeequipEvent", "Discard", { BeequipIDs = file.IDs })
    task.wait(1.5)
    if key(Beequips.next()) == id then
        ignored += 1
        if ignored >= MAX_IGNORED then
            Logger.warn("Delete Beequips: the game does not delete " .. name .. "; switched off")
            Config.set("hive.bqdelete", false)
            return false
        end
    else
        ignored = 0
        Logger.info(("Deleted a beequip: %s (%d%% potential)"):format(name, potential))
    end
    return true
end

function Beequips.init()
    Binder.toggle("hive.bqdelete", function()
        ignored = 0
        TaskManager:Loop("hive.bqdelete", 3, step)
    end, function()
        TaskManager:Cancel("hive.bqdelete")
    end)
end

return Beequips
