--[[
    Features/Misc/AutoRejoin.lua
    Rejoins the game when Roblox shows a disconnect/kick error (Atlas
    "Auto Rejoin" toggle). Uses GuiService.ErrorMessageChanged.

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

local AutoRejoin = {}

-- Loads ToT Hub again in the server rejoined (executors that keep a script across a teleport).
local RELOAD = ('loadstring(game:HttpGet("%s"))()'):format(Info.Address)

local RETRIES = 5
local RETRY_SECONDS = 30
local rejoining = false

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

-- A teleport that works ends this script; one that fails is tried again, a chosen server only once: it is
-- full or gone, and the account stays where it is.
local function rejoin(wait, server)
    if rejoining then
        return
    end
    rejoining = true
    task.wait(wait)
    if Env.queueOnTeleport then
        pcall(Env.queueOnTeleport, "task.wait(8) " .. RELOAD)
    end
    for attempt = 1, server and 1 or RETRIES do
        teleport(server)
        task.wait(RETRY_SECONDS)
        Logger.warn(("Still here: rejoin attempt %d of %d did not take"):format(attempt, server and 1 or RETRIES))
    end
    rejoining = false
end

function AutoRejoin.now(server)
    task.spawn(rejoin, 1, server)
end

function AutoRejoin.init()
    Binder.toggle("misc.autorejoin", function()
        local connection = Services.GuiService.ErrorMessageChanged:Connect(function(message)
            if message and message ~= "" then
                Logger.warn("Disconnected - rejoining in 5 s")
                task.spawn(rejoin, 5)
            end
        end)
        TaskManager:Add("misc.autorejoin", connection)
        if not Remotes.connected() then
            Logger.warn("Disconnected - rejoining in 5 s")
            task.spawn(rejoin, 5) -- the connection was already lost before this was switched on
        end
    end, function()
        TaskManager:Cancel("misc.autorejoin")
    end, { automation = false })
end

return AutoRejoin
