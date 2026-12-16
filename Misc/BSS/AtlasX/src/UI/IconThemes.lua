--[[
    UI/IconThemes.lua
    A look for every picture on the toggle button (Special > Appearance > Toggle
    Icon). A theme says how the icon is dressed and how it behaves:

        picture   the bee's own thumbnail (ReplicatedStorage.BeeTypes)
        colours   the ring, the glow and the face take the bee's colours; they are
                  read from the game (BeeTypes[bee].BodyColor / FaceColor /
                  ColorType3), the most colourful of the three becomes the accent
        idle      how fast the ring turns, whether the glow pulses, whether the
                  icon bobs
        burst     what the click does: the shape of the sparks (dot, streak, bubble,
                  ember, diamond, cross), their colours, the two rings

    Bees with a character of their own have it in SIGNATURE: Windy throws fast wind
    streaks, Precise a red crosshair, Buoyant and Bubble bubbles, Fire / Spicy / Rage /
    Demon embers that rise, Frosty and Diamond shards, Ninja turning stars, Shocked and
    Photon quick bolts. Every other bee gets round sparks in its own colours.

    Logo.Icons is IconThemes.names(): "Atlas X" and "<Bee> Bee" for the 46 bee types.
    The three icons of the first version keep their names.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local GameModules = require("Game/GameModules")

local IconThemes = {}

IconThemes.ATLAS = "Atlas X"

-- BeeTypes.GetTypes() keys (46 on 2026-12-16).
local BEES = {
    "Baby", "Basic", "Bear", "Bomber", "Brave", "Bubble", "Bucko", "Bumble", "Buoyant", "Carpenter",
    "Cobalt", "Commander", "Cool", "Crimson", "Demo", "Demon", "Diamond", "Digital", "Exhausted", "Festive",
    "Fire", "Frosty", "Fuzzy", "Gummy", "Hasty", "Honey", "Lion", "Looker", "Music", "Ninja",
    "Photon", "Precise", "Puppy", "Rad", "Rage", "Rascal", "Riley", "Shocked", "Shy", "Spicy",
    "Stubborn", "Tabby", "Tadpole", "Vector", "Vicious", "Windy",
}

-- Pictures seen live, used when BeeTypes cannot be read.
local FALLBACK_IMAGES = {
    Windy = "rbxassetid://2899099570",
    Precise = "rbxassetid://8247848624",
    Buoyant = "rbxassetid://8047010216",
}

-- What each bee does that the colours alone do not say. `accent` replaces the colour read
-- from the game where the bee's own colours are black / white / grey.
local SIGNATURE = {
    Windy = { burst = "streak", spin = 120, bob = 2, count = 10, accent = Color3.fromRGB(150, 205, 255) },
    Precise = { burst = "cross", spin = 70, count = 8, accent = Color3.fromRGB(235, 75, 78) },
    Buoyant = { burst = "bubble", spin = 55, bob = 2.5, count = 9 },
    Bubble = { burst = "bubble", spin = 55, bob = 2.5, count = 9 },
    Fire = { burst = "ember", spin = 95, pulse = 0.25, count = 10 },
    Spicy = { burst = "ember", spin = 95, pulse = 0.25, count = 10 },
    Rage = { burst = "ember", spin = 100, pulse = 0.2, count = 10 },
    Demon = { burst = "ember", spin = 90, pulse = 0.2, count = 10 },
    Crimson = { burst = "ember", spin = 80, count = 9 },
    Frosty = { burst = "diamond", spin = 40, count = 8, accent = Color3.fromRGB(150, 220, 255) },
    Diamond = { burst = "diamond", spin = 45, count = 8, accent = Color3.fromRGB(140, 215, 255) },
    Ninja = { burst = "cross", spin = 95, turn = true, count = 6 },
    Shocked = { burst = "streak", spin = 120, pulse = 0.3, count = 9, accent = Color3.fromRGB(255, 226, 60) },
    Photon = { burst = "streak", spin = 130, pulse = 0.3, count = 9 },
    Vector = { burst = "streak", spin = 100, count = 8, accent = Color3.fromRGB(150, 210, 255) },
    Baby = { accent = Color3.fromRGB(255, 160, 205), spin = 50, bob = 2 },
    Music = { accent = Color3.fromRGB(190, 120, 255), bob = 2 },
    Bomber = { accent = Color3.fromRGB(255, 150, 60) },
    Basic = { accent = Color3.fromRGB(255, 200, 60) },
}

local DEFAULT_SPIN = 70
local WHITE = Color3.fromRGB(255, 255, 255)

function IconThemes.names()
    local list = { IconThemes.ATLAS }
    for _, bee in ipairs(BEES) do
        table.insert(list, bee .. " Bee")
    end
    return list
end

-- The bee type for an icon name ("Windy Bee" -> "Windy"), or nil.
function IconThemes.beeOf(name)
    local bee = type(name) == "string" and string.match(name, "^(.-) Bee$")
    for _, known in ipairs(BEES) do
        if known == bee then
            return bee
        end
    end
    return nil
end

-- How colourful a colour is: saturation, with dark colours counting less.
local function vividness(color)
    local _, saturation, value = color:ToHSV()
    return saturation * (0.4 + value * 0.6)
end

local function accentOf(entry, override)
    if override then
        return override
    end
    local best, bestScore = nil, -1
    for _, key in ipairs({ "BodyColor", "FaceColor", "ColorType3" }) do
        local color = entry and entry[key]
        if typeof(color) == "Color3" then
            local score = vividness(color)
            if score > bestScore then
                best, bestScore = color, score
            end
        end
    end
    return best or Color3.fromRGB(255, 200, 60)
end

local function beeEntry(bee)
    local types = GameModules.get("BeeTypes")
    if types and type(types.GetTypes) == "function" then
        local ok, all = pcall(types.GetTypes)
        local entry = ok and type(all) == "table" and all[bee]
        if type(entry) == "table" then
            return entry
        end
    end
    return nil
end

-- The theme of icon `name`, or nil for the Atlas X badge / an unknown name.
function IconThemes.get(name)
    local bee = IconThemes.beeOf(name)
    if not bee then
        return nil
    end
    local entry = beeEntry(bee)
    local image = entry and type(entry.Thumbnail) == "string" and entry.Thumbnail ~= "" and entry.Thumbnail or FALLBACK_IMAGES[bee]
    if not image then
        return nil -- no picture to show: the caller falls back to the badge
    end
    local signature = SIGNATURE[bee] or {}
    local accent = accentOf(entry, signature.accent)
    local light = accent:Lerp(WHITE, 0.55)
    local dark = accent:Lerp(Color3.new(0, 0, 0), 0.82)
    local darker = accent:Lerp(Color3.new(0, 0, 0), 0.92)
    return {
        name = name,
        bee = bee,
        image = image,
        accent = accent,
        light = light,
        glow = accent,
        ring = ColorSequence.new({
            ColorSequenceKeypoint.new(0, accent),
            ColorSequenceKeypoint.new(0.45, accent:Lerp(Color3.new(0, 0, 0), 0.15)),
            ColorSequenceKeypoint.new(0.55, light),
            ColorSequenceKeypoint.new(1, accent),
        }),
        faceTop = dark:Lerp(WHITE, 0.08),
        faceBottom = darker,
        spin = signature.spin or DEFAULT_SPIN,
        pulse = signature.pulse or 0, -- glow brightness swing, 0 = none
        bob = signature.bob or 0, -- px the icon floats up and down, 0 = none
        burst = {
            style = signature.burst or "dot",
            count = signature.count or 8,
            distance = 44,
            colors = { accent, light },
            turn = signature.turn == true, -- stars that spin while they fly
            rings = {
                { size = 96, thickness = 2.5, color = accent, delay = 0 },
                { size = 72, thickness = 1.5, color = light, delay = 0.09 },
            },
        },
    }
end

return IconThemes
