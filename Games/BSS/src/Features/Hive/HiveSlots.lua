--[[
    Features/Hive/HiveSlots.lua
    Buys hive slots until the hive is full (50 cells), waiting for the honey
    when the next one costs more than there is.

    Purchase call from the Atlas Hive Monitor in this repository:
      ItemPackageEvent:InvokeServer("Purchase", { Type = "Hive Slot", Category = "HiveSlot", Amount = 1 })
    Each purchase is logged as "Purchasing hive slot", so the Atlas Hive
    Monitor (which watches the Console tab) keeps working with ToT Hub.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Config = require("Configuration/ConfigManager")
local Binder = require("Features/Binder")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local HiveSlots = {}

local MAX_CELLS = 50
local SAVING_WAIT = 20 -- seconds between looks while the honey is not enough
local MAX_FAILS = 3 -- purchases that failed in a row before it gives up

local fails = 0
local waiting = false

local function stopBuying(message)
    Logger.warn(message)
    Config.setLocal("hive.buyslots", false) -- this account's trouble: the others go on
    return false
end

local function step()
    waiting = false
    local before = Hive.unlockedCount()
    if before >= MAX_CELLS then
        Logger.info("Maximum hive slots reached")
        return false -- the switch stays on: other accounts with this config may still need slots
    end
    local cost = GameModules.cost("Hive Slot", "HiveSlot")
    if cost and Player.honey() < cost then
        waiting = true
        Logger.warnEvery(1800, ("Hive slot %d costs %s honey: buying it once you have that"):format(before + 1, Util.formatNumber(cost)))
        return true
    end
    Logger.info("Purchasing hive slot (" .. before .. " owned)")
    local ok, err = Remotes.purchase("Hive Slot", "HiveSlot", 1)
    task.wait(1.5)
    local after = Hive.unlockedCount()
    if after > before then
        fails = 0
        Logger.success("Purchased hive slot (" .. after .. " total)")
        return true
    end
    if ok and not cost then
        return stopBuying("Not enough honey for the next hive slot; stopping")
    end
    fails += 1
    if fails >= MAX_FAILS then
        return stopBuying(("The hive slot was not bought %d times in a row (%s); stopping"):format(fails, tostring(err or "no reply")))
    end
    return true
end

function HiveSlots.init()
    Binder.toggle("hive.buyslots", function()
        fails = 0
        TaskManager:Loop("hive.buyslots", function()
            return waiting and SAVING_WAIT or 2
        end, step)
    end, function()
        TaskManager:Cancel("hive.buyslots")
    end)
end

return HiveSlots
