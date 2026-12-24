--[[
    Features/Quests/AutoQuest.lua
    Takes and turns in quests the way the game's own NPC dialogue does.

    The game keeps a state per quest giver (ReplicatedStorage.NPCs):
    "Start" (a quest can be taken), "Finish" (it can be turned in),
    "Ongoing", "Cooldown", "Unready". The NPC dialogue script
    (PlayerGui.Camera.Controllers.NPC) sends exactly one remote for a state
    and only for "Start" and "Finish":
        Repeat Quest   Start  -> GiveQuestFromPool     (the event's QuestPool)
                       Finish -> CompleteQuestFromPool  (the event's QuestPool)
        Single Quest   Start  -> GiveQuest              (the event's Quest)
                       Finish -> CompleteQuest          (the event's Quest)
    The pool name is NOT the bear's name (Brown Bear uses "Brown Bear 2"),
    and some givers have no pool at all (Spirit Bear's quests are single
    quests).

    Why this is careful: the server marks accounts that send pool-quest
    calls it did not expect (stat TriedToExploitPoolQuest) and the owner's
    account had it set; "Server error. Please rejoin." kicks followed a
    version of this feature that fired both remotes with the bear's name
    every few seconds. So ToT Hub now
      - asks the game's own NPCs module what the state is and sends nothing
        unless it is "Start" or "Finish",
      - stands on the giver's platform first (where the dialogue opens),
      - sends the game's own argument, once, then checks that the state
        really changed; if it did not, that giver rests for a growing time.

    Some givers want a chat before their first quest (Brown Bear, Polar Bear: the event is a
    "Dialogue"). It is opened with the Activate key and clicked to its end like a player does; the
    game tells the server by itself. Dialogues with answers to choose from are left to the player.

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
local Remotes = require("Game/Remotes")
local GameModules = require("Game/GameModules")
local Toys = require("Game/Toys")
local Input = require("Game/Input")

local AutoQuest = {}

-- Givers that stand behind a gate (the gate's own requirements must be met).
local GIVER_GATES = { ["Dapper Bear"] = "Dapper Shop" }
local gateNoted = {} -- npc -> true once the log said why it is left out

local PRIORITY = 83 -- between planters (80) and the wind shrine (85)
local ARRIVE_WITHIN = 14 -- studs from the giver's platform before a remote is sent
local SCAN_CACHE = 2 -- seconds a scan of the quest givers is reused
local SETTLE_WAIT = 6 -- most seconds to wait for the server's answer to a remote
local MIN_REST = 60 -- seconds a giver rests after a failed attempt (doubles)
local MAX_REST = 1800
local MIN_BETWEEN = 20 -- seconds between two remotes for the same giver
local TALK_SECONDS = 40 -- a chat is given up after this long
local IDLE_CHECK = 15 -- seconds between looks at the quest givers when nothing is due

local rest = {} -- npc -> { until = os.clock(), step = seconds }
local lastSent = {} -- npc -> os.clock()
local scanned = { at = -math.huge, list = {} }
local nextScan = 0
local busy = false

-- What the game would do for `npcName` right now: { npc, remote, argument,
-- text } or nil plus a reason. Mirrors the NPC dialogue script's updateMenu.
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
                return { npc = npcName, remote = "GiveQuest", argument = override.Quest, text = "take " .. override.Quest }
            elseif overridePhase == "Finish" then
                return { npc = npcName, remote = "CompleteQuest", argument = override.Quest, text = "turn in " .. override.Quest }
            end
        end
        if override.Type == "Dialogue" and not override.Options then
            return { npc = npcName, talk = true, text = "chat" }
        end
        return nil, "a dialogue is open for this giver" -- answers are not chosen
    end
    local okPhase, index, phase = pcall(NPCs.GetNextEventPhase, npcName, stats)
    local event = okPhase and type(index) == "number" and data.Events[index] or nil
    if type(event) ~= "table" then
        return nil, "no event"
    end
    if event.Type == "Dialogue" and phase == "Ongoing" and not event.Options then -- never had: once opened, the game moves on
        return { npc = npcName, talk = true, text = "chat" }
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
            return { npc = npcName, remote = "GiveQuestFromPool", argument = event.QuestPool, text = "take a quest from " .. event.QuestPool }
        end
        return { npc = npcName, remote = "CompleteQuestFromPool", argument = event.QuestPool, text = "turn in a quest from " .. event.QuestPool }
    end
    if event.Type == "Single Quest" and type(event.Quest) == "string" then
        if phase == "Start" then
            return { npc = npcName, remote = "GiveQuest", argument = event.Quest, text = "take " .. event.Quest }
        end
        return { npc = npcName, remote = "CompleteQuest", argument = event.Quest, text = "turn in " .. event.Quest }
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

-- Talks to the giver the character stands at, to the end. Returns true when the chat is over.
local function talk()
    if not Input.dialog() then
        local text = Input.activateText(3)
        if not text or not string.find(string.lower(text), "talk to", 1, true) then
            return false, "the game does not offer to talk"
        end
        Input.pressActivateButton(1)
        if not Util.waitFor(Input.dialog, 3, 0.1) then
            return false, "the chat did not open"
        end
    end
    local deadline = os.clock() + TALK_SECONDS
    while Input.dialog() and os.clock() < deadline do
        if Input.advanceDialog(1) == 0 then
            task.wait(0.2)
        end
    end
    return Input.dialog() == nil, "the chat did not end"
end

-- Goes to the giver, sends the game's remote once (or talks) and checks the result.
function AutoQuest.perform(action, job)
    local npcName = action.npc
    Runner.setStatus("Quest: " .. npcName)
    local target = action.platform.Position + Vector3.new(0, 3, 0)
    local okMove, reason = Movement.to(target, {
        tolerance = action.talk and 5 or 8, -- the game offers a chat within 10 studs
        label = npcName,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not okMove and reason == "cancelled" then
        return false -- a job that comes first took the character (a full bag): the giver is next again
    end
    if not okMove then
        local seconds = restGiver(npcName)
        Logger.warn(("[Quest FAIL] %s: could not get there (%s); resting %d s"):format(npcName, tostring(reason), seconds))
        return false
    end
    task.wait(0.4)
    local position = Player.position()
    if not position or (position - action.platform.Position).Magnitude > ARRIVE_WITHIN then
        local seconds = restGiver(npcName)
        Logger.warn(("[Quest FAIL] %s: not close enough to the giver; resting %d s"):format(npcName, seconds))
        return false
    end
    -- The state may have changed on the way; send only what is still due.
    local fresh = AutoQuest.actionFor(npcName)
    if not fresh or fresh.remote ~= action.remote or fresh.argument ~= action.argument then
        return false
    end
    if fresh.talk then
        local over, problem = talk()
        local after = Util.waitFor(function()
            local now = AutoQuest.actionFor(npcName)
            return not (now and now.talk)
        end, SETTLE_WAIT, 0.5)
        if over and after then
            rest[npcName] = nil
            Logger.success("[Quest OK] " .. npcName .. ": had the first chat")
            return true
        end
        Logger.warn(("[Quest FAIL] %s: %s; resting %d s"):format(npcName, over and "the chat changed nothing" or tostring(problem), restGiver(npcName)))
        return false
    end
    local since = os.clock() - (lastSent[npcName] or -math.huge)
    if since < MIN_BETWEEN then
        task.wait(MIN_BETWEEN - since)
    end
    lastSent[npcName] = os.clock()
    local okSend, err = Remotes.event(fresh.remote, fresh.argument)
    -- The new stats take a moment to arrive: look until the giver's state has moved on.
    local changed, sentAt = false, os.clock()
    while okSend and not changed and os.clock() - sentAt < SETTLE_WAIT do
        task.wait(0.5)
        local after = AutoQuest.actionFor(npcName)
        changed = not after or after.remote ~= fresh.remote or after.argument ~= fresh.argument
    end
    if changed then
        rest[npcName] = nil
        Logger.success(("[Quest OK] %s: %s"):format(npcName, fresh.text))
        return true
    end
    local seconds = restGiver(npcName)
    Logger.warn(("[Quest FAIL] %s: %s was sent but the state did not change (%s); resting %d s"):format(
        npcName, fresh.remote, tostring(err or "no reply"), seconds))
    return false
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
