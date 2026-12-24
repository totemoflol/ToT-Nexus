--[[
    Features/Farming/Sprouts.lua
    Sprout farming (Farming > Sprout Settings).

    Follows the outline of Atlas's readable sprout handler (handler 111):
    keep a set of the "Sprout" children of workspace.Sprouts; when one is in
    an allowed field, log "Sprout: Found in <field> (<rarity>)", farm that
    field until the sprout is gone (or MAX_FARM seconds pass), then keep
    farming it for LOOT_TIME seconds to pick up what it dropped. Mountain Top
    Field is skipped while Mondo Chick is near it and Coconut Field while the
    Coconut Crab is up, as Atlas does.

    Planting: with "Auto Plant Sprouts" on, no sprout up, the player standing
    in the main field (Farming > Field) and "Amount Left" above 0, a Magic
    Bean is used there; "Amount Left" then goes down by one. "Plant During
    Day Only" / "Plant During Night Only" use Lighting.ClockTime the way
    Atlas does (day: before 19:00, night: 19:00 or later or 5:00 or earlier).

    ToT Hub's own code: farming is done by Autofarm through a FarmState
    override, so converting, sprinklers, patterns and token collection work
    as on any other field. How Atlas reads a sprout's rarity is not in the
    readable part of Atlas; Sprouts.rarity reads a Rarity attribute or value
    if the game has one, and otherwise guesses from the sprout's colour.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local FieldChoice = require("Features/Farming/FieldChoice")
local Logger = require("Core/Logger")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local FarmState = require("Features/Farming/FarmState")
local Stats = require("Features/Home/Stats")
local Bosses = require("Game/Bosses")
local Fields = require("Game/Fields")
local Monsters = require("Game/Monsters")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local Sprouts = {}

Sprouts.MAX_FARM = 300 -- [Atlas] seconds on one sprout
Sprouts.LOOT_TIME = 20 -- [Atlas] seconds of farming after it is gone
Sprouts.PLANT_COOLDOWN = 30 -- seconds between Magic Bean attempts
Sprouts.MONDO_RADIUS = 40 -- [Atlas] Mondo Chick this close skips Mountain Top
local OVERRIDE_PRIORITY = 40 -- above quests (20) and progression

Sprouts.Rarities = { "Basic", "Rare", "Epic", "Legendary", "Supreme", "Moon", "Gummy", "Festive" }

-- Best guess at sprout colours (the game's own table is not readable).
local PALETTE = {
    { "Basic", Color3.fromRGB(163, 162, 165) },
    { "Rare", Color3.fromRGB(220, 220, 230) },
    { "Epic", Color3.fromRGB(245, 205, 48) },
    { "Legendary", Color3.fromRGB(4, 175, 236) },
    { "Supreme", Color3.fromRGB(75, 151, 75) },
    { "Moon", Color3.fromRGB(110, 153, 202) },
    { "Gummy", Color3.fromRGB(255, 102, 204) },
    { "Festive", Color3.fromRGB(196, 40, 28) },
}

local tracked = {} -- sprout -> true
local current = nil -- { sprout, field, rarity, started, lootUntil }
local skipped = {} -- sprout -> true (logged as skipped)
local lastPlant = -math.huge
local connections = {}

-------------------------------------------------------------------------------
-- Reading sprouts
-------------------------------------------------------------------------------

local function folder()
    return workspace:FindFirstChild("Sprouts")
end

function Sprouts.position(sprout)
    if not sprout or not sprout.Parent then
        return nil
    end
    if sprout:IsA("BasePart") then
        return sprout.Position
    end
    if sprout:IsA("Model") then
        local ok, pivot = pcall(sprout.GetPivot, sprout)
        if ok and pivot then
            return pivot.Position
        end
        local part = sprout.PrimaryPart or sprout:FindFirstChildWhichIsA("BasePart", true)
        return part and part.Position
    end
    return nil
end

local function knownRarity(text)
    if type(text) ~= "string" then
        return nil
    end
    local lower = string.lower(text)
    for _, rarity in ipairs(Sprouts.Rarities) do
        if string.find(lower, string.lower(rarity), 1, true) then
            return rarity
        end
    end
    return nil
end

local function colourOf(sprout)
    local part = sprout:IsA("BasePart") and sprout or sprout:FindFirstChildWhichIsA("BasePart", true)
    return part and part.Color
end

local function nearestColour(colour)
    local best, bestDistance = nil, math.huge
    for _, entry in ipairs(PALETTE) do
        local c = entry[2]
        local d = (colour.R - c.R) ^ 2 + (colour.G - c.G) ^ 2 + (colour.B - c.B) ^ 2
        if d < bestDistance then
            best, bestDistance = entry[1], d
        end
    end
    return best
end

-- Rarity name, or "Unknown".
function Sprouts.rarity(sprout)
    for _, key in ipairs({ "Rarity", "Type", "SproutType" }) do
        local found = knownRarity(sprout:GetAttribute(key))
        if found then
            return found
        end
        local value = sprout:FindFirstChild(key)
        if value and value:IsA("StringValue") then
            found = knownRarity(value.Value)
            if found then
                return found
            end
        end
    end
    local fromName = sprout.Name ~= "Sprout" and knownRarity(sprout.Name)
    if fromName then
        return fromName
    end
    local colour = colourOf(sprout)
    return colour and nearestColour(colour) or "Unknown"
end

function Sprouts.list()
    local list = {}
    for sprout in pairs(tracked) do
        if sprout.Parent then
            table.insert(list, sprout)
        else
            tracked[sprout] = nil
        end
    end
    return list
end

local function inSet(setting, value)
    local set = Config.get(setting)
    return type(set) ~= "table" or next(set) == nil or set[value] == true
end

-- Why a sprout in `field` should not be farmed right now (or nil).
local function blocked(field, position)
    if field == "Mountain Top Field" then
        for _, mondo in ipairs(Monsters.find("Mondo")) do
            local at = Monsters.position(mondo)
            if at and (at - position).Magnitude <= Sprouts.MONDO_RADIUS then
                return "Mondo Chick is there"
            end
        end
    elseif field == "Coconut Field" then
        local crab = Bosses.byName("Coconut Crab")
        if crab and Bosses.isUp(crab) then
            return "Coconut Crab is up"
        end
    end
    return nil
end

-- The sprout to farm: { sprout, field, rarity } or nil.
function Sprouts.pick()
    for _, sprout in ipairs(Sprouts.list()) do
        local position = Sprouts.position(sprout)
        local field = position and Fields.at(position)
        if field and inSet("sprouts.fields", field) then
            local rarity = Sprouts.rarity(sprout)
            if rarity == "Unknown" or inSet("sprouts.rarities", rarity) then
                local reason = blocked(field, position)
                if not reason then
                    return { sprout = sprout, field = field, rarity = rarity }
                elseif not skipped[sprout] then
                    skipped[sprout] = true
                    Logger.info(("Sprout: skipping %s (%s)"):format(field, reason))
                end
            end
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- Farming
-------------------------------------------------------------------------------

local function finish()
    current = nil
    FarmState.clearOverride("sprouts")
end

local function farm()
    local now = os.clock()
    if current then
        local gone = not current.sprout.Parent or not tracked[current.sprout]
        if current.lootUntil then
            if now >= current.lootUntil then
                Logger.info("Sprout: done in " .. current.field)
                finish()
            end
            return
        end
        if gone or now - current.started >= Sprouts.MAX_FARM then
            if gone then
                Stats.increment("Total Sprouts")
                Logger.success("Sprout: finished in " .. current.field)
            else
                Logger.warn("Sprout: still up after " .. Sprouts.MAX_FARM .. "s, leaving " .. current.field)
                skipped[current.sprout] = true
                tracked[current.sprout] = nil
            end
            if gone and Config.get("sprouts.collect") then
                current.lootUntil = now + Sprouts.LOOT_TIME
                FarmState.setOverride("sprouts", current.field, OVERRIDE_PRIORITY, "Sprout loot")
            else
                finish()
            end
        end
        return
    end

    local plan = Sprouts.pick()
    if not plan then
        return
    end
    plan.started = now
    current = plan
    Logger.info(("Sprout: Found in %s (%s)"):format(plan.field, plan.rarity))
    FarmState.setOverride("sprouts", plan.field, OVERRIDE_PRIORITY, ("Sprout (%s)"):format(plan.rarity))
end

-------------------------------------------------------------------------------
-- Planting
-------------------------------------------------------------------------------

-- [Atlas] day: ClockTime < 19; night: ClockTime >= 19 or <= 5.
function Sprouts.timeAllowed(clockTime)
    local day = Config.get("sprouts.plantday") == true
    local night = Config.get("sprouts.plantnight") == true
    if not day and not night then
        return true
    end
    clockTime = tonumber(clockTime or Services.Lighting.ClockTime) or 12
    local isNight = clockTime >= 19 or clockTime <= 5
    return (day and not isNight) or (night and isNight)
end

function Sprouts.setAmount(amount)
    amount = tonumber(amount)
    if amount and amount > 0 then
        amount = math.floor(amount)
        Config.set("sprouts.amount", amount)
        Config.set("sprouts.left", amount)
    else
        Config.set("sprouts.amount", 0)
        Config.set("sprouts.left", 0)
    end
end

function Sprouts.leftText()
    local amount = tonumber(Config.get("sprouts.amount")) or 0
    if amount <= 0 then
        return "Amount Left: ?"
    end
    return "Amount Left: " .. tostring(Config.get("sprouts.left") or 0)
end

-- Why no Magic Bean is planted now (or nil when it should be).
function Sprouts.plantProblem()
    if not Config.get("sprouts.plant") then
        return "Plant Sprouts is off"
    end
    local left = tonumber(Config.get("sprouts.left")) or 0
    if (tonumber(Config.get("sprouts.amount")) or 0) <= 0 or left <= 0 then
        return "no sprouts left to plant"
    end
    if #Sprouts.list() > 0 or current then
        return "a sprout is already up"
    end
    if os.clock() - lastPlant < Sprouts.PLANT_COOLDOWN then
        return "waiting for the last Magic Bean"
    end
    if not Sprouts.timeAllowed() then
        return "wrong time of day"
    end
    local field = FieldChoice.field()
    local position = Player.position()
    if not field or not position or not Fields.contains(field, position) then
        return "not in " .. tostring(field)
    end
    return nil
end

local lastProblem = nil

local function plant()
    local problem = Sprouts.plantProblem()
    if problem ~= lastProblem then
        lastProblem = problem
        if problem and Config.get("sprouts.plant") then
            Logger.debug("Sprout planting: " .. problem)
        end
    end
    if problem then
        return
    end
    lastPlant = os.clock()
    local field = FieldChoice.field()
    local ok = Remotes.useItem("Magic Bean")
    if ok == false then
        Logger.warn("Sprout: Magic Bean could not be used")
        return
    end
    Config.set("sprouts.left", math.max((tonumber(Config.get("sprouts.left")) or 1) - 1, 0))
    Logger.info("Planting sprout in " .. tostring(field))
end

-------------------------------------------------------------------------------
-- Tracking and start/stop
-------------------------------------------------------------------------------

local function track(child)
    if child.Name == "Sprout" or knownRarity(child.Name) then
        tracked[child] = true
    end
end

local function startTracking()
    if #connections > 0 then
        return
    end
    local sprouts = folder()
    if not sprouts then
        -- workspace.Sprouts may arrive after ToT Hub loads.
        table.insert(connections, workspace.ChildAdded:Connect(function(child)
            if child.Name == "Sprouts" then
                for _, connection in ipairs(connections) do
                    connection:Disconnect()
                end
                table.clear(connections)
                startTracking()
            end
        end))
        return
    end
    for _, child in ipairs(sprouts:GetChildren()) do
        track(child)
    end
    table.insert(connections, sprouts.ChildAdded:Connect(track))
    table.insert(connections, sprouts.ChildRemoved:Connect(function(child)
        tracked[child] = nil
    end))
end

local function stopTracking()
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    table.clear(connections)
    table.clear(tracked)
end

function Sprouts.update()
    if Config.get("sprouts.enabled") then
        farm()
    elseif current then
        finish()
    end
    plant()
end

-- Text for the Farming tab.
function Sprouts.status()
    if current then
        if current.lootUntil then
            return "Collecting sprout loot in " .. current.field
        end
        return ("Farming %s sprout in %s"):format(current.rarity, current.field)
    end
    if Config.get("sprouts.enabled") then
        return "Waiting for a sprout"
    end
    return "Off"
end

function Sprouts.current()
    return current
end

local running = { farm = false, plant = false }

local function refresh()
    if running.farm or running.plant then
        startTracking()
        TaskManager:Loop("sprouts", 1, Sprouts.update)
    else
        TaskManager:Cancel("sprouts")
        stopTracking()
        finish()
    end
end

function Sprouts.init()
    Binder.toggle("sprouts.enabled", function()
        running.farm = true
        refresh()
    end, function()
        running.farm = false
        finish()
        refresh()
    end)
    Binder.toggle("sprouts.plant", function()
        running.plant = true
        refresh()
    end, function()
        running.plant = false
        refresh()
    end)
end

-- For tests.
function Sprouts._reset()
    finish()
    table.clear(skipped)
    lastPlant = -math.huge
end

return Sprouts
