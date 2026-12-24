--[[
    Game/Player.lua
    Local player helpers: character parts and Bee Swarm stats.

    Paths follow the recovered Atlas source:
      * LocalPlayer.CoreStats.Pollen / Capacity / Honey (IntValues)
      * LocalPlayer.SpawnPos.Value (CFrame of the player's hive spawn)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Pace = require("Core/Pace")

local Player = {}

function Player.get()
    return Services.Players.LocalPlayer
end

function Player.character()
    return Player.get().Character
end

function Player.root()
    local character = Player.character()
    return character and character:FindFirstChild("HumanoidRootPart")
end

function Player.humanoid()
    local character = Player.character()
    return character and character:FindFirstChildOfClass("Humanoid")
end

function Player.alive()
    local humanoid = Player.humanoid()
    return humanoid ~= nil and humanoid.Health > 0 and Player.root() ~= nil
end

-- Health as a share of full health (1 when there is no character).
function Player.healthShare()
    local humanoid = Player.humanoid()
    if not humanoid or humanoid.MaxHealth <= 0 then
        return 1
    end
    return humanoid.Health / humanoid.MaxHealth
end

-- Waits for a living character (after a reset/death). Returns the root part or nil.
function Player.waitForCharacter(timeout)
    local deadline = Pace.clock() + (timeout or 15)
    while Pace.clock() < deadline do
        if Player.alive() then
            return Player.root()
        end
        task.wait(0.25)
    end
    return nil
end

function Player.position()
    local root = Player.root()
    return root and root.Position
end

function Player.stat(name)
    local stats = Player.get():FindFirstChild("CoreStats")
    local value = stats and stats:FindFirstChild(name)
    return value and value.Value or 0
end

function Player.pollen()
    return Player.stat("Pollen")
end

function Player.capacity()
    return Player.stat("Capacity")
end

function Player.honey()
    return Player.stat("Honey")
end

-- Bag fill in percent (0-100). Same formula as Atlas's convert check.
function Player.pollenPercent()
    local capacity = Player.capacity()
    if capacity <= 0 then
        return 0
    end
    return Player.pollen() / capacity * 100
end

-- Position in front of the player's hive.
function Player.hivePosition()
    local spawnPos = Player.get():FindFirstChild("SpawnPos")
    if spawnPos and typeof(spawnPos.Value) == "CFrame" then
        return spawnPos.Value.Position
    end
    return nil
end

-- The equipped collector tool, if any.
function Player.tool()
    local character = Player.character()
    return character and character:FindFirstChildOfClass("Tool")
end

return Player
