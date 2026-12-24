--[[
    Features/Hive/HivePlans.lua
    The hive the player wants, shared by everything that shows or changes it (Hive tab, Hive Editor),
    and the hives they saved by name.

        HivePlans.current()            -- cells, edits (copies): { ["x,y"] = "PreciseBee" }, { ["x,y"] = true }
        HivePlans.put("3,4", "RadBee") -- one cell (nil: not planned); a change the player made
        HivePlans.set(cells, edits)    -- the whole plan
        HivePlans.undo()
        HivePlans.view()               -- how every cell stands against the plan, for drawing
        HivePlans.saveAs(name), load(name), delete(name), names(), cells(name)
        HivePlans.build(true)          -- Auto Build on / off; returns what to tell the player
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Hive = require("Game/Hive")
local HiveComps = require("Game/HiveComps")
local HivePlan = require("Game/HivePlan")

local HivePlans = {}

local MAX_NAME, MAX_SAVED, UNDO_STEPS = 30, 40, 30
local listeners = {}
local undo = {} -- { cells, edits } before the last changes
local writing = false -- several settings are being written: the listeners hear of it once

local function tell()
    if not writing then
        for _, listener in ipairs(listeners) do
            task.spawn(listener)
        end
    end
end

-- fn() after every change of the plan, whoever made it. Returns a connection.
function HivePlans.onChanged(fn)
    table.insert(listeners, fn)
    return {
        Disconnect = function()
            local index = table.find(listeners, fn)
            if index then
                table.remove(listeners, index)
            end
        end,
    }
end
for _, flag in ipairs({ "hive.plancells", "hive.planedits", "hive.strict" }) do
    Config.onChanged(flag, tell)
end

-- The plan is the same on every account with this config, Auto Build is each account's own. Cells changed
-- by hand on another account are simply built here too; when a whole other hive was loaded there, nothing
-- is rolled for it here before the player says so.
Config.onSynced(function(was)
    local before = was["hive.plancells"]
    if type(before) ~= "table" or Config.get("hive.autobuild") ~= true then
        return
    end
    local cells, edits = HivePlans.current()
    for key, beeType in pairs(cells) do
        if before[key] ~= beeType and not edits[key] then
            Config.set("hive.autobuild", false)
            Logger.warn("Auto Build is off: another account loaded another hive. Press Build here to build it")
            return
        end
    end
end)

local function map(value)
    return type(value) == "table" and table.clone(value) or {}
end

function HivePlans.current()
    return map(Config.get("hive.plancells")), map(Config.get("hive.planedits"))
end

function HivePlans.hiveCells()
    return Hive.owned() and Hive.cells() or {}
end

-- The plan is kept cell by cell; the counts are kept in step (export, progress list).
local function write(cells, edits)
    writing = true
    Config.set("hive.planmode", HivePlan.MODE_PATTERN)
    Config.set("hive.plancells", cells)
    Config.set("hive.planedits", edits)
    Config.set("hive.plancounts", HivePlan.counts(cells))
    writing = false
    tell()
end

function HivePlans.set(cells, edits)
    table.insert(undo, { HivePlans.current() })
    if #undo > UNDO_STEPS then
        table.remove(undo, 1)
    end
    write(cells, edits or {})
end

function HivePlans.put(key, beeType)
    local cells, edits = HivePlans.current()
    if cells[key] == beeType then
        return
    end
    cells[key] = beeType
    edits[key] = beeType and true or nil
    HivePlans.set(cells, edits)
end

function HivePlans.undo()
    local before = table.remove(undo)
    if before then
        write(before[1], before[2])
    end
    return before ~= nil
end

-- { ["x,y"] = { state, bee, cell } } (states: HivePlan.cellView) and the numbers of HivePlan.evaluate.
function HivePlans.view()
    local cells = HivePlans.hiveCells()
    local plan, edits = HivePlans.current()
    local result = HivePlan.evaluate(cells, HivePlan.MODE_PATTERN, plan, HivePlan.counts(plan), Config.get("hive.strict") == true)
    local byKey, views = {}, {}
    for _, cell in ipairs(cells) do
        if cell.x and cell.y then
            byKey[HivePlan.key(cell.x, cell.y)] = cell
        end
    end
    for key, status in pairs(result.status) do
        local state, bee = HivePlan.cellView(byKey[key], status, plan[key], edits[key])
        views[key] = { state = state, bee = bee, planned = plan[key], cell = byKey[key] }
    end
    return views, result
end

-- Saved hives -------------------------------------------------------------------------------------

local function saved()
    return map(Config.get("hive.saved"))
end

function HivePlans.names()
    local names = {}
    for name in pairs(saved()) do
        table.insert(names, name)
    end
    table.sort(names)
    return names
end

-- The cells of a saved hive (a copy), or nil.
function HivePlans.cells(name)
    local cells = saved()[name]
    return type(cells) == "table" and table.clone(cells) or nil
end

-- The saved hive the plan came from and whether it still is that one, or nil.
function HivePlans.loaded()
    local name = Config.get("hive.savedname")
    local cells = HivePlans.cells(name)
    if not cells then
        return nil
    end
    return name, Util.valuesEqual(cells, (HivePlans.current()))
end

-- Returns ok, message.
function HivePlans.saveAs(name)
    name = Util.trim(tostring(name or ""))
    local cells = HivePlans.current()
    local all = saved()
    if next(cells) == nil then
        return false, "The plan is empty. Choose some bees first"
    elseif name == "" or #name > MAX_NAME then
        return false, ("Give the hive a name (%d letters at most)"):format(MAX_NAME)
    elseif HiveComps.get(name) then
        return false, name .. " is a ready-made hive. Choose another name"
    elseif not all[name] and #HivePlans.names() >= MAX_SAVED then
        return false, "Too many saved hives. Delete one first"
    end
    all[name] = cells
    Config.set("hive.saved", all)
    Config.set("hive.savedname", name)
    return true, "Saved as " .. name
end

-- Makes a saved hive the plan. A running Auto Build is paused, as with a ready-made hive: nothing is
-- rolled for a plan the player has not looked at yet. Returns false when there is no such hive.
function HivePlans.load(name)
    local cells = HivePlans.cells(name)
    if not cells then
        return false
    end
    Config.set("hive.autobuild", false)
    HivePlans.set(cells)
    Config.set("hive.savedname", name)
    return true
end

function HivePlans.delete(name)
    local all = saved()
    if not all[name] then
        return false
    end
    all[name] = nil
    Config.set("hive.saved", all)
    Config.set("hive.savedname", "")
    return true
end

-- Building ----------------------------------------------------------------------------------------

function HivePlans.building()
    return Config.get("hive.autobuild") == true
end

function HivePlans.build(on)
    if not on then
        Config.set("hive.autobuild", false)
        return "Auto Build is off"
    elseif next((HivePlans.current())) == nil then
        return "The plan is empty. Choose some bees first"
    end
    Config.set("hive.autobuild", true)
    local budget = tonumber(Config.get("hive.rjbudget")) or 0
    return budget > 0 and "Auto Build started" or "Auto Build started. It only hatches eggs until you set a Royal Jelly Budget"
end

return HivePlans
