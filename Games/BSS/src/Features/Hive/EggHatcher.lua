--[[
    Features/Hive/EggHatcher.lua
    Hatches the selected egg into every empty hive cell (Atlas "hatching:
    ConstructHiveCellFromEgg(x, y, eggType, 1, false)").
    Stops by itself when there are no empty cells or no eggs left.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Hive = require("Game/Hive")
local Remotes = require("Game/Remotes")

local EggHatcher = {}

local function step()
    if not Hive.ready() then
        return
    end
    local empty = Hive.emptyCells()
    if #empty == 0 then
        Logger.info("Egg hatcher: no empty cells left")
        Config.set("hive.hatch", false)
        return false
    end
    local cell = empty[1]
    local egg = Config.get("hive.hatchegg")
    Remotes.event("ConstructHiveCellFromEgg", cell.x, cell.y, egg, 1, false)
    local hatched = Util.waitFor(function()
        local now = Hive.cellAt(cell.x, cell.y)
        return now and not Hive.isEmptyType(now.type)
    end, 4, 0.25)
    if hatched then
        Logger.success(("Hatched %s egg at cell %d,%d"):format(egg, cell.x, cell.y))
    else
        Logger.warn("Failed to hatch " .. egg .. " egg (none left?) - stopping")
        Config.set("hive.hatch", false)
        return false
    end
end

function EggHatcher.init()
    Binder.toggle("hive.hatch", function()
        TaskManager:Loop("hive.hatch", 1, step)
    end, function()
        TaskManager:Cancel("hive.hatch")
    end)
end

return EggHatcher
