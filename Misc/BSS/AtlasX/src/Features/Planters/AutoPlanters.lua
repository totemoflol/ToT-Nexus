--[[
    Features/Planters/AutoPlanters.lua
    Plants and harvests up to three planters on a timer (Atlas "Auto
    Planters: planter cycles").

    * Planting: travel to the slot's field and use the planter item
      (PlayerActivesCommand { Name = planter }).
    * Harvesting: after `hours`, travel back to the planter and collect it:
      PlanterModelCollect(ActorID) when the planter model exposes an ActorID
      (Atlas's method), otherwise the Activate (E) button.
    * Timers are stored in AtlasX/cache/planters-<player>.json so they
      survive rejoining.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local FileSystem = require("Core/FileSystem")
local Runner = require("Features/Runner")
local Player = require("Game/Player")
local Fields = require("Game/Fields")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")
local Input = require("Game/Input")

local AutoPlanters = {}

local SLOT_COUNT = 3
local SLOT_OFFSETS = { { 0, 0 }, { 9, 0 }, { -9, 0 } }
local RETRY_SECONDS = 120

local state = {} -- slot index -> { planted, plantedAt, field, planter, x, y, z }
local retryAt = {}

local function cachePath()
    return Info.Folder .. "/cache/planters-" .. Player.get().Name .. ".json"
end

local function saveState()
    local json = Util.jsonEncode(state)
    if json then
        FileSystem.write(cachePath(), json, false)
    end
end

local function loadState()
    local ok, content = FileSystem.read(cachePath())
    local decoded = ok and Util.jsonDecode(content) or nil
    state = {}
    if type(decoded) == "table" then
        for key, entry in pairs(decoded) do
            local index = tonumber(key)
            if index and type(entry) == "table" then
                state[index] = entry
            end
        end
    end
end

local function slotConfig(index)
    return Config.get("planters.slot" .. index) or {}
end

local function slotAction(index)
    local slot = slotConfig(index)
    if not slot.enabled then
        return nil
    end
    if retryAt[index] and os.clock() < retryAt[index] then
        return nil
    end
    local entry = state[index]
    if not entry or not entry.planted then
        return "plant"
    end
    local hours = math.max(tonumber(slot.hours) or 1, 0.1)
    if os.time() - (entry.plantedAt or 0) >= hours * 3600 then
        return "harvest"
    end
    return nil
end

local function nextDueSlot()
    for index = 1, SLOT_COUNT do
        local action = slotAction(index)
        if action then
            return index, action
        end
    end
    return nil
end

-- Finds a planter model near `position` in workspace.Planters.
local function planterNear(position)
    local folder = workspace:FindFirstChild("Planters")
    if not folder or not position then
        return nil
    end
    local best, bestDistance = nil, 12
    for _, model in ipairs(folder:GetChildren()) do
        local part = model:IsA("BasePart") and model or model:FindFirstChildWhichIsA("BasePart", true)
        if part then
            local distance = (part.Position - position).Magnitude
            if distance < bestDistance then
                best, bestDistance = model, distance
            end
        end
    end
    return best
end

local function actorId(model)
    if not model then
        return nil
    end
    local attribute = model:GetAttribute("ActorID")
    if attribute then
        return attribute
    end
    local value = model:FindFirstChild("ActorID", true)
    return value and value.Value or nil
end

local function plant(job, index)
    local slot = slotConfig(index)
    local offset = SLOT_OFFSETS[index]
    local target = Fields.toWorld(slot.field, offset[1], offset[2])
    if not target then
        Logger.warn("Planters: unknown field " .. tostring(slot.field))
        retryAt[index] = os.clock() + RETRY_SECONDS
        return
    end
    Runner.setStatus(("Planting %s in %s"):format(slot.planter, slot.field))
    local arrived = Movement.to(target, {
        tolerance = 4,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not arrived then
        return
    end
    task.wait(0.4)
    local ok, err = Remotes.useItem(slot.planter)
    if not ok then
        Logger.warn("Failed to plant " .. slot.planter .. ": " .. tostring(err))
        retryAt[index] = os.clock() + RETRY_SECONDS
        return
    end
    task.wait(1.5)
    local position = Player.position()
    state[index] = {
        planted = true,
        plantedAt = os.time(),
        field = slot.field,
        planter = slot.planter,
        x = position and position.X,
        y = position and position.Y,
        z = position and position.Z,
    }
    saveState()
    Logger.info(("Planted %s in %s"):format(slot.planter, slot.field))
end

local function harvest(job, index)
    local entry = state[index]
    local position = entry.x and Vector3.new(entry.x, entry.y, entry.z) or Fields.center(entry.field)
    if not position then
        state[index] = nil
        saveState()
        return
    end
    Runner.setStatus("Harvesting " .. tostring(entry.planter))
    local arrived = Movement.to(position, {
        tolerance = 4,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not arrived then
        return
    end
    task.wait(0.4)
    local model = planterNear(position)
    local id = actorId(model)
    local collected = false
    if id then
        collected = Remotes.event("PlanterModelCollect", id)
    end
    if not collected then
        collected = Input.pressActivateButton(2)
    end
    if collected then
        Logger.info("Harvested " .. tostring(entry.planter))
        state[index] = nil
        saveState()
        task.wait(1)
    else
        Logger.warn("Could not harvest " .. tostring(entry.planter) .. "; retrying later")
        retryAt[index] = os.clock() + RETRY_SECONDS
    end
end

function AutoPlanters.run(job)
    local index, action = nextDueSlot()
    if not index then
        return
    end
    if action == "plant" then
        plant(job, index)
    else
        harvest(job, index)
    end
end

-- Forget a slot's timer (Planters tab "Reset timers").
function AutoPlanters.resetTimers()
    state = {}
    table.clear(retryAt)
    saveState()
end

-- "Planter N: <state>" lines for the Planters tab.
function AutoPlanters.describe()
    local lines = {}
    for index = 1, SLOT_COUNT do
        local slot = slotConfig(index)
        local entry = state[index]
        local text
        if not slot.enabled then
            text = "off"
        elseif entry and entry.planted then
            local remaining = (tonumber(slot.hours) or 1) * 3600 - (os.time() - (entry.plantedAt or 0))
            text = ("%s in %s, %s"):format(
                tostring(entry.planter),
                tostring(entry.field),
                remaining > 0 and ("ready in " .. Util.formatDuration(remaining)) or "ready"
            )
        else
            text = "not planted"
        end
        table.insert(lines, ("Planter %d: %s"):format(index, text))
    end
    return table.concat(lines, "\n")
end

function AutoPlanters.init()
    loadState()
    Runner.register({
        Name = "Planters",
        Priority = 80,
        Flag = "planters.enabled",
        Ready = function()
            return Config.get("planters.enabled") == true and nextDueSlot() ~= nil
        end,
        Run = AutoPlanters.run,
    })
end

return AutoPlanters
