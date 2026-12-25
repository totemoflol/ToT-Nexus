--[[
    Features/Hive/BeeRoller.lua
    Atlas "Auto Royal Jelly" and "Auto Gifted Basic Bee".

      Royal Jelly   uses Royal Jelly on one cell until the bee matches a
                    target (bee type or "Any <rarity>"), optionally gifted.
      Gifted Basic  uses Basic Eggs on one cell (a Royal Jelly while it holds
                    a plain Basic Bee) until it holds a gifted Basic Bee.

    Before rolling, the game's "are you sure?" prompts for replacing
    legendary / mythic / gifted bees are switched off with
    PlayerSettingsEvent (same calls as the recovered Atlas worker), so a
    roll is never blocked by a dialog.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Pace = require("Core/Pace")
local Binder = require("Features/Binder")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Remotes = require("Game/Remotes")
local Notify = require("UI/Notify")

local BeeRoller = {}

local MAX_UNCHANGED = 5 -- uses in a row after which the cell was still the same

local uses = 0
local unchanged = 0

-- True when `cell` satisfies the configured targets.
function BeeRoller.matches(cell)
    if not cell or Hive.isEmptyType(cell.type) then
        return false
    end
    local mode = Config.get("hive.rollermode")
    if mode == "Gifted Basic" then
        return cell.type == "BasicBee" and cell.gifted
    end
    if Config.get("hive.requiregifted") and not cell.gifted then
        return false
    end
    local targets = Config.get("hive.targets") or {}
    if targets[cell.type] then
        return true
    end
    local rarity = Data.rarityOf(cell.type)
    return rarity ~= nil and targets["Any " .. rarity] == true
end

local function disablePrompts()
    for _, setting in ipairs({ "RollToLegendary", "RollToMythic", "RollToMutation", "RollToGifted" }) do
        Remotes.setPlayerSetting(setting, false)
    end
end

local function finish(message, success)
    if success then
        Logger.success(message)
    else
        Logger.warn(message)
    end
    Notify.show("Bee roller", message, 8)
    Config.set("hive.roller", false)
end

local function step()
    if Hive.owned() and not Hive.ready() then
        return true -- its bees are still arriving
    end
    local x, y = Config.get("hive.cellx"), Config.get("hive.celly")
    local cell = Hive.cellAt(x, y)
    if not cell then
        finish(("Cell %d,%d not found in your hive"):format(x, y), false)
        return false
    end
    if BeeRoller.matches(cell) then
        finish(("Cell %d,%d: got %s%s after %d uses"):format(x, y, cell.type, cell.gifted and " (gifted)" or "", uses), true)
        return false
    end
    if uses >= Config.get("hive.maxuses") then
        finish(("Stopped after %d uses (limit)"):format(uses), false)
        return false
    end

    local basic = Config.get("hive.rollermode") == "Gifted Basic"
    if not basic and next(Config.get("hive.targets") or {}) == nil then
        finish("Choose at least one target bee first", false)
        return false
    end
    if cell.locked or (not basic and Hive.isEmptyType(cell.type)) then
        finish(("Cell %d,%d is %s"):format(x, y, cell.locked and "locked" or "empty: a Royal Jelly needs a bee"), false)
        return false
    end
    -- for a Gifted Basic the two alternate: the game takes no Basic egg on a Basic Bee
    local item = (basic and cell.type ~= "BasicBee") and "Basic" or "RoyalJelly"
    local count, known = GameModules.itemCount(item)
    if known and count <= 0 then
        finish(("No %s left after %d uses"):format(item == "Basic" and "Basic Eggs" or "Royal Jelly", uses), false)
        return false
    end
    local beforeType = cell.type
    local ok, err = Remotes.event("ConstructHiveCellFromEgg", x, y, item, 1, false)
    if not ok then
        finish("Roll failed: " .. tostring(err), false)
        return false
    end
    uses += 1
    Logger.info(("Applying %s to cell %d,%d (%d)"):format(item, x, y, uses))

    -- Wait for the cell to update (type change or gifted flag).
    local deadline = Pace.clock() + 3
    while Pace.clock() < deadline do
        local now = Hive.cellAt(x, y)
        if now and (now.type ~= beforeType or now.gifted ~= cell.gifted or BeeRoller.matches(now)) then
            unchanged = 0
            return true
        end
        task.wait(0.2)
    end
    unchanged += 1
    if unchanged >= MAX_UNCHANGED then
        finish(("Cell %d,%d did not change %d times in a row; stopping"):format(x, y, unchanged), false)
        return false
    end
    return true
end

function BeeRoller.init()
    Binder.toggle("hive.roller", function()
        uses, unchanged = 0, 0
        disablePrompts()
        TaskManager:Loop("hive.roller", 0.6, step)
    end, function()
        TaskManager:Cancel("hive.roller")
    end)
end

return BeeRoller
