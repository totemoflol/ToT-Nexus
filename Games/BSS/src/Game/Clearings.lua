--[[
    Game/Clearings.lua
    Solid things that stand in a flower field and are in the farmer's way: it walks straight at a token. The arch
    of the 15 Bee Gate is one invisible box of 55 by 18 studs for the physics and takes a strip of 13 studs off
    the Cactus Field; there are cacti, pumpkins, pineapples, giant flowers and mushrooms, and the Red Portal's roof.

        Clearings.clear(field)     the character can walk through them from now on (this client only)

    Looked at once for each field, kept until ToT Hub is unloaded.

    Only from the places listed in `inTheWay`: read in the game on 2026-12-25 for all fields. Everything else that
    is solid there stays so, because somebody stands on it or is meant to be held by it: the ground (the hill on the
    Mountain Top, the stump under the Stump Field that reaches into the Pineapple Patch), the DOORS of the gates,
    the walls of the Ant Challenge, fences.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Overrides = require("Core/Overrides")
local TaskManager = require("Core/TaskManager")
local Fields = require("Game/Fields")

local Clearings = {}

local OWNER = "clearings"
local FROM, TO = 1.5, 7.5 -- studs above the field: as high as a character
local MARGIN = 3 -- studs outside the field the farmer may go to

local cleared = {} -- field -> true

local function within(part, ...)
    local place = workspace
    for _, name in ipairs({ ... }) do
        place = place and place:FindFirstChild(name)
    end
    return place ~= nil and part:IsDescendantOf(place)
end

local function inTheWay(part)
    if within(part, "Gates") then
        return part.Name ~= "Door"
    end
    return within(part, "FieldDecos") or within(part, "Decorations", "Misc") or within(part, "Toys", "Red Portal") or within(part, "Toys", "Blue Portal")
end

function Clearings.clear(field)
    if cleared[field] then
        return
    end
    local zone = Fields.zone(field)
    if not zone then
        return
    end
    cleared[field] = true
    if not TaskManager:Has(OWNER) then
        TaskManager:Add(OWNER, function()
            Overrides.release(OWNER)
            table.clear(cleared)
        end)
    end
    local above = zone.Size.Y / 2 + (FROM + TO) / 2
    local size = Vector3.new(zone.Size.X + 2 * MARGIN, TO - FROM, zone.Size.Z + 2 * MARGIN)
    local count = 0
    for _, part in ipairs(workspace:GetPartBoundsInBox(zone.CFrame * CFrame.new(0, above, 0), size)) do
        if part.CanCollide and part.Anchored and inTheWay(part) and Overrides.set(OWNER, part, "CanCollide", false) then
            count += 1
        end
    end
    if count > 0 then
        Logger.debug(("Clearings: %d solid things in the %s are no obstacle any more"):format(count, field))
    end
end

return Clearings
