--[[
    Game/Speed.lua
    The walk speed the game gives the character, worked out from its own formula.

    The server sets Humanoid.WalkSpeed from the PlayerMovespeed modifiers
    (ReplicatedStorage.StatModifiers; the list is ClientStatCache:Get().Modifiers
    .PlayerMovespeed, each entry has Mods = { { Op = "Add" | "Mul", Value, Src, Dur? } }):

        speed = (base + sum of the Add values) * product of the Mul values      base = 20

    Seen live on 2026-12-16: Bees x1.15, Coconut Clogs +7, Supreme Ant Amulet +2 give
    (20 + 9) * 1.15 = 33.35, which was the character's resting WalkSpeed to the digit.
    A temporary buff carries a Dur (seconds) - Haste is x2.0 at ten stacks, 20 s - and
    is left out of the BASE speed:

        Speed.base()      the speed without temporary buffs (33.35 here)
        Speed.current()   the speed with them (what the server believes right now)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local GameModules = require("Game/GameModules")

local Speed = {}

local DEFAULT_BASE = 20 -- StatModifiers.GetBase("PlayerMovespeed")

local function compute(includeTemporary)
    local stats = GameModules.stats()
    local list = stats and type(stats.Modifiers) == "table" and stats.Modifiers.PlayerMovespeed
    if type(list) ~= "table" then
        return nil
    end
    local base = DEFAULT_BASE
    local modifiers = GameModules.get("StatModifiers")
    if modifiers and type(modifiers.GetBase) == "function" then
        local ok, value = pcall(modifiers.GetBase, "PlayerMovespeed", stats)
        if ok and type(value) == "number" then
            base = value
        end
    end
    local add, multiply = 0, 1
    for _, entry in pairs(list) do
        for _, mod in ipairs(type(entry) == "table" and entry.Mods or {}) do
            if not mod.Removed and (includeTemporary or mod.Dur == nil) and type(mod.Value) == "number" then
                if mod.Op == "Add" then
                    add += mod.Value
                elseif mod.Op == "Mul" then
                    multiply *= mod.Value
                end
            end
        end
    end
    return (base + add) * multiply
end

function Speed.base()
    return compute(false)
end

function Speed.current()
    return compute(true)
end

return Speed
