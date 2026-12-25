--[[
    Features/Misc/SessionLog.lua
    Records what ToT Hub was doing, so a kick ("Server Error, please
    rejoin") or a crash leaves evidence instead of a mystery.

    Every RECORD_INTERVAL seconds, and at once when the game shows a
    disconnect / error message (GuiService.ErrorMessageChanged) or the
    connection to the server drops, it writes
        AtlasX/session-<player>.json
    with the time, the current job, the field, every setting that is on,
    the last remote calls ToT Hub made, its last log lines and the last
    errors / warnings the game printed. A clean unload marks the file
    "clean". On the next start, a file that is not clean means the last
    session ended abruptly: a summary is copied to
        AtlasX/last-kick-<player>.txt
    and written to the console. Nothing is sent anywhere.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Util = require("Core/Util")
local Logger = require("Core/Logger")
local FileSystem = require("Core/FileSystem")
local TaskManager = require("Core/TaskManager")
local Services = require("Core/Services")
local Runner = require("Features/Runner")
local Remotes = require("Game/Remotes")
local Effects = require("Game/Effects")
local Stats = require("Features/Home/Stats")
local PreciseLog = require("Game/PreciseLog")
local Player = require("Game/Player")

local SessionLog = {}

local RECORD_INTERVAL = 15 -- a kick is written the moment the game shows it; this is for crashes
local GAME_LOG_MAX = 25
local MAX_FLAGS = 90

local gameLog = {} -- the last errors / warnings the game printed
local serverMessages = {} -- the last messages the server sent through ServerMessage / ReceiveAlert / ClientPrint
local MESSAGES_MAX = 15

-- Client stalls: a frame that took longer than STALL_GAP s. A frozen client is one explanation for a
-- server-side kick, so the record keeps the worst gaps of the last minutes.
local STALL_GAP = 0.5
local STALL_KEEP = 30
local stalls = {} -- { at = os.time(), gap = seconds }
local worstGap, worstGapAt = 0, 0 -- worst frame of the last WORST_WINDOW seconds
local WORST_WINDOW = 60
local lastFrame = nil
local kickMessage = nil
local kickCode = nil
local frozen = false -- set when the game shows a kick: the record is kept as it was
local sessionStart = os.time()
local GameModules = require("Game/GameModules")

local function path()
    return Info.Folder .. "/session-" .. Player.get().Name .. ".json"
end

local function kickPath()
    return Info.Folder .. "/last-kick-" .. Player.get().Name .. ".txt"
end

-- Every boolean setting that is on, as "category.key" (window settings left out).
local function activeFlags()
    local list = {}
    for category, values in pairs(Config.snapshot()) do
        if type(values) == "table" and category ~= "ui" and category ~= "webhook" then
            for key, value in pairs(values) do
                if value == true then
                    table.insert(list, category .. "." .. key)
                end
            end
        end
    end
    table.sort(list)
    while #list > MAX_FLAGS do
        table.remove(list)
    end
    return list
end

local function position()
    local root = Player.root()
    if not root then
        return nil
    end
    local p = root.Position
    return ("%.0f, %.0f, %.0f"):format(p.X, p.Y, p.Z)
end

-- Facts about the server that explain a kick that is not ToT Hub's doing: the
-- game version (a game update restarts servers), how old the server is, the
-- player count, the ping, and the game's own shutdown countdown (it creates
-- "ShutdownGUI" in PlayerGui when the server is closing).
local function serverFacts()
    local facts = { jobId = game.JobId, players = #Services.Players:GetPlayers() }
    pcall(function()
        facts.version = workspace.ServerVersion.Value
    end)
    pcall(function()
        facts.age = math.floor(workspace:GetServerTimeNow() - workspace.ServerStartTime.Value)
    end)
    pcall(function()
        facts.ping = math.floor(Services.Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
    end)
    pcall(function()
        local gui = Player.get().PlayerGui:FindFirstChild("ShutdownGUI")
        if gui then
            local label = gui:FindFirstChild("TimerLabel", true)
            facts.shutdown = label and label.Text or "ShutdownGUI is showing"
        end
    end)
    return facts
end

-- Account marks the game keeps on the player that bear on a kick (stats
-- whose name says exploit / cheat, e.g. TriedToExploitPoolQuest).
local function accountMarks()
    local marks = {}
    local ok = pcall(function()
        local stats = GameModules.stats()
        for key, value in pairs(stats or {}) do
            local name = tostring(key):lower()
            if value and (name:find("exploit", 1, true) or name:find("cheat", 1, true)) then
                table.insert(marks, tostring(key) .. "=" .. tostring(value))
            end
        end
    end)
    table.sort(marks)
    return ok and marks or nil
end

local function perfFacts()
    local facts = { worstGap60 = math.floor((os.clock() - worstGapAt <= WORST_WINDOW and worstGap or 0) * 1000) / 1000 }
    local recent = {}
    for index = #stalls, 1, -1 do
        local entry = stalls[index]
        table.insert(recent, ("%s %.2fs"):format(os.date("%H:%M:%S", entry.at), entry.gap))
        if #recent >= 10 then
            break
        end
    end
    facts.stalls = recent
    facts.stallCount = #stalls
    pcall(function()
        facts.memoryMb = math.floor(Services.Stats:GetTotalMemoryUsageMb())
    end)
    pcall(function()
        facts.luaMb = math.floor(collectgarbage("count") / 1024)
    end)
    return facts
end

local function write(clean, message)
    if not FileSystem.available() or frozen then
        return -- after a kick nothing is written: the file keeps what was true when it happened
    end
    local record = {
        clean = clean,
        time = os.time(),
        startedAt = sessionStart,
        version = Info.Version,
        placeId = game.PlaceId,
        status = Runner.status(),
        field = Config.get("autofarm.field1"),
        position = position(),
        message = message,
        code = kickCode,
        account = accountMarks(),
        perf = perfFacts(),
        precise = { hook = Effects.active(), visits = Stats.get("precisevisits"), chases = PreciseLog.summary() },
        serverMessages = serverMessages,
        server = serverFacts(),
        settings = activeFlags(),
        remotes = Remotes.recent(),
        log = Logger.recent(25),
        game = gameLog,
    }
    local json = Util.jsonEncode(record)
    if json then
        FileSystem.write(path(), json, false)
    end
end

-- Writes the record now: what is about to happen may end this script (Auto Rejoin).
function SessionLog.save()
    write(false, kickMessage)
end

-- Report on the previous session if it did not end cleanly.
local function reportPrevious()
    local ok, content = FileSystem.read(path())
    local previous = ok and Util.jsonDecode(content) or nil
    if type(previous) ~= "table" or previous.clean ~= false then
        return
    end
    local lines = {
        ("Last session ended without unloading (kick, crash or closed game)."),
        ("Last record: %s, up %d s"):format(os.date("%Y-%m-%d %H:%M:%S", tonumber(previous.time) or 0), (tonumber(previous.time) or 0) - (tonumber(previous.startedAt) or 0)),
        "Message shown by the game: " .. tostring(previous.message) .. (previous.code and (" (" .. tostring(previous.code) .. ")") or ""),
        "Account marks: " .. table.concat(type(previous.account) == "table" and previous.account or {}, ", "),
        (function()
            local server = type(previous.server) == "table" and previous.server or {}
            local now = serverFacts()
            return ("Server then: version %s, age %s s, %s players, ping %s ms, shutdown notice: %s | game version now: %s"):format(
                tostring(server.version), tostring(server.age), tostring(server.players), tostring(server.ping),
                tostring(server.shutdown), tostring(now.version))
        end)(),
        "Status: " .. tostring(previous.status) .. " | field: " .. tostring(previous.field) .. " | at: " .. tostring(previous.position),
        "Settings on: " .. table.concat(type(previous.settings) == "table" and previous.settings or {}, ", "),
        "Last remote calls:",
    }
    for _, line in ipairs(type(previous.remotes) == "table" and previous.remotes or {}) do
        table.insert(lines, "  " .. tostring(line))
    end
    table.insert(lines, "Last log lines:")
    for _, line in ipairs(type(previous.log) == "table" and previous.log or {}) do
        table.insert(lines, "  " .. tostring(line))
    end
    if type(previous.perf) == "table" then
        table.insert(lines, ("Client: worst frame in the last minute %s s, %s stalls over %.1f s recorded, memory %s MB, Lua %s MB"):format(
            tostring(previous.perf.worstGap60), tostring(previous.perf.stallCount), STALL_GAP, tostring(previous.perf.memoryMb), tostring(previous.perf.luaMb)))
        for _, line in ipairs(type(previous.perf.stalls) == "table" and previous.perf.stalls or {}) do
            table.insert(lines, "  stall " .. tostring(line))
        end
    end
    if type(previous.precise) == "table" then
        table.insert(lines, ("Precise: effect hook %s, %s targets walked to this session"):format(
            previous.precise.hook and "ON" or "off", tostring(previous.precise.visits)))
    end
    local chases = type(previous.precise) == "table" and previous.precise.chases
    if type(chases) == "table" then
        table.insert(lines, ("Precise chases: %s, fastest implied %s studs/s, fastest run %s studs/s, %s above the game's speed"):format(
            tostring(chases.chases), tostring(chases.fastestImplied), tostring(chases.fastestVelocity), tostring(chases.aboveGame)))
        for _, line in ipairs(type(chases.last) == "table" and chases.last or {}) do
            table.insert(lines, "  " .. tostring(line))
        end
    end
    table.insert(lines, "Messages the server sent:")
    for _, line in ipairs(type(previous.serverMessages) == "table" and previous.serverMessages or {}) do
        table.insert(lines, "  " .. tostring(line))
    end
    table.insert(lines, "Last game errors / warnings:")
    for _, line in ipairs(type(previous.game) == "table" and previous.game or {}) do
        table.insert(lines, "  " .. tostring(line))
    end
    FileSystem.write(kickPath(), table.concat(lines, "\n"), false)
    Logger.warn(("The last session ended abruptly (%s). Details: %s"):format(tostring(previous.message or "no message seen"), kickPath()))
end

function SessionLog.init()
    if not FileSystem.available() then
        return
    end
    reportPrevious()
    task.defer(write, false, nil) -- the first record reads game stats; not on the loading thread

    pcall(function()
        TaskManager:Add("sessionlog.messages", Services.LogService.MessageOut:Connect(function(text, kind)
            if kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning then
                table.insert(gameLog, os.date("%H:%M:%S") .. " " .. tostring(text):sub(1, 160))
                if #gameLog > GAME_LOG_MAX then
                    table.remove(gameLog, 1)
                end
            end
        end))
    end)

    -- Frame times (one Heartbeat connection, a subtraction per frame).
    pcall(function()
        TaskManager:Add("sessionlog.frames", Services.RunService.Heartbeat:Connect(function()
            local now = os.clock()
            if lastFrame then
                local gap = now - lastFrame
                if gap > worstGap or now - worstGapAt > WORST_WINDOW then
                    worstGap, worstGapAt = gap, now
                end
                if gap >= STALL_GAP then
                    table.insert(stalls, { at = os.time(), gap = gap })
                    if #stalls > STALL_KEEP then
                        table.remove(stalls, 1)
                    end
                end
            end
            lastFrame = now
        end))
    end)

    -- Server messages: anything the server tells the client right before a kick.
    pcall(function()
        local events = Services.ReplicatedStorage:FindFirstChild("Events")
        for _, name in ipairs({ "ServerMessage", "ReceiveAlert", "ClientPrint" }) do
            local remote = events and events:FindFirstChild(name)
            if remote and remote:IsA("RemoteEvent") then
                TaskManager:Add("sessionlog.msg." .. name, remote.OnClientEvent:Connect(function(...)
                    local parts = {}
                    for index = 1, math.min(select("#", ...), 3) do
                        local value = select(index, ...)
                        table.insert(parts, type(value) == "table" and "{table}" or tostring(value):sub(1, 140))
                    end
                    table.insert(serverMessages, ("%s %s: %s"):format(os.date("%H:%M:%S"), name, table.concat(parts, " | ")))
                    if #serverMessages > MESSAGES_MAX then
                        table.remove(serverMessages, 1)
                    end
                end))
            end
        end
    end)

    -- The disconnect / kick prompt: record it the moment it appears.
    pcall(function()
        TaskManager:Add("sessionlog.error", Services.GuiService.ErrorMessageChanged:Connect(function()
            local message = Services.GuiService:GetErrorMessage()
            if message and message ~= "" then
                kickMessage = message
                pcall(function()
                    kickCode = tostring(Services.GuiService:GetErrorCode())
                end)
                write(false, message)
                -- "Reconnecting" can pass; anything else is the end of the session.
                if not message:lower():find("reconnect", 1, true) then
                    frozen = true
                end
            end
        end))
    end)
    pcall(function()
        TaskManager:Add("sessionlog.network", Services.NetworkClient.ChildRemoved:Connect(function()
            write(false, kickMessage or "connection to the server was closed")
        end))
    end)

    TaskManager:Loop("sessionlog", RECORD_INTERVAL, function()
        write(false, kickMessage)
    end)
    -- A normal unload (Reload, or the script turned off) marks the file clean.
    TaskManager:Add("sessionlog.exit", function()
        write(true, nil)
    end)
end

return SessionLog
