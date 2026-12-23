--[[
    Features/Combat/Puffshrooms.lua
    Finds puffshrooms and farms them down (Atlas "Puffshroom hunting").

    From the recovered Atlas handlers 115/116:
      * puffshrooms are models with a "Puffball Stem" part; their field is
        the flower zone under the stem;
      * the label above the top reads "<Rarity> Puffshroom" and "Lvl N"
        (patterns "(%a*)%s+Puffshroom" and "Lvl (%d+)");
      * filters: rarity list, level range, high-level priority, a priority
        field, blacklisted fields;
      * Coconut Field is skipped while the Coconut Crab is alive;
      * log line "Puffshroom (lvl: N): Found in <field>".
    Farming here means standing at the stem, swinging the collector and
    collecting the tokens around it until the puffshroom is gone.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Backoff = require("Core/Backoff")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local Autofarm = require("Features/Farming/Autofarm")
local Safety = require("Features/Farming/Safety")
local MobAvoidance = require("Features/Combat/MobAvoidance")
local QuestFarming = require("Features/Quests/QuestFarming")
local Fields = require("Game/Fields")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Player = require("Game/Player")

local Puffshrooms = {}

local CIRCLE_RADIUS = 7
local TOKEN_RADIUS = 28
local SCAN_CACHE_SECONDS = 2

local reported = Util.instanceMap() -- model -> true once logged
local abandoned = Util.instanceMap() -- model -> true after a timeout
local trips = Backoff.new(60, 900) -- puffshrooms the character could not get to
local scanCache, scanTime = nil, -1

local function folders()
    local list = {}
    local happenings = workspace:FindFirstChild("Happenings")
    local puffs = happenings and happenings:FindFirstChild("Puffshrooms")
    if puffs then
        table.insert(list, puffs)
    elseif happenings then
        table.insert(list, happenings)
    end
    return list
end

-- Reads rarity and level from the label above the puffshroom.
function Puffshrooms.describe(model)
    local stem = model:FindFirstChild("Puffball Stem", true)
    if not stem or not stem:IsA("BasePart") then
        return nil
    end
    local rarity, level = nil, nil
    for _, object in ipairs(model:GetDescendants()) do
        if object:IsA("TextLabel") then
            local text = object.Text
            local prefix = string.match(text, "(%a*)%s*Puffshroom")
            if prefix ~= nil and rarity == nil then
                rarity = prefix ~= "" and prefix or "Common"
            end
            local lvl = string.match(text, "Lvl%.?%s*(%d+)")
            if lvl and level == nil then
                level = tonumber(lvl)
            end
        end
    end
    return {
        model = model,
        stem = stem,
        position = stem.Position,
        rarity = rarity or "Common",
        level = level or 1,
        field = Fields.at(stem.Position),
    }
end

local function coconutCrabAlive()
    for _, monster in ipairs(Monsters.all()) do
        if string.find(monster.Name, "Coconut Crab", 1, true) then
            return true
        end
    end
    return false
end

local function allowed(info)
    if not info.field then
        return false
    end
    if not Config.isMember("puffshrooms.rarities", info.rarity) then
        return false
    end
    if info.level < Config.get("puffshrooms.minlevel") or info.level > Config.get("puffshrooms.maxlevel") then
        return false
    end
    if Config.isMember("puffshrooms.blacklist", info.field) or Safety.avoided(info.field) then
        return false
    end
    if info.field == "Coconut Field" and coconutCrabAlive() then
        if not reported[info.model] then
            reported[info.model] = true
            Logger.info("Puffshroom: Cannot farm in Coconut Field: Coconut Crab is alive")
        end
        return false
    end
    return true
end

-- All puffshrooms that pass the filters, best first.
function Puffshrooms.targets()
    if scanCache and os.clock() - scanTime < SCAN_CACHE_SECONDS then
        local alive = {}
        for _, info in ipairs(scanCache) do
            if info.model.Parent and not abandoned[info.model] and not trips:Waiting(info.model) then
                table.insert(alive, info)
            end
        end
        return alive
    end
    local found = {}
    for _, folder in ipairs(folders()) do
        for _, model in ipairs(folder:GetChildren()) do
            if not abandoned[model] and not trips:Waiting(model) then
                local info = Puffshrooms.describe(model)
                if info and allowed(info) then
                    table.insert(found, info)
                end
            end
        end
    end
    local priorityField = Config.get("puffshrooms.priorityfield")
    local highFirst = Config.get("puffshrooms.highlvlpriority")
    table.sort(found, function(a, b)
        local aPriority = a.field == priorityField
        local bPriority = b.field == priorityField
        if aPriority ~= bPriority then
            return aPriority
        end
        if a.level ~= b.level then
            if highFirst then
                return a.level > b.level
            end
            return a.level < b.level
        end
        return Movement.distanceTo(a.position) < Movement.distanceTo(b.position)
    end)
    scanCache, scanTime = found, os.clock()
    return found
end

local function active()
    return Config.get("puffshrooms.enabled") == true or QuestFarming.wants("puffshrooms")
end

function Puffshrooms.run(job)
    local info = Puffshrooms.targets()[1]
    if not info then
        return
    end
    local model = info.model
    if not reported[model] then
        reported[model] = true
        Logger.info(("%s Puffshroom (lvl: %d): Found in %s"):format(info.rarity, info.level, info.field))
    end
    Runner.setStatus(("Puffshroom (lvl %d) in %s"):format(info.level, info.field))

    local continue = function()
        return Runner.shouldContinue(job) and model.Parent ~= nil
    end
    local there, why
    if Config.get("combat.avoidmobs") and #MobAvoidance.threats(info.field, true) > 0 then
        -- a mob there: to the middle, never into it
        there, why = MobAvoidance.flyToMiddle(info.field, continue, info.field)
    else
        there, why = Movement.to(info.position + Vector3.new(0, 3, 0), { tolerance = 6, shouldContinue = continue })
    end
    if not there then
        if why ~= "cancelled" then
            Logger.warn(("Puffshroom in %s: could not get there (%s); trying again in %d s"):format(
                info.field, tostring(why), trips:Fail(model)))
            scanCache = nil
        end
        return
    end
    trips:Clear(model)

    local started = os.clock()
    local maxSeconds = math.max(Config.get("puffshrooms.maxtime"), 1) * 60
    local angle = 0
    local ok, err = pcall(function()
        while continue() and os.clock() - started < maxSeconds do
            if MobAvoidance.threat(info.field) then
                Runner.setStatus("Field mobs: fighting in " .. info.field)
                MobAvoidance.fight(info.field, continue)
                if Safety.avoided(info.field) then
                    return -- the mob won: leave this puffshroom
                end
                Runner.setStatus(("Puffshroom (lvl %d) in %s"):format(info.level, info.field))
            end
            if not Autofarm.collectTargets(job, info.field, TOKEN_RADIUS) then
                return
            end
            angle += math.pi / 2
            local target = info.position + Vector3.new(math.cos(angle) * CIRCLE_RADIUS, 3, math.sin(angle) * CIRCLE_RADIUS)
            Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 3, shouldContinue = continue })
            task.wait(0.2)
        end
    end)
    if not ok then
        error(err, 0)
    end

    if model.Parent == nil then
        Logger.success(("Puffshroom (lvl %d) in %s cleared"):format(info.level, info.field))
    elseif os.clock() - started >= maxSeconds then
        abandoned[model] = true
        Logger.warn(("Puffshroom (lvl %d) in %s: gave up after %d minutes"):format(info.level, info.field, maxSeconds / 60))
    end
    scanCache = nil
end

function Puffshrooms.init()
    Runner.register({
        Name = "Puffshrooms",
        Priority = 65,
        TripPauseMax = 0, -- each puffshroom waits by itself (trips)
        Ready = function()
            return active() and Player.alive() and Puffshrooms.targets()[1] ~= nil
        end,
        Run = Puffshrooms.run,
    })
end

return Puffshrooms
