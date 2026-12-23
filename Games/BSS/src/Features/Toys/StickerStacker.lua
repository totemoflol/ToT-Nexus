--[[
    Features/Toys/StickerStacker.lua
    Toys > Stickers.

      Auto Sticker Stacker  starts the Sticker Stack boost every N minutes, once the last one
          is over: with 25 tickets, or with a sticker (it is used up) of the kinds ticked in
          Stickers To Stack that the stack does not hold yet.
      Auto Delete Stickers  throws away stickers of the kinds ticked in Stickers To Delete and
          keeps Keep Of Each. A deleted sticker is gone for good.

    The book: stats.Stickers.Book / .Inbox, a list of sticker files (GetTypeName, GetTypeDef,
    IsPlaced). Only plain stickers that are not placed on the hive are ever used or deleted;
    vouchers, skins and star signs never are, whatever the lists say.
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

local StickerStacker = {}

local STACK_TICKETS = 25
local MAX_IGNORED = 3 -- deletions in a row the game ignored before it stops

-- The name of a plain sticker file that may be used up, else nil.
local function spendable(file)
    local ok, name = pcall(function()
        local kind = file:GetTypeDef()
        if kind.CosmeticType ~= "Sticker" or file:IsPlaced() then
            return nil
        end
        return file:GetTypeName()
    end)
    if not ok or type(name) ~= "string" or name:find("Star Sign", 1, true) then
        return nil
    end
    return name
end
StickerStacker.spendable = spendable

-- What to put on the stack: "Tickets" or a sticker file and its name, or nil and why not.
function StickerStacker.choose()
    local stats = GameModules.stats()
    local stack = GameModules.get("StickerStack")
    if not (stats and stack) then
        return nil, "the Sticker Stack cannot be read"
    end
    local ok, rested = pcall(stack.IsOffCooldown, stats)
    if ok and rested == false then
        return nil, "the boost is still running"
    end
    if Config.get("toys.stackselect") ~= "Stickers" then
        if GameModules.itemCount("Ticket") < STACK_TICKETS then
            return nil, "it takes " .. STACK_TICKETS .. " tickets"
        end
        return "Tickets", "25 tickets"
    end
    local chosen = Config.get("toys.stackstickers") or {}
    if Util.countSet(chosen) == 0 then
        return nil, "tick the stickers to stack first"
    end
    local listed, files = pcall(stack.GetDonatableStickerFiles, stats)
    for _, file in ipairs(listed and type(files) == "table" and files or {}) do
        local name = spendable(file)
        if name and chosen[name] == true then
            return file, name
        end
    end
    return nil, "none of the ticked stickers can be stacked"
end

function StickerStacker.activate()
    local item, name = StickerStacker.choose()
    if not item then
        Logger.info("Sticker Stacker: " .. name)
        return false, name
    end
    local ok, err = Remotes.event("StickerStackActivate", item)
    if ok then
        Logger.info("Sticker Stacker: used " .. name)
    else
        Logger.warn("Sticker Stacker failed: " .. tostring(err))
    end
    return ok, ok and ("Used " .. name) or tostring(err)
end

-- Deleting ---------------------------------------------------------------------

-- The next sticker to delete: file, name, how many there are.
function StickerStacker.nextToDelete()
    local stats = GameModules.stats()
    local book = stats and type(stats.Stickers) == "table" and stats.Stickers.Book
    local chosen = Config.get("toys.deletestickers") or {}
    local keep = tonumber(Config.get("toys.deletekeep")) or 1
    local counts, last = {}, {}
    for _, file in pairs(type(book) == "table" and book or {}) do
        local name = spendable(file)
        if name and chosen[name] == true then
            counts[name] = (counts[name] or 0) + 1
            last[name] = file
        end
    end
    for name, count in pairs(counts) do
        if count > keep then
            return last[name], name, count
        end
    end
    return nil
end

local ignored = 0

local function deleteStep()
    if Util.countSet(Config.get("toys.deletestickers")) == 0 then
        Notify.show("Auto Delete Stickers", "Tick the stickers to delete first", 6)
        Config.set("toys.autodelete", false)
        return false
    end
    local file, name, count = StickerStacker.nextToDelete()
    if not file then
        return true
    end
    Remotes.event("StickerDiscard", file, false)
    task.wait(1.5)
    local _, same, left = StickerStacker.nextToDelete()
    if same == name and left == count then
        ignored += 1
        if ignored >= MAX_IGNORED then
            Logger.warn("Auto Delete Stickers: the game does not delete " .. name .. "; switched off")
            Config.set("toys.autodelete", false)
            return false
        end
    else
        ignored = 0
        Logger.info(("Deleted a sticker: %s (%d left)"):format(name, count - 1))
    end
    return true
end

function StickerStacker.init()
    Binder.toggle("toys.stickerstacker", function()
        TaskManager:Loop("toys.stickerstacker", function()
            return math.max(Config.get("toys.stackinterval"), 1) * 60
        end, StickerStacker.activate)
    end, function()
        TaskManager:Cancel("toys.stickerstacker")
    end)
    Binder.toggle("toys.autodelete", function()
        ignored = 0
        TaskManager:Loop("toys.autodelete", 2, deleteStep)
    end, function()
        TaskManager:Cancel("toys.autodelete")
    end)
end

return StickerStacker
