--[[
    Features/Misc/FollowPlayer.lua
    Atlas "Follow Player" (Farming > Follow Player): follows another player
    in the server, walking or tweening as set in Settings > Movement
    (vars.movement). It stops following while that player is in a field
    on the blacklist, and Autofarm takes over again.

    Settings (follow.*): enabled, player (name), blacklist (set of fields),
    distance (studs to keep from the player).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local Runner = require("Features/Runner")
local Fields = require("Game/Fields")
local Movement = require("Game/Movement")
local Player = require("Game/Player")

local FollowPlayer = {}

local REFUSED_WAIT = 15 -- seconds before trying again after the game sent the character back

local statusText = "Off"
local blockedUntil = 0

-- Names of the other players in the server (Follow Player list).
function FollowPlayer.playerNames()
    local names = {}
    local me = Player.get()
    for _, other in ipairs(Services.Players:GetPlayers()) do
        if other ~= me then
            table.insert(names, other.Name)
        end
    end
    table.sort(names)
    return names
end

local function targetRoot()
    local name = Config.get("follow.player")
    if type(name) ~= "string" or name == "" then
        return nil
    end
    local target = Services.Players:FindFirstChild(name)
    local character = target and target.Character
    return character and character:FindFirstChild("HumanoidRootPart") or nil
end

local function blacklisted(position)
    local field = Fields.at(position)
    return field ~= nil and Config.isMember("follow.blacklist", field), field
end

function FollowPlayer.status()
    return statusText
end

local function ready()
    if not Config.get("follow.enabled") then
        statusText = "Off"
        return false
    end
    local root = targetRoot()
    if not root then
        statusText = "Waiting for " .. tostring(Config.get("follow.player") or "a player")
        return false
    end
    local skip, field = blacklisted(root.Position)
    if skip then
        statusText = ("%s is in %s (blacklisted)"):format(Config.get("follow.player"), field)
        return false
    end
    return os.clock() >= blockedUntil
end

function FollowPlayer.run(job)
    local name = Config.get("follow.player")
    Logger.info("Following " .. tostring(name))
    while Runner.shouldContinue(job) do
        local root = targetRoot()
        if not root then
            break
        end
        statusText = "Following " .. tostring(name)
        local keep = math.max(tonumber(Config.get("follow.distance")) or 8, 3)
        if Movement.distanceTo(root.Position) > keep then
            local ok, why = Movement.to(root.Position, {
                mode = Config.get("vars.movement"),
                tolerance = keep,
                timeout = 6,
                keepMoving = true,
                shouldContinue = function()
                    return Runner.shouldContinue(job)
                end,
            })
            if not ok and (why == "zone locked" or why == "sent back by the game") then
                statusText = ("%s is where the game does not let you in"):format(tostring(name))
                blockedUntil = os.clock() + REFUSED_WAIT
                return
            end
            task.wait() -- never loop without yielding
        else
            task.wait(0.25)
        end
    end
end

function FollowPlayer.init()
    Runner.register({
        Name = "Following player",
        Priority = 55,
        TripPauseMax = 0, -- the player followed moves on: only REFUSED_WAIT
        Ready = ready,
        Run = FollowPlayer.run,
    })
    TaskManager:Add("follow.leaving", Services.Players.PlayerRemoving:Connect(function(other)
        if Config.get("follow.enabled") and other.Name == Config.get("follow.player") then
            Logger.warn("Follow Player: " .. other.Name .. " left the server")
        end
    end))
end

return FollowPlayer
