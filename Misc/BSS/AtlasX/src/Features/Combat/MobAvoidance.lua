--[[
    Features/Combat/MobAvoidance.lua
    While a monster that is chasing the player is close (Atlas
    `combat.avoidmobs`): the farmer stands still and jumps. Jumping makes
    most monster attacks miss; walking on meanwhile often ran into the
    monster. Only the farming walks stop (Movement options.dodge): boss, bug
    and challenge fights move on their own.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Player = require("Game/Player")
local Monsters = require("Game/Monsters")
local Input = require("Game/Input")
local Movement = require("Game/Movement")

local MobAvoidance = {}

local DANGER_RADIUS = 14
local HOLD_SECONDS = 0.7 -- renewed every step while the monster stays close

local function step()
    local position = Player.position()
    if not position then
        return
    end
    for _, monster in ipairs(Monsters.near(position, DANGER_RADIUS)) do
        if Monsters.isTargetingPlayer(monster) then
            Movement.hold(HOLD_SECONDS)
            Input.jump()
            return
        end
    end
end

function MobAvoidance.init()
    Binder.toggle("combat.avoidmobs", function()
        TaskManager:Loop("combat.avoidmobs", 0.1, step) -- soon after landing: jump again
    end, function()
        TaskManager:Cancel("combat.avoidmobs")
    end)
end

return MobAvoidance
