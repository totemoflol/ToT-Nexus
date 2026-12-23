--[[
    Features/Combat/RoboChallenge.lua
    Robo Bear Challenge (Atlas "RBC" tab).

    From the recovered Atlas handlers (RBC mob lists, mask/tool, "Auto Buy
    Upgrades / Auto Use Materials", gold cogmower killer):
      * challenge mobs: Gold Cogmower, Cogmower, Cogturret, Mechsquito,
        Mega Mechsquito, each with its own switch;
      * the challenge is running while stats.RoboChallenges.ActiveChallenge is
        there (without stats: while a TextLabel "RoundLabel" is shown);
      * optional mask and collector for the challenge ("Auto RBC Mask",
        "Auto RBC Tool"), put back afterwards;
      * upgrades and materials picked from the game's buttons by name
        ("No upgrades selected" / "No materials selected" when the list is
        empty).
    Upgrade and material names are typed in by the user (comma separated,
    in priority order), because the recovered material does not include
    the lists.

    Starting a challenge: walk to Robo Bear, press E and click through its
    dialog and the start prompt. This needs a Robo Pass.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Backoff = require("Core/Backoff")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local Autofarm = require("Features/Farming/Autofarm")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local GameModules = require("Game/GameModules")
local Input = require("Game/Input")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")
local FightItems = require("Features/Combat/FightItems")

local RoboChallenge = {}

local FIGHT_RADIUS = 8
local START_WORDS = { "Start", "Begin", "Yes", "Start Challenge", "Okay", "OK" }

local nextStartAttempt = 0
local inChallengeBefore = false
local roundText = nil
local pickedButtons = Util.instanceMap()
local unreachable = Backoff.new(15, 60) -- challenge mobs the character could not get to

-- Challenge state ---------------------------------------------------------------

local foundLabel = nil -- the label found last: looked at first, the whole PlayerGui only every LABEL_SCAN
local LABEL_SCAN = 2
local lastLabelScan = -math.huge

local function roundLabel()
    if foundLabel and foundLabel.Parent and foundLabel.Text ~= "" and Input.isShown(foundLabel) then
        return foundLabel
    end
    foundLabel = nil
    local playerGui = Player.get():FindFirstChild("PlayerGui")
    if not playerGui or os.clock() - lastLabelScan < LABEL_SCAN then
        return nil
    end
    lastLabelScan = os.clock()
    for _, object in ipairs(playerGui:GetDescendants()) do
        if object.Name == "RoundLabel" and object:IsA("TextLabel") and object.Text ~= "" and Input.isShown(object) then
            foundLabel = object
            return object
        end
    end
    return nil
end

-- Cached for a moment: Runner asks often and PlayerGui is large.
local stateCache, stateTime = false, -1
function RoboChallenge.inChallenge()
    if os.clock() - stateTime < 0.5 then
        return stateCache
    end
    -- The game's own state first. Its round label stands "visible" outside the screen while no
    -- challenge runs, so the label only counts when the stats cannot be read.
    local stats = GameModules.stats()
    if stats then
        local active = type(stats.RoboChallenges) == "table" and stats.RoboChallenges.ActiveChallenge
        roundText = active and ("Round " .. tostring(active.Round)) or nil
        stateCache = active ~= nil and active ~= false
    else
        local label = roundLabel()
        roundText = label and label.Text or nil
        stateCache = label ~= nil
    end
    stateTime = os.clock()
    return stateCache
end

-- Living challenge mobs the user wants to fight, nearest first.
function RoboChallenge.targets()
    local position = Player.position()
    local found = {}
    for _, monster in ipairs(Monsters.all()) do
        for _, mob in ipairs(Data.RoboMobs) do
            if string.find(monster.Name, mob.name, 1, true) then
                -- "Gold Cogmower" also contains "Cogmower": first entry wins.
                if Config.get("rbc." .. mob.flag) and not unreachable:Waiting(monster) then
                    table.insert(found, monster)
                end
                break
            end
        end
    end
    if position then
        table.sort(found, function(a, b)
            local pa, pb = Monsters.position(a), Monsters.position(b)
            if not (pa and pb) then
                return pa ~= nil
            end
            return (pa - position).Magnitude < (pb - position).Magnitude
        end)
    end
    return found
end

-- Track Mobs: challenge mobs the game keeps as flying entities (LocalFlyingEntity: { TypeName,
-- Part, Alive }) instead of models in workspace.Monsters: the nearest one's part, or nil.
function RoboChallenge.tracked()
    local module, position = GameModules.get("LocalFlyingEntity"), Player.position()
    local ok, entities = pcall(function()
        return module.GetEntities()
    end)
    local best, bestDistance, name = nil, math.huge, nil
    for _, entity in pairs(ok and position and type(entities) == "table" and entities or {}) do
        local part = type(entity) == "table" and entity.Alive ~= false and entity.Part
        if typeof(part) == "Instance" and part:IsA("BasePart") and part.Parent then
            for _, mob in ipairs(Data.RoboMobs) do
                if string.find(tostring(entity.TypeName), mob.name, 1, true) then
                    local distance = (part.Position - position).Magnitude
                    if Config.get("rbc." .. mob.flag) and distance < bestDistance then
                        best, bestDistance, name = part, distance, mob.name
                    end
                    break
                end
            end
        end
    end
    return best, name
end

local function follow(job, part, name)
    Runner.setStatus("RBC: tracking a " .. name)
    local ahead = part.AssemblyLinearVelocity * 0.5
    Movement.to(part.Position + Vector3.new(ahead.X, 0, ahead.Z), {
        tolerance = 5,
        timeout = 3,
        quiet = true,
        shouldContinue = function()
            return Runner.shouldContinue(job) and part.Parent ~= nil and RoboChallenge.inChallenge()
        end,
    })
    Input.jump()
    task.wait(0.2)
end

-- Upgrades and materials -----------------------------------------------------------

function RoboChallenge.parseList(text)
    local list = {}
    for name in string.gmatch(text or "", "[^,\n]+") do
        name = string.lower(string.match(name, "^%s*(.-)%s*$") or "")
        if name ~= "" then
            table.insert(list, name)
        end
    end
    return list
end

-- Clicks the shown button for the first wanted name. Returns the name or nil.
local function pickFromScreen(names)
    local playerGui = Player.get():FindFirstChild("PlayerGui")
    if not playerGui or #names == 0 then
        return nil
    end
    local candidates = {}
    for _, object in ipairs(playerGui:GetDescendants()) do
        if object:IsA("GuiButton") and not pickedButtons[object] and Input.isShown(object) then
            local texts = {}
            if object:IsA("TextButton") then
                table.insert(texts, object.Text)
            end
            for _, child in ipairs(object:GetDescendants()) do
                if child:IsA("TextLabel") then
                    table.insert(texts, child.Text)
                end
            end
            table.insert(candidates, { button = object, text = string.lower(table.concat(texts, " ")) })
        end
    end
    for _, name in ipairs(names) do
        for _, candidate in ipairs(candidates) do
            if string.find(candidate.text, name, 1, true) then
                pickedButtons[candidate.button] = true
                Input.clickGui(candidate.button)
                return name
            end
        end
    end
    return nil
end

local function shopStep()
    if Config.get("rbc.upgradesenabled") then
        local picked = pickFromScreen(RoboChallenge.parseList(Config.get("rbc.upgrades")))
        if picked then
            Logger.info("Robo Bear Challenge: picked upgrade " .. picked)
        end
    end
    if Config.get("rbc.materialsenabled") then
        local picked = pickFromScreen(RoboChallenge.parseList(Config.get("rbc.materials")))
        if picked then
            Logger.info("Robo Bear Challenge: used material " .. picked)
        end
    end
end

-- Gear -------------------------------------------------------------------------------

RoboChallenge.Presets = { "None", "Red", "Blue", "White" }

-- The mask and collector for the challenge: the preset's own, else the general ones.
function RoboChallenge.gear()
    local preset = string.lower(tostring(Config.get("rbc.preset")))
    local mask = preset ~= "none" and Config.get("rbc." .. preset .. "mask") or "None"
    local tool = preset ~= "none" and Config.get("rbc." .. preset .. "tool") or ""
    return mask ~= "None" and mask or Config.get("rbc.mask"), tool ~= "" and tool or Config.get("rbc.tool")
end

local usualTool = nil

local function equipChallengeGear()
    local mask, tool = RoboChallenge.gear()
    if Config.get("rbc.usemask") and mask ~= "None" then
        Remotes.equip(mask, "Accessory")
    end
    if Config.get("rbc.usetool") and tool ~= "" then
        local stats = GameModules.stats()
        usualTool = stats and stats.EquippedCollector
        Remotes.equip(tool, "Collector")
    end
end

local function restoreGear()
    local mask = Config.get("convert.defaultMask")
    if Config.get("rbc.usemask") and mask and mask ~= "None" then
        Remotes.equip(mask, "Accessory")
    end
    if type(usualTool) == "string" then
        Remotes.equip(usualTool, "Collector")
    end
    usualTool = nil
end

-- Watches for the challenge starting and ending (gear, shop picks, logs).
local function watch()
    local now = RoboChallenge.inChallenge()
    if now and not inChallengeBefore then
        Logger.info("Robo Bear Challenge started" .. (roundText and (" (" .. roundText .. ")") or ""))
        equipChallengeGear()
    elseif not now and inChallengeBefore then
        Logger.info("Robo Bear Challenge ended")
        restoreGear()
        nextStartAttempt = os.clock() + math.max(Config.get("rbc.startinterval"), 1) * 60
    end
    inChallengeBefore = now
    if now then
        shopStep()
    end
end

-- Job ----------------------------------------------------------------------------------

local starting = false

local function startDue()
    return Config.get("rbc.autostart") == true and (starting or os.clock() >= nextStartAttempt)
end

-- Returns true when it was only interrupted and should be tried again soon.
local function attemptStart(job)
    local npcs = workspace:FindFirstChild("NPCs")
    local bear = npcs and npcs:FindFirstChild("Robo Bear")
    local platform = bear and (bear:FindFirstChild("Platform") or bear:FindFirstChildWhichIsA("BasePart", true))
    if not platform then
        Logger.warn("Robo Bear Challenge: Robo Bear not found")
        return false
    end
    Runner.setStatus("Starting Robo Bear Challenge")
    local arrived, why = Movement.to(platform.Position + Vector3.new(0, 3, 0), {
        tolerance = 6,
        label = "Robo Bear",
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not arrived then
        return why == "cancelled" -- a job that comes first took the character: soon again
    end
    task.wait(0.3)
    if not Input.pressActivateButton(2) then
        Logger.warn("Robo Bear Challenge: could not talk to Robo Bear")
        return false
    end
    task.wait(0.6)
    for _ = 1, 15 do
        if RoboChallenge.inChallenge() then
            return false
        end
        local button = Input.findButton(START_WORDS)
        if button then
            Input.clickGui(button)
        elseif Input.dialog() then
            Input.advanceDialog(1)
        end
        task.wait(0.5)
    end
    if not RoboChallenge.inChallenge() then
        Logger.warn("Robo Bear Challenge: did not start (no Robo Pass?). Trying again in "
            .. Config.get("rbc.startinterval") .. " min")
    end
    return false
end

-- One start attempt. The job stays ready while it runs (`starting`); the
-- next attempt is scheduled afterwards, whatever the outcome.
local function startChallenge(job)
    starting = true
    local ok, result = pcall(attemptStart, job)
    starting = false
    local soon = ok and result == true
    nextStartAttempt = os.clock() + (soon and 5 or math.max(Config.get("rbc.startinterval"), 1) * 60)
    if not ok then
        error(result, 0)
    end
end

local function fight(job, monster)
    local continue = function()
        return Runner.shouldContinue(job) and Monsters.alive(monster) and RoboChallenge.inChallenge()
    end
    Runner.setStatus("RBC: fighting " .. monster.Name)
    local angle = 0
    local started = os.clock()
    while continue() and os.clock() - started < 60 do
        local center = Monsters.position(monster)
        if not center then
            break
        end
        angle += math.pi / 3
        local target = center + Vector3.new(math.cos(angle) * FIGHT_RADIUS, 0, math.sin(angle) * FIGHT_RADIUS)
        if Movement.distanceTo(center) > 40 then
            local arrived, why = Movement.to(target, { tolerance = 6, shouldContinue = continue })
            if not arrived and why ~= "cancelled" then
                unreachable:Fail(monster) -- the next one first
                return
            end
        else
            FightItems.begin("Robo Party", 90)
            Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 2, shouldContinue = continue })
        end
        Input.jump()
        task.wait(0.2)
    end
    if not Monsters.alive(monster) then
        Logger.info("RBC: defeated " .. monster.Name)
    end
end

function RoboChallenge.run(job)
    if not RoboChallenge.inChallenge() then
        if startDue() then
            startChallenge(job)
        end
        return
    end
    local target = RoboChallenge.targets()[1]
    if target then
        fight(job, target)
        return
    end
    if Config.get("rbc.trackmobs") == true then
        local part, name = RoboChallenge.tracked()
        if part then
            follow(job, part, name)
            return
        end
    end
    -- No target alive: collect tokens in the field we are standing in.
    local field = Fields.at(Player.position())
    if field and Config.get("rbc.farmidle") then
        Runner.setStatus("RBC: collecting in " .. field)
        Autofarm.collectTargets(job, field, 40)
        task.wait(0.3)
    else
        Runner.setStatus("RBC: waiting for mobs" .. (roundText and (" (" .. roundText .. ")") or ""))
        task.wait(1)
    end
end

function RoboChallenge.status()
    if not Config.get("rbc.enabled") then
        return "Off"
    end
    if RoboChallenge.inChallenge() then
        return "In challenge" .. (roundText and (": " .. roundText) or "") .. " - " .. #RoboChallenge.targets() .. " target(s)"
    end
    if Config.get("rbc.autostart") then
        local wait = math.max(nextStartAttempt - os.clock(), 0)
        return wait > 0 and ("Next start attempt in " .. math.ceil(wait / 60) .. " min") or "Starting soon"
    end
    return "Waiting for a challenge (auto start is off)"
end

function RoboChallenge.init()
    Runner.register({
        Name = "Robo Bear Challenge",
        Priority = 95,
        TripPauseMax = 0, -- never handed over in the arena: leaving ends the challenge
        Ready = function()
            return Config.get("rbc.enabled") == true and (RoboChallenge.inChallenge() or startDue())
        end,
        Run = RoboChallenge.run,
    })
    TaskManager:Loop("rbc.watch", 1, function()
        if Runner.isPaused() then
            return -- Stop Everything
        end
        if Config.get("rbc.enabled") then
            watch()
        elseif inChallengeBefore then
            inChallengeBefore = false
        end
    end)
end

return RoboChallenge
