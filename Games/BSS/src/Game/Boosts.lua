--[[
    Game/Boosts.lua
    Field boosts, nectars and star auras the player has right now.

    A field boost (Field Boosters, dice, some items) is a buff called
    "<Field> Boost" (900 s, up to x4). The game keeps every running modifier in
        stats.Modifiers.PollenBonus["Zone:<Field>,"].Mods = { { Src = "<Field> Boost",
            Value = 1, Start = <server time>, Dur = 900 }, ... }
    A nectar is a buff called "<Name> Nectar"; the time left is on its tile.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")

local Boosts = {}

-- { [field] = { left = seconds, value = strength } }
function Boosts.fields()
    local stats = GameModules.stats()
    local bonus = stats and type(stats.Modifiers) == "table" and stats.Modifiers.PollenBonus
    local found = {}
    local now = workspace:GetServerTimeNow()
    for _, heap in pairs(type(bonus) == "table" and bonus or {}) do
        for _, mod in pairs(type(heap) == "table" and type(heap.Mods) == "table" and heap.Mods or {}) do
            local field = type(mod) == "table" and type(mod.Src) == "string" and mod.Src:match("^(.+) Boost$")
            local start, length = field and tonumber(mod.Start), field and tonumber(mod.Dur)
            if start and length and mod.Removed ~= true and start + length > now then
                found[field] = { left = start + length - now, value = tonumber(mod.Value) or 1 }
            end
        end
    end
    return found
end

-- Seconds of `<name> Nectar` left (0 when there is none), nil when it cannot be read.
function Boosts.nectarLeft(name)
    local tiles = GameModules.get("Gui/TileDisplay/BuffTile")
    if not tiles or type(tiles.GetBuffTile) ~= "function" then
        return nil
    end
    local ok, tile = pcall(tiles.GetBuffTile, name .. " Nectar")
    if not ok then
        return nil
    end
    local start = type(tile) == "table" and tonumber(tile.TimerStart)
    local length = type(tile) == "table" and tonumber(tile.TimerDur)
    if not (start and length) then
        return 0
    end
    return math.max(start + length - workspace:GetServerTimeNow(), 0)
end

-- Pictures of the star aura tiles in the buff bar (Buffs.Get("<Star> Aura").Icon).
local AURAS = { ["Pop Star"] = "5101328809", ["Scorching Star"] = "5101329167", ["Gummy Star"] = "5101329457" }

function Boosts.starActive(star)
    return Hive.buffFill(AURAS[star]) ~= nil
end

-- True when a worn amulet gives `ability` ("Gummy Star").
function Boosts.hasPassive(ability)
    local stats = GameModules.stats()
    for _, amulet in pairs(stats and type(stats.Amulets) == "table" and stats.Amulets or {}) do
        for _, mod in ipairs(type(amulet) == "table" and type(amulet.Mods) == "table" and amulet.Mods or {}) do
            if mod.Type == "PlayerAbility" and type(mod.Params) == "table" and mod.Params.Ability == ability then
                return true
            end
        end
    end
    return false
end

return Boosts
