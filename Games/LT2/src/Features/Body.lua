--[[
    Features/Body.lua
    Walk Speed and Jump Power (Player tab). The game may write its own value at any time (a new character, for one), so ours is
    written again every frame it differs; the game's last value is remembered and comes back when the switch goes off.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Body = {}
local connection = nil
local human, kept, written = nil, {}, {} -- property -> the game's value, and what we wrote

local function release(property)
    if kept[property] ~= nil and human and human.Parent then
        human[property] = kept[property]
    end
    kept[property], written[property] = nil, nil
end

local function hold(property, on, value)
    if not on then
        release(property)
        return
    end
    local now = human[property]
    if written[property] == nil or math.abs(now - written[property]) > 0.01 then
        kept[property] = now -- the game's: before the first write, or it wrote again
    end
    if now ~= value then
        human[property] = value
    end
    written[property] = value
end

local function step()
    local character = Players.LocalPlayer.Character
    local found = character and character:FindFirstChildOfClass("Humanoid")
    if found ~= human then
        human, kept, written = found, {}, {}
    end
    if not human then
        return
    end
    hold("WalkSpeed", Config.get("player.walk"), Config.get("player.walkspeed"))
    local jump, power = Config.get("player.jump"), Config.get("player.jumppower")
    hold("JumpPower", jump and human.UseJumpPower, power)
    hold("JumpHeight", jump and not human.UseJumpPower, power * power / (2 * Workspace.Gravity)) -- the same jump
end

function Body.start()
    connection = connection or RunService.Heartbeat:Connect(step)
end

function Body.stop()
    if connection then
        connection:Disconnect()
        connection = nil
    end
    release("WalkSpeed")
    release("JumpPower")
    release("JumpHeight")
end

return Body
