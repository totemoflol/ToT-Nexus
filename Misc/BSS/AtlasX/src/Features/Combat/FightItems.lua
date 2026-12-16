--[[
    Features/Combat/FightItems.lua
    Stingers and the Star Saw during a fight (Combat > Auto Stingers, Stingers
    Whitelist, Auto Star Saw, Star Saw Whitelist).

    A Stinger gives the bees x1.5 attack for 30 s (item "Stinger"). The Star Saw
    is not an item: it is a player ability of the Star Amulet (ReplicatedStorage
    .PlayerAbilities["Star Saw"]): "Every 3rd Stinger you use is refunded and
    summons a Star Saw for 30s" that circles the player, hurts monsters, collects
    tokens and converts pollen. So both switches use the same item:
      Auto Stingers   a Stinger every 30 s during the fights in Stingers Whitelist
      Auto Star Saw   a Stinger every 30 s during the fights in Star Saw Whitelist,
                      and while a Star Aura (Pop / Scorching / Gummy / Guiding Star)
                      is running, so every third one brings the saw.
    Atlas keeps the same two lists (combat.wlstingers / combat.wlstarsaw, keyed by
    the fight's name; handlers 33, 112, 305) and uses a Stinger at most every 29 s.

    A fight calls FightItems.begin(name, maxSeconds) when it starts; the loop ends by
    itself at maxSeconds or on FightItems.finish().
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Runner = require("Features/Runner")
local Remotes = require("Game/Remotes")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")

local FightItems = {}

-- The fights Atlas X knows, as the two whitelists list them (Atlas uses the same names).
FightItems.FIGHTS = {
    "Vicious Bee", "Windy Bee", "Coconut Crab", "King Beetle", "Tunnel Bear",
    "Stump Snail", "Commando Chick", "Robo Party", "Mondo Chick", "Ant Challenge",
}

local COOLDOWN = 30 -- seconds between Stingers (the buff lasts 30 s; Atlas waits 29 s)
local STAR_AURAS = { "Pop Star Aura", "Scorching Star Aura", "Gummy Star Aura", "Guiding Star Aura" }
local TASK = "fightitems"

local lastStinger = -math.huge
local activeFight, deadline = nil, 0
local auraIcons = nil -- aura name -> picture id, read from the game once

local function listed(flag, fight)
    local set = Config.get(flag)
    return type(set) == "table" and set[fight] == true
end

-- True when a Stinger should be used in `fight`.
function FightItems.wanted(fight)
    return (Config.get("combat.stingers") == true and listed("combat.wlstingers", fight))
        or (Config.get("combat.starsaw") == true and listed("combat.wlstarsaw", fight))
end

local function stingerCount()
    local stats = GameModules.stats()
    return stats and type(stats.Eggs) == "table" and tonumber(stats.Eggs.Stinger) or 0
end

-- Uses a Stinger when the cooldown allows. Returns true when one was used.
function FightItems.use(reason)
    if os.clock() - lastStinger < COOLDOWN then
        return false
    end
    if stingerCount() <= 0 then
        return false
    end
    lastStinger = os.clock()
    Remotes.useItem("Stinger")
    Logger.info("Used a Stinger (" .. reason .. ")")
    return true
end

local function step()
    if not activeFight or os.clock() > deadline then
        TaskManager:Cancel(TASK)
        activeFight = nil
        return false
    end
    if FightItems.wanted(activeFight) then
        FightItems.use(activeFight)
    end
    return true
end

function FightItems.begin(fight, maxSeconds)
    deadline = os.clock() + (maxSeconds or 300)
    if activeFight == fight and TaskManager:Has(TASK) then
        return -- the same fight goes on: only the deadline moves
    end
    activeFight = fight
    if FightItems.wanted(fight) then
        FightItems.use(fight) -- at the start, not after the first wait
    end
    TaskManager:Loop(TASK, 1, step)
end

function FightItems.finish()
    activeFight = nil
    TaskManager:Cancel(TASK)
end

-- Star Aura running? Each aura is a tile in the buff bar (Hive.buffFill).
local function starAuraActive()
    if not auraIcons then
        auraIcons = {}
        local buffs = GameModules.get("Buffs")
        for _, name in ipairs(STAR_AURAS) do
            local ok, def = pcall(function()
                return buffs.Get(name)
            end)
            local id = ok and type(def) == "table" and def.Icon and tostring(def.Icon):match("%d+")
            if id then
                auraIcons[name] = id
            end
        end
    end
    for _, id in pairs(auraIcons) do
        if Hive.buffFill(id) ~= nil then
            return true
        end
    end
    return false
end

-- Auto Star Saw outside the whitelisted fights: while farming with a Star Aura up.
local function farmingStep()
    if not string.find(Runner.status() or "", "^Farming") then
        return
    end
    if os.clock() - lastStinger >= COOLDOWN and starAuraActive() then
        FightItems.use("Star Aura")
    end
end

function FightItems.init()
    Binder.toggle("combat.starsaw", function()
        TaskManager:Loop("fightitems.aura", 2, farmingStep)
    end, function()
        TaskManager:Cancel("fightitems.aura")
    end)
end

return FightItems
