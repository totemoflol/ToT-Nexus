--[[
    Features/Quests/AutoQuest.lua
    Takes and turns in quests the way a player does: flies to the giver's platform, clicks the game's
    "Talk to ..." button and clicks through the text. It sends NO remotes: the game's own dialogue
    (PlayerGui.Camera.Controllers.NPC) does that when its text ends. Keep it that way (owner).

    The game keeps a state per quest giver (ReplicatedStorage.NPCs), which is only read here to know
    where a trip pays: "Start" (a quest can be taken), "Finish" (it can be turned in), "Ongoing",
    "Cooldown", "Unready". Some givers want a chat before their first quest (Brown Bear, Polar Bear: a
    "Dialogue" event). Dialogues with answers to choose from are left to the player.

    A version before 2026-12-16 fired the quest remotes with the bear's name every few seconds; the
    owner's account has the stat TriedToExploitPoolQuest set (whether that did it is not known).

    Farming what a quest asks for is Quest Farming
    (Features/Quests/QuestFarming.lua).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Services = require("Core/Services")
local Runner = require("Features/Runner")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local GameModules = require("Game/GameModules")
local Toys = require("Game/Toys")
local Input = require("Game/Input")

local AutoQuest = {}

-- Givers that stand behind a gate (the gate's own requirements must be met).
local GIVER_GATES = { ["Dapper Bear"] = "Dapper Shop" }
local gateNoted = {} -- npc -> true once the log said why it is left out

local PRIORITY = 83 -- between planters (80) and the wind shrine (85)
local ARRIVE_WITHIN = 10 -- studs from the giver's platform: the game offers a chat up to there
local SCAN_CACHE = 2 -- seconds a scan of the quest givers is reused
local SETTLE_WAIT = 6 -- most seconds until the giver's state has moved on after a chat
local MIN_REST = 60 -- seconds a giver rests after a failed attempt (doubles)
local MAX_REST = 1800
local SKIP_EVERY = 0.08 -- seconds between two clicks on the text (the game takes one per 0.05 s)
local MAX_CLICKS = 400 -- a chat is given up after this many
local IDLE_CHECK = 15 -- seconds between looks at the quest givers when nothing is due

local rest = {} -- npc -> { until = os.clock(), step = seconds }
local scanned = { at = -math.huge, list = {} }
local nextScan = 0
local busy = false

-- What talking to `npcName` would do right now: { npc, text } or nil plus a reason.
-- Mirrors the NPC dialogue script's updateMenu.
function AutoQuest.actionFor(npcName)
    local NPCs = GameModules.get("NPCs")
    local stats = GameModules.stats()
    if not NPCs or not stats then
        return nil, "game data unavailable"
    end
    local okData, data = pcall(NPCs.Get, npcName)
    if not okData or type(data) ~= "table" or type(data.Events) ~= "table" then
        return nil, "unknown quest giver"
    end
    -- An override event (seasonal quests) comes first, as in the dialogue.
    local okOverride, override, overridePhase = pcall(NPCs.ResolveOverrideEvent, npcName)
    if okOverride and type(override) == "table" then
        if override.Type == "Single Quest" and type(override.Quest) == "string" then
            if overridePhase == "Start" then
                return { npc = npcName, text = "take " .. override.Quest }
            elseif overridePhase == "Finish" then
                return { npc = npcName, text = "turn in " .. override.Quest }
            end
        end
        if override.Type == "Dialogue" and not override.Options then
            return { npc = npcName, text = "have the first chat" }
        end
        return nil, "a dialogue is open for this giver" -- answers are not chosen
    end
    local okPhase, index, phase = pcall(NPCs.GetNextEventPhase, npcName, stats)
    local event = okPhase and type(index) == "number" and data.Events[index] or nil
    if type(event) ~= "table" then
        return nil, "no event"
    end
    if event.Type == "Dialogue" and phase == "Ongoing" and not event.Options then -- never had: once opened, the game moves on
        return { npc = npcName, text = "have the first chat" }
    end
    if phase ~= "Start" and phase ~= "Finish" then
        return nil, tostring(phase)
    end
    if event.Type == "Repeat Quest" and type(event.QuestPool) == "string" then
        if phase == "Start" then
            -- Right after a first chat the phase is "Start" whatever the pool says.
            local quests = GameModules.get("Quests")
            local okPool, _, state = pcall(function()
                return quests:GetPoolState(event.QuestPool, stats)
            end)
            if okPool and state ~= "New" then
                return nil, tostring(state)
            end
            return { npc = npcName, text = "take a quest from " .. event.QuestPool }
        end
        return { npc = npcName, text = "turn in a quest from " .. event.QuestPool }
    end
    if event.Type == "Single Quest" and type(event.Quest) == "string" then
        if phase == "Start" then
            return { npc = npcName, text = "take " .. event.Quest }
        end
        return { npc = npcName, text = "turn in " .. event.Quest }
    end
    return nil, "not a quest event (" .. tostring(event.Type) .. ")"
end

local function platformOf(npcName)
    local folder = Services.Workspace:FindFirstChild("NPCs")
    local model = folder and folder:FindFirstChild(npcName)
    local platform = model and model:FindFirstChild("Platform")
    return platform and platform:IsA("BasePart") and platform or nil
end

-- Every selected giver that has something to do and is not resting.
function AutoQuest.scan(force)
    local now = os.clock()
    if not force and now - scanned.at < SCAN_CACHE then
        return scanned.list
    end
    local list = {}
    local position = Player.position()
    for _, npcName in ipairs(Util.setToList(Config.get("autoquest.npcs"))) do
        local entry = rest[npcName]
        local closed = GIVER_GATES[npcName] and Toys.gateReason(GIVER_GATES[npcName])
        if closed and not gateNoted[npcName] then
            gateNoted[npcName] = true
            Logger.info(("Auto Quest: leaving out %s (%s)"):format(npcName, closed))
        end
        if not closed and (not entry or now >= entry.untilTime) then
            local action = AutoQuest.actionFor(npcName)
            local platform = action and platformOf(npcName)
            if action and platform then
                action.platform = platform
                action.distance = position and (position - platform.Position).Magnitude or 0
                table.insert(list, action)
            end
        end
    end
    table.sort(list, function(a, b)
        return a.distance < b.distance
    end)
    scanned = { at = now, list = list }
    return list
end

local function restGiver(npcName)
    local entry = rest[npcName] or { step = MIN_REST / 2 }
    entry.step = math.min(entry.step * 2, MAX_REST)
    entry.untilTime = os.clock() + entry.step
    rest[npcName] = entry
    return entry.step
end

-- Opens the chat with the giver the character stands at and clicks through its text.
local function talk(npcName)
    Input.advanceDialog(MAX_CLICKS, SKIP_EVERY) -- one that is open already
    local offered = Util.waitFor(function()
        local text = Input.activateText(0.5)
        return text and string.find(string.lower(text), string.lower(npcName), 1, true)
    end, 3, 0.1)
    if not offered then
        return false, "the game shows no Talk button"
    end
    Input.clickActivateButton()
    if not Util.waitFor(Input.dialog, 2, 0.05) then
        Input.pressActivateButton(1)
        if not Util.waitFor(Input.dialog, 2, 0.05) then
            return false, "the chat did not open"
        end
    end
    Input.advanceDialog(MAX_CLICKS, SKIP_EVERY)
    return Input.dialog() == nil, "the chat did not end"
end

-- Flies to the giver, talks and checks that the giver's state has moved on.
function AutoQuest.perform(action, job)
    local npcName = action.npc
    local function failed(problem)
        Logger.warn(("[Quest FAIL] %s: %s; resting %d s"):format(npcName, problem, restGiver(npcName)))
        return false
    end
    Runner.setStatus("Quest: " .. npcName)
    local okMove, reason = Movement.to(action.platform.Position + Vector3.new(0, 3, 0), {
        mode = "Tween",
        tolerance = 5,
        label = npcName,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not okMove and reason == "cancelled" then
        return false -- a job that comes first took the character (a full bag): the giver is next again
    end
    if not okMove then
        return failed(("could not get there (%s)"):format(tostring(reason)))
    end
    task.wait(0.3)
    local position = Player.position()
    if not position or (position - action.platform.Position).Magnitude > ARRIVE_WITHIN then
        return failed("not close enough to the giver")
    end
    local fresh = AutoQuest.actionFor(npcName) -- it may have changed on the way
    if not fresh then
        return false
    end
    local over, problem = talk(npcName)
    if not over then
        return failed(problem)
    end
    -- The new stats take a moment to arrive.
    local changed = Util.waitFor(function()
        if Input.dialog() then -- some texts hide the box for a while
            Input.advanceDialog(MAX_CLICKS, SKIP_EVERY)
        end
        local after = AutoQuest.actionFor(npcName)
        return not after or after.text ~= fresh.text
    end, SETTLE_WAIT, 0.3)
    if not changed then
        return failed("the chat changed nothing (" .. fresh.text .. ")")
    end
    rest[npcName] = nil
    Logger.success(("[Quest OK] %s: %s"):format(npcName, fresh.text))
    return true
end

function AutoQuest.run(job)
    if busy then
        return
    end
    busy = true
    local ok, err = pcall(function()
        local list = AutoQuest.scan(true)
        local action = list[1]
        if not action then
            nextScan = os.clock() + IDLE_CHECK
            return
        end
        AutoQuest.perform(action, job)
        scanned.at = -math.huge -- look again after an action
    end)
    busy = false
    if not ok then
        Logger.warn("Auto Quest: " .. tostring(err))
        nextScan = os.clock() + 30
    end
end

function AutoQuest.ready()
    local now = os.clock()
    if Config.get("autoquest.enabled") ~= true then
        return false
    end
    if now < nextScan then
        return false
    end
    if #AutoQuest.scan() > 0 then
        return true
    end
    nextScan = now + IDLE_CHECK
    return false
end

function AutoQuest.init()
    Runner.register({
        Name = "Quests",
        Priority = PRIORITY,
        TripPauseMax = 0, -- each giver rests by itself (restGiver)
        Ready = AutoQuest.ready,
        Run = AutoQuest.run,
    })
end

return AutoQuest
