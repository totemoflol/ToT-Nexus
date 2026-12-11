--[[
    Features/Misc/PlayerMods.lua
    Walk speed and jump power overrides (Atlas vars.walkspeed). The values
    are re-applied every 0.5 s because the game resets them (e.g. on respawn
    or when speed buffs end). Defaults are restored when switched off.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Player = require("Game/Player")

local PlayerMods = {}

local DEFAULT_WALKSPEED = 16
local DEFAULT_JUMPPOWER = 50

local function bindValue(flag, taskName, valueFlag, property, default)
    Binder.toggle(flag, function()
        TaskManager:Loop(taskName, 0.5, function()
            local humanoid = Player.humanoid()
            if humanoid then
                if property == "JumpPower" then
                    humanoid.UseJumpPower = true
                end
                humanoid[property] = Config.get(valueFlag)
            end
        end)
    end, function()
        TaskManager:Cancel(taskName)
        local humanoid = Player.humanoid()
        if humanoid then
            humanoid[property] = default
        end
    end, { automation = false })
end

function PlayerMods.init()
    bindValue("vars.walkspeedenabled", "vars.walkspeed", "vars.walkspeed", "WalkSpeed", DEFAULT_WALKSPEED)
    bindValue("vars.jumpenabled", "vars.jumppower", "vars.jumppower", "JumpPower", DEFAULT_JUMPPOWER)
end

return PlayerMods
