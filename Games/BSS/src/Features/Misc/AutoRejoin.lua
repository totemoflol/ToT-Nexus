--[[
    Features/Misc/AutoRejoin.lua
    Joins the game again when Roblox shows a disconnect or kick error (Atlas "Auto Rejoin" toggle). Uses
    GuiService.ErrorMessageChanged.

    A teleport ends this script, also when the new server is never reached, and then nobody is left to try
    again. With the device's network away for a minute it went out 5 s after the disconnect, and a night of
    farming ended there (2026-12-25). So it first waits for the network, however long that takes. What is
    queued for the other side tries its download more than once for the same reason.

    How long it goes on when the teleport does not take: a connection that broke, or a server that went
    away, for as long as it takes; anything else (the server said no) five times. Not at all when the
    account joined from another device: that is where the player is, and two devices with this switch on
    would throw each other out for ever.

        AutoRejoin.now(server)    joins again at once: that server (a JobId), or any when nil
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Info = require("Configuration/Info")
local Services = require("Core/Services")
local Env = require("Core/Env")
local Remotes = require("Game/Remotes")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local SessionLog = require("Features/Misc/SessionLog")

local AutoRejoin = {}

-- Loads ToT Hub again in the server rejoined (executors that keep a script across a teleport).
local RELOAD = ([[
task.wait(8)
for _ = 1, 60 do
    local ok, source = pcall(function()
        return game:HttpGet("%s")
    end)
    local run = ok and loadstring(source)
    if run then
        return run()
    end
    task.wait(10)
end
]]):format(Info.Address)

local PROBE = "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/" .. Info.VersionFile -- a small file: is there a network?
local PROBE_SECONDS = 15

local RETRIES = 5
local RETRY_SECONDS = 30
local RETRY_MAX = 300 -- longer and longer after the first five

-- Enum.ConnectionError names: nobody threw the player out.
local LOST = {
    DisconnectErrors = true, DisconnectReceivePacketError = true, DisconnectReceivePacketStreamError = true, DisconnectSendPacketError = true,
    DisconnectTimeout = true, DisconnectOnRemoteSysStats = true, DisconnectConnectionLost = true, DisconnectNoResponse = true,
    DisconnectRaknetErrors = true, DisconnectClientFailure = true, DisconnectIdle = true, DisconnectRejoin = true,
    DisconnectDevMaintenance = true, DisconnectRobloxMaintenance = true, ServerShutdown = true, ServerOutOfMemory = true, ServerEmpty = true,
    ReplicatorTimeout = true, NetworkInternal = true, NetworkSend = true, NetworkTimeout = true,
}
local ELSEWHERE = { DisconnectEvicted = true, DisconnectDuplicatePlayer = true, DisconnectDuplicateTicket = true }

local TASK = "misc.rejoin" -- the thread that joins again, while there is one

local function errorName()
    local ok, code = pcall(function()
        return Services.GuiService:GetErrorCode().Name
    end)
    return ok and code or "Unknown"
end

local function teleport(server)
    local player = Services.Players.LocalPlayer
    local ok, problem = pcall(function()
        if server then
            Services.TeleportService:TeleportToPlaceInstance(game.PlaceId, server, player)
        else
            Services.TeleportService:Teleport(game.PlaceId, player)
        end
    end)
    if not ok then
        Logger.error("Rejoin failed: " .. tostring(problem))
    end
end

local function connected()
    return Remotes.connected() and errorName() == "OK"
end

-- Any answer will do, also "too many requests".
local function online()
    local ok, answer = Env.httpGet(PROBE)
    if ok then
        return answer ~= ""
    end
    return string.find(tostring(answer), "HTTP %d%d%d") ~= nil
end

local function waitForNetwork()
    local waited = false
    while not online() do
        if not waited then
            waited = true
            Logger.warn("No network: joining again when it is back")
        end
        task.wait(PROBE_SECONDS)
    end
    if waited then
        Logger.info("The network is back")
    end
end

-- A teleport that works ends this script; one that fails is tried again, a chosen server only once: it is
-- full or gone, and the account stays where it is. lost: the connection broke (see above).
local function rejoin(wait, server, lost)
    task.wait(wait)
    waitForNetwork()
    if lost and connected() then
        Logger.info("The connection is back")
        return
    end
    if Env.queueOnTeleport then
        pcall(Env.queueOnTeleport, RELOAD)
    end
    local attempt, tries = 0, server and 1 or RETRIES
    while attempt < tries or lost do
        attempt += 1
        Logger.info(("Joining again, try %d"):format(attempt))
        SessionLog.save() -- the last this script can write
        teleport(server)
        task.wait(attempt <= RETRIES and RETRY_SECONDS or math.min(RETRY_SECONDS * 2 ^ (attempt - RETRIES), RETRY_MAX))
        if lost and connected() then
            Logger.info("The connection is back")
            return
        end
        Logger.warn(("Still here: rejoin attempt %d did not take"):format(attempt))
        waitForNetwork()
    end
end

local function start(...)
    if not TaskManager:Has(TASK) then
        TaskManager:Spawn(TASK, rejoin, ...)
    end
end

function AutoRejoin.now(server)
    start(1, server)
end

local function onDisconnect()
    local code = errorName()
    if ELSEWHERE[code] then
        Logger.warn("This account joined from another device: not joining again here")
        return
    end
    Logger.warn("Disconnected (" .. code .. "): joining again")
    start(5, nil, LOST[code] == true)
end

function AutoRejoin.init()
    Binder.toggle("misc.autorejoin", function()
        local connection = Services.GuiService.ErrorMessageChanged:Connect(function(message)
            if message and message ~= "" and not TaskManager:Has(TASK) then
                onDisconnect()
            end
        end)
        TaskManager:Add("misc.autorejoin", connection)
        if not Remotes.connected() then
            onDisconnect() -- the connection was already lost before this was switched on
        end
    end, function()
        TaskManager:Cancel("misc.autorejoin")
        TaskManager:Cancel(TASK)
    end, { automation = false })
end

return AutoRejoin
