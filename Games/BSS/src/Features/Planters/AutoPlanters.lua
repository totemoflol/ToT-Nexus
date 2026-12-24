--[[
    Features/Planters/AutoPlanters.lua
    Plants and harvests up to three planters on a timer (Atlas "Auto
    Planters: planter cycles").

    * Planting: travel to the slot's field and use the planter item
      (PlayerActivesCommand { Name = planter }).
    * What stands where and how far it has grown is read from the game's own
      list (GameModules.myPlacedPlanters): a planter that is not in it after
      planting was not planted, and one of a slot's kind that stands already
      (planted by hand or in another session) becomes that slot's.
    * Harvesting: when it is fully grown, or after `hours` if that is sooner:
      travel to it and collect it like the game's prompt does
      (PlanterModelCollect(ActorID)); the Activate (E) button where the list
      cannot be read.
    * Timers are stored in AtlasX/cache/planters-<player>.json so they
      survive rejoining.
    * Which field: the slot's own, or (Planter Method "Nectar") a field of
      the chosen nectar with the least buff time left, or (Auto Quest
      Planters) a field an unfinished quest task asks for. No two planters
      are put in one field.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Backoff = require("Core/Backoff")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local FileSystem = require("Core/FileSystem")
local Runner = require("Features/Runner")
local Player = require("Game/Player")
local Fields = require("Game/Fields")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")
local Input = require("Game/Input")
local Data = require("Game/Data")
local Hive = require("Game/Hive")
local QuestData = require("Game/QuestData")
local GameModules = require("Game/GameModules")

local AutoPlanters = {}

local SLOT_COUNT = 3
local SLOT_OFFSETS = { { 0, 0 }, { 9, 0 }, { -9, 0 } }
local RETRY_SECONDS = 120
local REFUSED_SECONDS = 600
local CONFIRM_SECONDS = 6 -- the game shows a planter this soon after it was placed, or takes it away when collected

local steps = {} -- slot index -> the cycle step it is on (Planter Cycles)
local state = {} -- slot index -> { planted, plantedAt, field, planter, x, y, z }
local retryAt = {} -- slot index -> os.clock() until which it waits after a failed use of the planter
local trips = Backoff.new(30, 900) -- slots whose spot could not be reached

local function cachePath()
    return Info.Folder .. "/cache/planters-" .. Player.get().Name .. ".json"
end

local function saveState()
    local saved = {} -- text keys: "1" = the planter of slot 1, "step1" = its cycle step
    for index, entry in pairs(state) do
        saved[tostring(index)] = entry
    end
    for index, step in pairs(steps) do
        saved["step" .. index] = step
    end
    local json = Util.jsonEncode(saved)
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
            local slot = tonumber(string.match(tostring(key), "^step(%d)$"))
            if index and type(entry) == "table" then
                state[index] = entry
            elseif slot and type(entry) == "number" then
                steps[slot] = entry
            end
        end
    end
end

local function cycles()
    return math.clamp(math.floor(tonumber(Config.get("planters.cycles")) or 1), 1, 3)
end

-- The slot's settings for its cycle step: step 2 and 3 have their own planter and field
-- ("Same" = the slot's first).
local function slotConfig(index)
    local slot = Config.get("planters.slot" .. index) or {}
    local step = math.min(steps[index] or 1, cycles())
    if step == 1 then
        return slot
    end
    local own = table.clone(slot)
    for _, key in ipairs({ "planter", "field" }) do
        local value = slot[key .. step]
        own[key] = value and value ~= "Same" and value or slot[key]
    end
    return own
end

-- The planter of that kind the player has standing, from the game's list ({ Type, Pos, GrowthPercent,
-- ActorID }), or nil.
local function standing(planter)
    local kind = string.gsub(Data.planterId(planter) or tostring(planter), "Planter$", "")
    local list = GameModules.myPlacedPlanters()
    for _, one in ipairs(list) do
        if one.Type == kind and one.Active and not one.Collected and typeof(one.Pos) == "Vector3" then
            return one
        end
    end
    return nil
end

-- A planter of the slot's kind that stands without the slot knowing: it is the slot's from now on.
local function adopt(index, slot)
    local one = standing(slot.planter)
    if not one then
        return nil
    end
    for other = 1, SLOT_COUNT do
        if other ~= index and state[other] and state[other].planted and state[other].planter == slot.planter then
            return nil
        end
    end
    state[index] = {
        planted = true,
        plantedAt = os.time(),
        field = Fields.at(one.Pos) or slot.field,
        planter = slot.planter,
        x = one.Pos.X,
        y = one.Pos.Y + 2,
        z = one.Pos.Z,
    }
    saveState()
    Logger.info(("%s stands in %s (%d%% grown)"):format(slot.planter, state[index].field, math.floor((one.GrowthPercent or 0) * 100)))
    return state[index]
end

local function slotAction(index)
    local slot = slotConfig(index)
    if not slot.enabled then
        return nil
    end
    if trips:Waiting(index) or (retryAt[index] and os.clock() < retryAt[index]) then
        return nil
    end
    local entry = state[index]
    if not entry or not entry.planted then
        entry = adopt(index, slot)
        if not entry then
            return "plant"
        end
    end
    local hours = math.max(tonumber(slot.hours) or 1, 0.1)
    if os.time() - (entry.plantedAt or 0) >= hours * 3600 then
        return "harvest"
    end
    local one = standing(entry.planter)
    return one and (one.GrowthPercent or 0) >= 1 and "harvest" or nil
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

-- Another planter of ours is already in `field`.
local function fieldTaken(field, exceptIndex)
    for index = 1, SLOT_COUNT do
        local entry = state[index]
        if index ~= exceptIndex and entry and entry.planted and entry.field == field then
            return true
        end
    end
    return false
end

local function canPlant(field, index, bees)
    local info = Data.FieldInfo[field]
    return Fields.farmable(field) and Fields.zone(field) ~= nil and (not info or info.bees <= bees)
        and not fieldTaken(field, index)
end

-- The most advanced field the hive can enter that gives `nectar` and has no planter yet.
local function nectarField(nectar, index, bees)
    local best, bestBees = nil, -1
    for field, kind in pairs(Data.FieldNectar) do
        local need = Data.FieldInfo[field] and Data.FieldInfo[field].bees or 0
        if kind == nectar and canPlant(field, index, bees)
            and (need > bestBees or (need == bestBees and field < best)) then
            best, bestBees = field, need
        end
    end
    return best
end

-- Auto Quest Planters: the field an unfinished quest task asks for.
local function questField(index, bees)
    local ok, quests = pcall(QuestData.active)
    for _, quest in ipairs(ok and quests or {}) do
        for _, questTask in ipairs(quest.Tasks) do
            if not questTask.Done then
                if questTask.Type == "Collect Nectar" then
                    local field = questTask.NectarType and nectarField(questTask.NectarType, index, bees)
                    if field then
                        return field, questTask.NectarType .. " nectar for " .. quest.Name
                    end
                elseif questTask.Type == "Collect Pollen" and questTask.Zone and canPlant(questTask.Zone, index, bees) then
                    return questTask.Zone, "pollen for " .. quest.Name
                end
            end
        end
    end
    return nil
end

-- Planter Method "Nectar": the chosen nectar with the least buff time left that no other
-- planter is growing.
local function nectarChoice(index, bees)
    local wanted = Config.get("planters.nectars") or {}
    local growing = {}
    for other = 1, SLOT_COUNT do
        local entry = state[other]
        if other ~= index and entry and entry.planted and Data.FieldNectar[entry.field] then
            growing[Data.FieldNectar[entry.field]] = true
        end
    end
    local best, bestFill, bestField = nil, nil, nil
    for _, nectar in ipairs(Data.Nectars) do
        local name = nectar[1]
        if (next(wanted) == nil or wanted[name]) and not growing[name] then
            local fill = Hive.buffFill(nectar[2]) or 0
            local field = nectarField(name, index, bees)
            if field and (not bestFill or fill < bestFill) then
                best, bestFill, bestField = name, fill, field
            end
        end
    end
    if best then
        return bestField, best .. " nectar"
    end
    return nil
end

-- The field slot `index` should plant in now, and why.
function AutoPlanters.chooseField(index)
    local bees = Hive.beeCount()
    if Config.get("planters.quests") == true then
        local field, why = questField(index, bees)
        if field then
            return field, why
        end
    end
    if Config.get("planters.method") == "Nectar" then
        local field, why = nectarChoice(index, bees)
        if field then
            return field, why
        end
    end
    return slotConfig(index).field, "slot setting"
end

-- The character did not get to slot `index`'s spot: the slot waits, longer each time.
local function tripFailed(index, place, why)
    if why ~= "cancelled" then
        Logger.warn(("Planter %d: could not get to %s (%s); trying again in %d s"):format(
            index, tostring(place), tostring(why), trips:Fail(index)))
    end
end

local function plant(job, index)
    local slot = slotConfig(index)
    local offset = SLOT_OFFSETS[index]
    local field, why = AutoPlanters.chooseField(index)
    local target = Fields.toWorld(field, offset[1], offset[2])
    if not target then
        Logger.warn("Planters: unknown field " .. tostring(field))
        retryAt[index] = os.clock() + RETRY_SECONDS
        return
    end
    Runner.setStatus(("Planting %s in %s"):format(slot.planter, field))
    local arrived, reason = Movement.to(target, {
        tolerance = 4,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not arrived then
        tripFailed(index, field, reason)
        return
    end
    trips:Clear(index)
    task.wait(0.4)
    local ok, err = Remotes.useItem(slot.planter)
    if not ok then
        Logger.warn("Failed to plant " .. slot.planter .. ": " .. tostring(err))
        retryAt[index] = os.clock() + RETRY_SECONDS
        return
    end
    if GameModules.canListPlanters() then
        local one = Util.waitFor(function()
            return standing(slot.planter)
        end, CONFIRM_SECONDS, 0.25)
        if not one then
            Logger.warn(("%s was not planted in %s: none left, or the game does not allow it there; next try in %d min"):format(
                slot.planter, field, REFUSED_SECONDS / 60))
            retryAt[index] = os.clock() + REFUSED_SECONDS
            return
        end
    else
        task.wait(1.5)
    end
    local position = Player.position()
    state[index] = {
        planted = true,
        plantedAt = os.time(),
        field = field,
        planter = slot.planter,
        x = position and position.X,
        y = position and position.Y,
        z = position and position.Z,
    }
    saveState()
    Logger.info(("Planted %s in %s (%s)"):format(slot.planter, field, why))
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
    local arrived, reason = Movement.to(position, {
        tolerance = 4,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not arrived then
        tripFailed(index, entry.field, reason)
        return
    end
    trips:Clear(index)
    task.wait(0.4)
    local one = standing(entry.planter)
    local id = one and one.ActorID or actorId(planterNear(position))
    local collected = false
    if id then
        collected = Remotes.event("PlanterModelCollect", id)
        if collected and one then
            collected = Util.waitFor(function()
                local now = standing(entry.planter)
                return not now or now.ActorID ~= id
            end, CONFIRM_SECONDS, 0.25) == true
        end
    elseif GameModules.canListPlanters() then
        collected = true -- it is not there any more: harvested by hand, or gone
    end
    if not collected and not one then
        collected = Input.pressActivateButton(2)
    end
    if collected then
        Logger.info("Harvested " .. tostring(entry.planter))
        steps[index] = (steps[index] or 1) % cycles() + 1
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
    table.clear(steps)
    table.clear(retryAt)
    trips:Reset()
    saveState()
end

-- { { Name, Seconds (<= 0: ready) }, ... } of the planters that are growing.
function AutoPlanters.timers()
    local list = {}
    if Config.get("planters.enabled") ~= true then
        return list
    end
    for index = 1, SLOT_COUNT do
        local slot, entry = slotConfig(index), state[index]
        if slot.enabled and entry and entry.planted then
            local left = math.max(tonumber(slot.hours) or 1, 0.1) * 3600 - (os.time() - (entry.plantedAt or 0))
            table.insert(list, { Name = ("%s, %s"):format(tostring(entry.planter), tostring(entry.field)), Seconds = left })
        end
    end
    return list
end

--[[
    How the slots stand, for the Planters tab: { { On, Name = "Paper Planter", Field, Text, Grown }, ... }.
    Grown is 0 to 1 (nil: nothing planted): by the game's own count where it can be read, else by the time.
]]
function AutoPlanters.slots()
    local list = {}
    for index = 1, SLOT_COUNT do
        local slot, entry = slotConfig(index), state[index]
        local row = { On = slot.enabled == true, Name = slot.planter, Field = slot.field, Text = slot.enabled and "not planted" or "off" }
        if slot.enabled and entry and entry.planted then
            local whole = math.max(tonumber(slot.hours) or 1, 0.1) * 3600
            local passed = os.time() - (entry.plantedAt or 0)
            local one = standing(entry.planter)
            row.Name, row.Field = tostring(entry.planter), tostring(entry.field)
            row.Grown = math.clamp(math.max(passed / whole, one and tonumber(one.GrowthPercent) or 0), 0, 1)
            row.Text = row.Grown >= 1 and "ready" or "ready in " .. Util.formatDuration(whole - passed)
        end
        if slot.enabled and cycles() > 1 then
            row.Text ..= (" (step %d of %d)"):format(math.min(steps[index] or 1, cycles()), cycles())
        end
        list[index] = row
    end
    return list
end

function AutoPlanters.init()
    loadState()
    for index = 1, SLOT_COUNT do -- a changed slot is tried at once
        for _, setting in ipairs({ "enabled", "planter", "field" }) do
            Config.onChanged(("planters.slot%d.%s"):format(index, setting), function()
                retryAt[index] = nil
                trips:Clear(index)
            end)
        end
    end
    Runner.register({
        Name = "Planters",
        Priority = 80,
        TripPauseMax = 0, -- each slot waits by itself (tripFailed)
        Ready = function()
            return Config.get("planters.enabled") == true and nextDueSlot() ~= nil
        end,
        Run = AutoPlanters.run,
    })
end

return AutoPlanters
