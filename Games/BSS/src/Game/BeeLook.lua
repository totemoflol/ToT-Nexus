--[[
    Game/BeeLook.lua
    How a bee looks as a honeycomb cell: the plate behind it and the sign on it.

        BeeLook.of("PreciseBee")    -- { Plate = Color3, Symbol = "rbxassetid://...", Tint = Color3 } or nil

    Read from the game (every bee type and the cells of a real hive, 2026-12-24): the plate has the
    rarity's colour (BeeTypes RarityColor3), the sign is FaceOutline, tinted by the bee's colour. Cells
    seen in a hive on this server go first (learn): that is the game's own answer.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local GameModules = require("Game/GameModules")

local BeeLook = {}

BeeLook.Rim = Color3.fromRGB(255, 176, 0) -- the honeycomb round it

local TINTS = {
    Blue = Color3.fromRGB(59, 142, 209),
    Red = Color3.fromRGB(243, 73, 45),
    Colorless = Color3.fromRGB(20, 20, 23),
}
local WHITE = Color3.new(1, 1, 1)
local OWN_COLORS = { Looker = true } -- its sign is coloured already

local looks = {} -- "Precise" -> look

local function short(beeType)
    return (string.gsub(tostring(beeType), "Bee$", ""))
end

function BeeLook.learn(beeType, look)
    looks[short(beeType)] = look
end

function BeeLook.of(beeType)
    local bee = short(beeType)
    if looks[bee] then
        return looks[bee]
    end
    local types = GameModules.get("BeeTypes")
    if not types or type(types.GetTypes) ~= "function" then
        return nil -- perhaps later: the game's list may not be there yet
    end
    local ok, all = Env.gameCall(types.GetTypes)
    local entry = ok and type(all) == "table" and all[bee]
    if type(entry) ~= "table" or type(entry.FaceOutline) ~= "string" or typeof(entry.RarityColor3) ~= "Color3" then
        return nil
    end
    looks[bee] = {
        Plate = entry.RarityColor3,
        Symbol = entry.FaceOutline,
        Tint = OWN_COLORS[bee] and WHITE or TINTS[entry.ColorType] or TINTS.Colorless,
    }
    return looks[bee]
end

return BeeLook
