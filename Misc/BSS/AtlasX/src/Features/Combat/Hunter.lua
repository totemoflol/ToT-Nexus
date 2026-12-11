--[[
    Features/Combat/Hunter.lua
    Fights Vicious Bee and Windy Bee within the configured level range
    (Atlas combat.killvicious / killwindy, viciousmin/max, windymin/max).

    The player's bees attack monsters near the player, so "fighting" means
    staying close to the monster while dodging: the character circles the
    monster at a short distance and jumps. Optional Stinger use and Demon
    Mask while the fight lasts.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Data = require("Game/Data")
local Player = require("Game/Player")
local Monsters = require("Game/Monsters")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")
local Input = require("Game/Input")

local Hunter = {}

local FIGHT_TIMEOUT = 240
local CIRCLE_RADIUS = 9

local function findTarget()
    if Config.get("combat.killvicious") then
        local found = Monsters.find(Data.Monsters.Vicious, Config.get("combat.viciousmin"), Config.get("combat.viciousmax"))
        if found[1] then
            return found[1], "Vicious"
        end
    end
    if Config.get("combat.killwindy") then
        local found = Monsters.find(Data.Monsters.Windy, Config.get("combat.windymin"), Config.get("combat.windymax"))
        if found[1] then
            return found[1], "Windy"
        end
    end
    return nil
end

function Hunter.run(job)
    local monster, kind = findTarget()
    if not monster then
        return
    end
    Logger.info("Fighting " .. monster.Name)
    Runner.setStatus("Fighting " .. monster.Name)

    if Config.get("combat.demonmask") then
        Remotes.equip("Demon Mask", "Accessory")
    end
    if kind == "Vicious" and Config.get("combat.stingers") then
        Remotes.useItem("Stinger")
    end

    local started = os.clock()
    local angle = 0
    local continue = function()
        return Runner.shouldContinue(job) and Monsters.alive(monster)
    end

    while continue() and os.clock() - started < FIGHT_TIMEOUT do
        local center = Monsters.position(monster)
        if not center then
            break
        end
        angle += math.pi / 3
        local offset = Vector3.new(math.cos(angle) * CIRCLE_RADIUS, 0, math.sin(angle) * CIRCLE_RADIUS)
        local groundY = kind == "Windy" and (Player.position() or center).Y or center.Y
        local target = Vector3.new(center.X + offset.X, groundY, center.Z + offset.Z)
        if Movement.distanceTo(center) > 40 then
            Movement.to(target, { tolerance = 6, shouldContinue = continue })
        else
            Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 2, shouldContinue = continue })
        end
        Input.jump()
        task.wait(0.2)
    end

    if not Monsters.alive(monster) then
        Logger.success("Defeated " .. monster.Name)
    end
    if Config.get("combat.demonmask") then
        local mask = Config.get("convert.defaultMask")
        if mask and mask ~= "None" then
            Remotes.equip(mask, "Accessory")
        end
    end
end

function Hunter.init()
    Runner.register({
        Name = "Hunting",
        Priority = 70,
        Flag = "combat.killvicious",
        Ready = function()
            return findTarget() ~= nil
        end,
        Run = Hunter.run,
    })
    Runner.registerAutomationFlag("combat.killwindy")
end

return Hunter
