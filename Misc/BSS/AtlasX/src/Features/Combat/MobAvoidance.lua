--[[
    Features/Combat/MobAvoidance.lua
    Jumps when a monster that is chasing the player gets close (Atlas
    `combat.avoidmobs`). Jumping makes most monster attacks miss.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Player = require("Game/Player")
local Monsters = require("Game/Monsters")
local Input = require("Game/Input")

local MobAvoidance = {}

local DANGER_RADIUS = 14

local function step()
    local position = Player.position()
    if not position then
        return
    end
    for _, monster in ipairs(Monsters.near(position, DANGER_RADIUS)) do
        if Monsters.isTargetingPlayer(monster) then
            Input.jump()
            return
        end
    end
end

function MobAvoidance.init()
    Binder.toggle("combat.avoidmobs", function()
        TaskManager:Loop("combat.avoidmobs", 0.2, step)
    end, function()
        TaskManager:Cancel("combat.avoidmobs")
    end)
end

return MobAvoidance
