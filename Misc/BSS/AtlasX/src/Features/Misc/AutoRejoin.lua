--[[
    Features/Misc/AutoRejoin.lua
    Rejoins the game when Roblox shows a disconnect/kick error (Atlas
    "Auto Rejoin" toggle). Uses GuiService.ErrorMessageChanged.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Env = require("Core/Env")
local Remotes = require("Game/Remotes")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")

local AutoRejoin = {}

-- Loads Atlas X again in the server rejoined (executors that keep a script across a teleport).
local RELOAD = 'loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Misc/BSS/AtlasX/dist/AtlasX.lua"))()'

local RETRIES = 5
local rejoining = false

local function rejoin()
    if rejoining then
        return
    end
    rejoining = true
    Logger.warn("Disconnected - rejoining in 5 s")
    task.wait(5)
    if Env.queueOnTeleport then
        pcall(Env.queueOnTeleport, "task.wait(8) " .. RELOAD)
    end
    -- a teleport that works ends this script; one that fails is tried again
    for attempt = 1, RETRIES do
        local ok, err = pcall(function()
            Services.TeleportService:Teleport(game.PlaceId, Services.Players.LocalPlayer)
        end)
        if not ok then
            Logger.error("Rejoin failed: " .. tostring(err))
        end
        task.wait(30)
        Logger.warn(("Still here: rejoin attempt %d of %d did not take"):format(attempt, RETRIES))
    end
    rejoining = false
end

function AutoRejoin.init()
    Binder.toggle("misc.autorejoin", function()
        local connection = Services.GuiService.ErrorMessageChanged:Connect(function(message)
            if message and message ~= "" then
                task.spawn(rejoin)
            end
        end)
        TaskManager:Add("misc.autorejoin", connection)
        if not Remotes.connected() then
            task.spawn(rejoin) -- the connection was already lost before this was switched on
        end
    end, function()
        TaskManager:Cancel("misc.autorejoin")
    end, { automation = false })
end

return AutoRejoin
