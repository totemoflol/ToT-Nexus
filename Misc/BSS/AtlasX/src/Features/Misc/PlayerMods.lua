--[[
    Features/Misc/PlayerMods.lua
    Walk speed and jump power overrides (Atlas vars.walkspeed). The values
    are re-applied every 0.1 s (walk speed; 0.5 s for jump power) because the
    game resets them (e.g. on respawn or when speed buffs end). The game's own
    value is put back when switched off. While a Precise target is up the walk
    speed is limited, see PlayerMods.limited.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Player = require("Game/Player")
local Tokens = require("Game/Tokens")

local PlayerMods = {}

-- While one of your Precise targets is up (and for GUARD_AFTER s after it) the walk speed override is
-- limited to the game's own speed plus vars.precisespeedbonus %. The server judges how fast a player
-- reaches a Precise target; every kicked run had precise on with the override at 70 while the game's
-- speed was 33-53 (suspected, not proven). Haste raises the game's speed and so the limit.
local GUARD_AFTER = 2
local guardUntil = 0

local DEFAULT_WALKSPEED = 16
local DEFAULT_JUMPPOWER = 50

-- The game sets the walk speed itself (ReplicatedStorage.StatModifiers.PlayerMovespeed, base 20
-- plus buffs: 33.35 on the owner's account). While an override is on, the value the game last
-- wrote is remembered here so that switching the override off puts THAT back (it used to put
-- back 16) and other features can ask what speed the server believes the character has.
local gameValues = { WalkSpeed = nil, JumpPower = nil }
local lastWritten = {}
local tracked = {} -- humanoid -> connection

local function track(humanoid, property)
    if tracked[property] and tracked[property].humanoid == humanoid then
        return
    end
    if tracked[property] then
        tracked[property].connection:Disconnect()
    end
    gameValues[property] = humanoid[property]
    tracked[property] = {
        humanoid = humanoid,
        connection = humanoid:GetPropertyChangedSignal(property):Connect(function()
            local value = humanoid[property]
            if lastWritten[property] == nil or math.abs(value - lastWritten[property]) > 0.01 then
                gameValues[property] = value -- not ours: the game changed it
            end
        end),
    }
end

-- The walk speed the game gave the character (nil before the first override).
function PlayerMods.gameWalkSpeed()
    return gameValues.WalkSpeed
end

-- The override `value` limited to the game's speed + the bonus while Precise targets are up.
function PlayerMods.limited(value)
    local now = os.clock()
    if Tokens.preciseAround() then
        guardUntil = now + GUARD_AFTER
    end
    local gameSpeed = gameValues.WalkSpeed
    if now < guardUntil and gameSpeed then
        local bonus = math.clamp(tonumber(Config.get("vars.precisespeedbonus")) or 0, 0, 100)
        return math.min(value, gameSpeed * (1 + bonus / 100))
    end
    return value
end

local function bindValue(flag, taskName, valueFlag, property, default)
    Binder.toggle(flag, function()
        TaskManager:Loop(taskName, property == "WalkSpeed" and 0.1 or 0.5, function()
            local humanoid = Player.humanoid()
            if humanoid then
                if property == "JumpPower" then
                    humanoid.UseJumpPower = true
                end
                track(humanoid, property)
                local value = Config.get(valueFlag)
                if property == "WalkSpeed" then
                    value = PlayerMods.limited(value)
                end
                lastWritten[property] = value
                if math.abs(humanoid[property] - value) > 0.01 then
                    humanoid[property] = value
                end
            end
        end)
    end, function()
        TaskManager:Cancel(taskName)
        local humanoid = Player.humanoid()
        if humanoid then
            lastWritten[property] = nil
            humanoid[property] = gameValues[property] or default
        end
        if tracked[property] then
            tracked[property].connection:Disconnect()
            tracked[property] = nil
        end
    end, { automation = false })
end

function PlayerMods.init()
    bindValue("vars.walkspeedenabled", "vars.walkspeed", "vars.walkspeed", "WalkSpeed", DEFAULT_WALKSPEED)
    bindValue("vars.jumpenabled", "vars.jumppower", "vars.jumppower", "JumpPower", DEFAULT_JUMPPOWER)
end

return PlayerMods
