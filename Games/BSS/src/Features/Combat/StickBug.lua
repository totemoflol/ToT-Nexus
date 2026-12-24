--[[
    Features/Combat/StickBug.lua
    Combat > Stick Bug Challenge.

    The challenge: ten minutes, the Stick Bug hops from field to field, damage is score. The
    game slides ScreenGui.ChallengeInfo.SBChallengeInfo in while it runs; TargetValue reads
    "Lvl 3 at Rose Field".

      Starting   only the FREE entry (one every 36 hours, stats.SystemTimes.StickBugFreeEntry),
                 asked for at Stick Bug's platform with the same call as its dialog. The paid
                 entry (50 tickets) is never used. The game first wants the player to have met
                 Stick Bug (flag "StickBugTranslated"); a challenge somebody else started is
                 joined as well.
      Fighting   on an invisible platform 20 studs above the bug's field: it swings at 15 studs.
      Loot       with Collect Loot, tokens are picked up while the bug is in no hurry: when it
                 has left the field, before following it.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Backoff = require("Core/Backoff")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Pace = require("Core/Pace")
local Runner = require("Features/Runner")
local Trip = require("Features/Trip")
local FightItems = require("Features/Combat/FightItems")
local Autofarm = require("Features/Farming/Autofarm")
local FarmState = require("Features/Farming/FarmState")
local Fields = require("Game/Fields")
local GameModules = require("Game/GameModules")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local StickBug = {}

local FREE_EVERY = 129600 -- seconds
local HEIGHT = 20
local SIZE = Vector3.new(200, 1, 200)
local PLATFORM = "stickbugplatform"
local LOOT_SECONDS = 8
local trips = Backoff.new(60, 1800)
local starting = false
local lastField = nil

local function info()
    local gui = Player.get():FindFirstChild("PlayerGui")
    local screen = gui and gui:FindFirstChild("ScreenGui")
    local box = screen and screen:FindFirstChild("ChallengeInfo")
    local frame = box and box:FindFirstChild("SBChallengeInfo")
    -- until the first challenge it stands "visible" outside the screen (x scale 1), with sample text
    return frame and frame.Visible and frame.Position.X.Scale < 1 and frame or nil
end

function StickBug.running()
    return info() ~= nil
end

-- The field the bug is in, from "Lvl 3 at Rose Field" (nil between two fields).
function StickBug.field()
    local frame = info()
    local label = frame and frame:FindFirstChild("TargetValue", true)
    local name = label and tostring(label.Text):match(" at (.+)$")
    return name and Fields.zone(name) and name or nil
end

-- Seconds until the free entry, or nil and why there is none.
function StickBug.freeIn()
    local stats = GameModules.stats()
    if not stats then
        return nil, "your stats cannot be read"
    elseif type(stats.Flags) ~= "table" or not (stats.Flags.StickBugTranslated or table.find(stats.Flags, "StickBugTranslated")) then
        return nil, "talk to Stick Bug yourself first (the game asks for it once)"
    end
    local last = type(stats.SystemTimes) == "table" and tonumber(stats.SystemTimes.StickBugFreeEntry) or 0
    return math.max(last + FREE_EVERY - workspace:GetServerTimeNow(), 0)
end

local function ready()
    if Config.get("stickbug.enabled") ~= true then
        return false
    elseif starting or StickBug.running() then
        return true
    end
    return not trips:Waiting("start") and StickBug.freeIn() == 0
end

local function start(job)
    local npcs = workspace:FindFirstChild("NPCs")
    local bug = npcs and npcs:FindFirstChild("Stick Bug")
    local platform = bug and bug:FindFirstChild("Platform")
    local arrived, why
    if platform then
        arrived, why = Trip.go(job, platform.Position + Vector3.new(0, 3, 0), "Stick Bug")
    else
        why = "it is not in this server"
    end
    if arrived then
        Remotes.event("SelectNPCOption", "StartFreeStickBugEvent")
        local deadline = Pace.clock() + 8
        while not StickBug.running() and Pace.clock() < deadline do
            task.wait(0.25)
        end
        if StickBug.running() then
            Logger.success("Stick Bug: the challenge is on")
            return
        end
        why = "it did not start"
    end
    if why ~= "cancelled" then
        Logger.warn(("Stick Bug: %s; next try in %d s"):format(tostring(why), trips:Fail("start")))
    end
end

local function loot(job, field)
    local stop = os.clock() + LOOT_SECONDS
    Runner.setStatus("Stick Bug: collecting loot in " .. field)
    while os.clock() < stop and Runner.shouldContinue(job) and Fields.contains(field, Player.position(), 20) do
        if not Autofarm.collectTargets(job, field, 60, nil, stop) then
            break
        end
        task.wait(0.2)
    end
end

local function fight(job)
    local field = StickBug.field()
    if lastField and lastField ~= field and Config.get("stickbug.loot") == true
        and #Monsters.near(Player.position(), 60) == 0 then
        loot(job, lastField)
    end
    lastField = field or lastField
    if not field then
        Runner.setStatus("Stick Bug: waiting for the next field")
        task.wait(0.5)
        return
    end
    local function continue()
        return Runner.shouldContinue(job) and StickBug.field() == field
    end
    local center = Fields.center(field)
    local platform = Instance.new("Part")
    platform.Name = "AtlasXPlatform"
    platform.Anchored = true
    platform.Transparency = 1
    platform.Size = SIZE
    platform.Position = center + Vector3.new(0, HEIGHT, 0)
    platform.Parent = workspace
    TaskManager:Add(PLATFORM, platform) -- destroyed on cancel and on unload
    local spot = platform.Position + Vector3.new(0, 3.5, 0)
    Runner.setStatus("Stick Bug: fighting in " .. field)
    while continue() do
        local bug = Monsters.find("Stick Bug")[1]
        local at = bug and Monsters.position(bug) or center
        local stand = Vector3.new(at.X, spot.Y, at.Z)
        local here = Player.position()
        if here and (here - stand).Magnitude > 14 then
            local arrived, why = Movement.to(stand, { mode = "Tween", tolerance = 3, label = "Stick Bug", quiet = true, shouldContinue = continue })
            if not arrived and why ~= "cancelled" then
                Logger.warnEvery(60, "Stick Bug: could not get above " .. field .. " (" .. tostring(why) .. ")")
                task.wait(3)
            end
        end
        FightItems.begin("Stick Bug", 600)
        task.wait(0.3)
    end
end

local function run(job)
    if not StickBug.running() then
        starting = true
        local ok, err = pcall(start, job)
        starting = false
        if not ok then
            error(err, 0)
        end
        return
    end
    FarmState.setNoConvert("stickbug", true) -- ten minutes are too short for trips to the hive
    local ok, err = pcall(function()
        while Runner.shouldContinue(job) and StickBug.running() do
            fight(job)
            TaskManager:Cancel(PLATFORM)
        end
    end)
    TaskManager:Cancel(PLATFORM)
    FarmState.setNoConvert("stickbug", false)
    FightItems.finish()
    if not StickBug.running() then
        lastField = nil
        Logger.info("Stick Bug: the challenge is over")
    end
    if not ok then
        error(err, 0)
    end
end

function StickBug.status()
    if Config.get("stickbug.enabled") ~= true then
        return "Off"
    elseif StickBug.running() then
        return "Running: " .. (StickBug.field() or "between two fields")
    end
    local left, why = StickBug.freeIn()
    if not left then
        return "Waiting: " .. why
    end
    return left > 0 and ("Free entry in %dh %02dm"):format(left // 3600, left % 3600 // 60) or "Free entry ready"
end

function StickBug.init()
    Runner.register({
        Name = "Stick Bug",
        Priority = 96, -- ten minutes, then a day and a half of waiting
        TripPauseMax = 0, -- waits by itself
        Ready = ready,
        Run = run,
    })
end

return StickBug
