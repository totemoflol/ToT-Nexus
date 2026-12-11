--[[
    Features/Hive/HiveSlots.lua
    Buys hive slots until the hive is full (50 cells).

    Purchase call from the Atlas Hive Monitor in this repository:
      ItemPackageEvent:InvokeServer("Purchase", { Type = "Hive Slot", Category = "HiveSlot", Amount = 1 })
    Each purchase is logged as "Purchasing hive slot", so the Atlas Hive
    Monitor (which watches the Console tab) keeps working with Atlas X.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Config = require("Configuration/ConfigManager")
local Binder = require("Features/Binder")
local Hive = require("Game/Hive")
local Remotes = require("Game/Remotes")

local HiveSlots = {}

local MAX_CELLS = 50

local function step()
    local before = Hive.unlockedCount()
    if before >= MAX_CELLS then
        Logger.info("Maximum hive slots reached")
        Config.set("hive.buyslots", false)
        return false
    end
    Logger.info("Purchasing hive slot (" .. before .. " owned)")
    local ok, err = Remotes.purchase("Hive Slot", "HiveSlot", 1)
    if not ok then
        Logger.warn("Hive slot purchase failed: " .. tostring(err))
        return
    end
    task.wait(1.5)
    local after = Hive.unlockedCount()
    if after > before then
        Logger.success("Purchased hive slot (" .. after .. " total)")
    else
        Logger.warn("Not enough honey for the next hive slot; stopping")
        Config.set("hive.buyslots", false)
        return false
    end
end

function HiveSlots.init()
    Binder.toggle("hive.buyslots", function()
        TaskManager:Loop("hive.buyslots", 2, step)
    end, function()
        TaskManager:Cancel("hive.buyslots")
    end)
end

return HiveSlots
