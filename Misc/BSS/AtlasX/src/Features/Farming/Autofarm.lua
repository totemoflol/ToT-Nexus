--[[
    Features/Farming/Autofarm.lua
    Farms pollen in the selected field.

    Each cycle:
      1. Pick the field (Field 1, or rotate Field 1-3 every
         autofarm.fieldinterval minutes - Atlas "field farming rotation").
      2. Travel there, place sprinklers when needed.
      3. Walk the selected pattern while swinging the collector; between
         pattern points walk to the nearest token/bubble/flame/cloud inside
         the field (autofarm.farmtokens, farmbubbles, ...).
    The job yields to Convert (bag full), toys, planters and combat jobs
    through Runner.shouldContinue().
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Runner = require("Features/Runner")
local Patterns = require("Features/Farming/Patterns")
local Sprinklers = require("Features/Farming/Sprinklers")
local Player = require("Game/Player")
local Fields = require("Game/Fields")
local Movement = require("Game/Movement")
local Tokens = require("Game/Tokens")
local Remotes = require("Game/Remotes")
local FarmState = require("Features/Farming/FarmState")

local Autofarm = {}

local rotationStart = os.clock()
local MAX_TARGETS_PER_POINT = 6

-- Field slots in use (Field 1 always, Field 2/3 when rotating and not "None").
function Autofarm.fieldSlots()
    local slots = {}
    for index = 1, 3 do
        local field = Config.get("autofarm.field" .. index)
        if field and field ~= "None" and field ~= "" and Fields.zone(field) then
            table.insert(slots, field)
        end
        if not Config.get("autofarm.rotate") then
            break
        end
    end
    return slots
end

function Autofarm.currentField()
    local override = FarmState.override()
    if override and Fields.zone(override) then
        return override
    end
    local slots = Autofarm.fieldSlots()
    if #slots == 0 then
        return nil
    end
    if #slots == 1 then
        return slots[1]
    end
    local interval = math.max(Config.get("autofarm.fieldinterval"), 1) * 60
    local index = math.floor((os.clock() - rotationStart) / interval) % #slots + 1
    return slots[index]
end

-- Swings the collector while farming (Atlas autodig).
local function startDigging()
    if not Config.get("autofarm.autodig") or TaskManager:Has("autofarm.dig") then
        return
    end
    TaskManager:Loop("autofarm.dig", 0.12, function()
        local tool = Player.tool()
        if tool then
            pcall(function()
                tool:Activate()
            end)
        else
            Remotes.event("ToolCollect")
        end
    end)
end

local function stopDigging()
    TaskManager:Cancel("autofarm.dig")
end
Autofarm.startDigging = startDigging
Autofarm.stopDigging = stopDigging

local function targetKinds()
    local kinds = {}
    if Config.get("autofarm.farmtokens") then
        table.insert(kinds, "tokens")
    end
    if Config.get("autofarm.farmbubbles") then
        table.insert(kinds, "bubbles")
    end
    if Config.get("autofarm.farmflames") then
        table.insert(kinds, "flames")
    end
    if Config.get("autofarm.farmclouds") then
        table.insert(kinds, "clouds")
    end
    return kinds
end

-- Collects nearby targets in the field. Returns false if the job must stop.
-- Also used by Puffshrooms and Robo Bear Challenge (radius override).
local function collectTargets(job, field, radiusOverride)
    local kinds = targetKinds()
    if #kinds == 0 then
        return true
    end
    local radius = radiusOverride or Config.get("autofarm.tokenradius")
    for _ = 1, MAX_TARGETS_PER_POINT do
        if not Runner.shouldContinue(job) then
            return false
        end
        local position = Player.position()
        if not position then
            return false
        end
        local target = Tokens.nearest(kinds, field, position, radius)
        if not target then
            return true
        end
        Tokens.markVisited(target)
        Movement.to(target.Position, {
            mode = "Walk",
            tolerance = 2,
            timeout = 3,
            shouldContinue = function()
                return Runner.shouldContinue(job)
            end,
        })
    end
    return true
end

Autofarm.collectTargets = collectTargets

local function patternTargets(field)
    local size = Fields.size(field)
    if not size then
        return {}
    end
    local scale = math.clamp(Config.get("autofarm.patternsize"), 10, 100) / 100
    local halfX = math.max(size.X / 2 - 4, 2) * scale
    local halfZ = math.max(size.Z / 2 - 4, 2) * scale
    local targets = {}
    for _, point in ipairs(Patterns.get(Config.get("autofarm.pattern"))) do
        local world = Fields.toWorld(field, point[1] * halfX, point[2] * halfZ)
        if world then
            table.insert(targets, world)
        end
    end
    return targets
end

function Autofarm.run(job)
    local field = Autofarm.currentField()
    if not field then
        Logger.warn("Autofarm: no valid field selected")
        Runner.setStatus("Autofarm: select a field")
        task.wait(3)
        return
    end

    local continue = function()
        return Runner.shouldContinue(job)
    end

    if not Fields.contains(field, Player.position(), -2) then
        Runner.setStatus("Travelling to " .. field)
        local center = Fields.center(field)
        local arrived, reason = Movement.to(center + Vector3.new(0, 3, 0), {
            tolerance = 8,
            shouldContinue = continue,
            label = field,
        })
        if not arrived then
            if reason == "sent back by the game" or reason == "zone locked" then
                -- The game ejects players from bee zones they have not
                -- unlocked; retrying at once would just loop.
                Runner.setStatus("Can't reach " .. field .. ": the game sends you back (need more bees?)")
                local resume = os.clock() + 15
                while os.clock() < resume and continue() do
                    task.wait(0.5)
                end
            end
            return
        end
    end

    if Config.get("autofarm.autosprinkler") and Sprinklers.needsPlacement(field) then
        Runner.setStatus("Placing sprinklers in " .. field)
        Sprinklers.place(field, continue)
    end

    Runner.setStatus("Farming " .. field)
    startDigging()
    local ok, err = pcall(function()
        local moveMode = Config.get("autofarm.movement")
        for _, target in ipairs(patternTargets(field)) do
            if not continue() or Autofarm.currentField() ~= field then
                return
            end
            if not collectTargets(job, field) then
                return
            end
            Movement.to(target, {
                mode = moveMode,
                tolerance = 3,
                timeout = 5,
                shouldContinue = continue,
            })
        end
    end)
    stopDigging()
    if not ok then
        error(err, 0)
    end
end

function Autofarm.init()
    Runner.register({
        Name = "Autofarm",
        Priority = 10,
        Flag = "autofarm.enabled",
        Ready = function()
            return FarmState.farming()
        end,
        Run = Autofarm.run,
    })

    -- Restart rotation and sprinklers when the field selection changes.
    for _, flag in ipairs({ "autofarm.field1", "autofarm.field2", "autofarm.field3", "autofarm.rotate" }) do
        Config.onChanged(flag, function()
            rotationStart = os.clock()
            Sprinklers.reset()
        end)
    end
    Config.onChanged("autofarm.enabled", function(enabled)
        if not enabled and not FarmState.override() then
            stopDigging()
            local current = Runner.current()
            if current and (current.Name == "Autofarm" or current.Name == "Converting") then
                Movement.stop()
            end
        end
    end)
end

return Autofarm
