--[[
    Features/Hive/Mutations.lua
    Toys > Hive > Auto Mutations: feeds the bee in the chosen cell until it has a ticked
    mutation.

    What the game says about the food: a Bitterberry has a small chance to mutate the bee, an
    Atomic Treat always does, a Neonberry makes it radioactive for a while. None of them
    changes the bee itself (a Royal Jelly would, so it is not offered here).
    A bee's mutation: stats.Honeycomb["x1"]["y1"].Mutas[<type>] = value.
    Uses the cell and Max Uses of the Bee Roller, never at the same time as it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Binder = require("Features/Binder")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local HiveBuilder = require("Features/Hive/HiveBuilder")
local Remotes = require("Game/Remotes")
local Notify = require("UI/Notify")

local Mutations = {}

Mutations.Foods = { "Bitterberry", "Atomic Treat", "Neonberry" }
Mutations.Names = {
    "Ability Rate", "Attack", "Convert Rate", "Critical Chance", "Energy", "Gather Amount", "Instant Conversion", "Movespeed",
}

local NAME_OF = { -- the game's types (BeeMutations.GetMutationTypes)
    ConvRateMul = "Convert Rate",
    ConvRateAdd = "Convert Rate",
    AttackMul = "Attack",
    AttackAdd = "Attack",
    GatherMul = "Gather Amount",
    GatherAdd = "Gather Amount",
    Energy = "Energy",
    InstantConversion = "Instant Conversion",
    Movespeed = "Movespeed",
    CriticalChance = "Critical Chance",
    AbilityRate = "Ability Rate",
}

local uses = 0

-- The mutations of the bee in cell x, y as names: { ["Attack"] = true }.
function Mutations.of(x, y)
    local stats = GameModules.stats()
    local column = stats and type(stats.Honeycomb) == "table" and stats.Honeycomb["x" .. x]
    local bee = type(column) == "table" and column["y" .. y]
    local names = {}
    for kind in pairs(type(bee) == "table" and type(bee.Mutas) == "table" and bee.Mutas or {}) do
        names[NAME_OF[kind] or tostring(kind)] = true
    end
    return names
end

local function finish(message, good)
    if good then
        Logger.success("Auto Mutations: " .. message)
    else
        Logger.warn("Auto Mutations: " .. message)
    end
    Notify.show("Auto Mutations", message, 8)
    Config.set("hive.mutate", false)
    return false
end

local function step()
    local x, y = Config.get("hive.cellx"), Config.get("hive.celly")
    local wanted = Config.get("hive.mutations") or {}
    local food = Config.get("hive.mutatefood")
    if Util.countSet(wanted) == 0 then
        return finish("Tick at least one mutation first")
    elseif Config.get("hive.roller") == true or HiveBuilder.enabled() then
        return finish("Switch the bee roller, Auto Build Hive and Build Hive Stages off first")
    end
    local cell = Hive.cellAt(x, y)
    if not cell or cell.locked or Hive.isEmptyType(cell.type) then
        return finish(("There is no bee in cell %d,%d"):format(x, y))
    end
    for name in pairs(Mutations.of(x, y)) do
        if wanted[name] == true then
            return finish(("The bee in cell %d,%d has %s (after %d uses)"):format(x, y, name, uses), true)
        end
    end
    if uses >= Config.get("hive.maxuses") then
        return finish(("Stopped after %d uses (Max Uses)"):format(uses))
    end
    local item = (food:gsub("%W", ""))
    local before = GameModules.itemCount(item)
    if before <= 0 then
        return finish(("No %s left after %d uses"):format(food, uses))
    end
    if uses == 0 then
        Remotes.setPlayerSetting("RollToMutation", false) -- the game's "are you sure?"
    end
    local ok, err = Remotes.event("ConstructHiveCellFromEgg", x, y, item, 1, false)
    if not ok then
        return finish("Feeding failed: " .. tostring(err))
    end
    uses += 1
    if GameModules.itemCount(item) >= before then
        task.wait(1.5)
        if GameModules.itemCount(item) >= before then
            return finish("The bee did not take the " .. food)
        end
    end
    return true
end

function Mutations.init()
    Binder.toggle("hive.mutate", function()
        uses = 0
        TaskManager:Loop("hive.mutate", 0.8, step)
    end, function()
        TaskManager:Cancel("hive.mutate")
    end)
end

return Mutations
