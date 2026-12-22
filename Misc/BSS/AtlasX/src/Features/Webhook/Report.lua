--[[
    Features/Webhook/Report.lua
    The optional parts of the webhook message, one per Send switch
    (Atlas "webhook embed formatting"). Each is read from the game when the
    message is built and left out when there is nothing to show. Atlas's
    honey graph was a picture drawn by its own web service; here it is a
    small text graph, so nothing is sent to a third party.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Util = require("Core/Util")
local Logger = require("Core/Logger")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Stats = require("Features/Home/Stats")

local Report = {}

local CHUNK = 1000 -- characters in one field (Discord allows 1024)
local MAX_CHUNKS = 3

-- Buff bar pictures (ReplicatedStorage.Buffs definitions) and how long a
-- full bar lasts.
local NECTARS = {
    { "Comforting", "8137322789" },
    { "Invigorating", "8137321630" },
    { "Motivating", "8137317537" },
    { "Refreshing", "8137318809" },
    { "Satisfying", "8137320184" },
}
local NECTAR_SECONDS = 86400
local BLESSING_ICON = "8083443467"
local DRIVES = { "RedDrive", "BlueDrive", "WhiteDrive", "GlitchedDrive", "BrokenDrive" }
local BARS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇", "█" }

-- "SunflowerSeed" -> "Sunflower Seed"
local function readable(name)
    return (tostring(name):gsub("(%l)(%u)", "%1 %2"))
end

local function eggs()
    local stats = GameModules.stats()
    return stats and type(stats.Eggs) == "table" and stats.Eggs or {}
end

local function items()
    local inventory = eggs()
    local names = {}
    for name, amount in pairs(inventory) do
        if (tonumber(amount) or 0) > 0 then
            table.insert(names, name)
        end
    end
    table.sort(names)
    local lines = {}
    for _, name in ipairs(names) do
        table.insert(lines, ("%s: %s"):format(readable(name), Util.formatNumber(inventory[name])))
    end
    return lines
end

local function planters()
    local lines = {}
    for _, planter in ipairs(GameModules.myPlacedPlanters()) do
        local growth = tonumber(planter.GrowthPercent)
        if growth and growth <= 1 then
            growth *= 100
        end
        table.insert(lines, ("%s Planter%s"):format(tostring(planter.Type),
            growth and (": %d%% grown"):format(math.floor(growth)) or ""))
    end
    return lines
end

local function nectars()
    local lines = {}
    for _, entry in ipairs(NECTARS) do
        local fill = Hive.buffFill(entry[2])
        if fill and fill > 0 then
            table.insert(lines, ("%s: %s left"):format(entry[1], Util.formatDuration(fill * NECTAR_SECONDS)))
        end
    end
    return lines
end

local function balloon()
    local lines = {}
    local pollen = Hive.balloonPollen()
    local tile = Hive.buffTile(BLESSING_ICON)
    local label = tile and tile:FindFirstChild("Text", true)
    if pollen > 0 then
        table.insert(lines, "Pollen: " .. Util.formatNumber(pollen))
    end
    if tile then
        table.insert(lines, "Blessing: " .. ((label and label.Text ~= "") and label.Text or "x1"))
    end
    return lines
end

local function drives()
    local lines = {}
    local inventory = eggs()
    for _, name in ipairs(DRIVES) do
        local amount = tonumber(inventory[name]) or 0
        if amount > 0 then
            table.insert(lines, ("%s: %s"):format(readable(name), Util.formatNumber(amount)))
        end
    end
    return lines
end

-- What the Dapper Bear's rotating shop offers now.
local function dapperShop()
    local module = GameModules.get("ShopTools/CyclingShopTools")
    if not module or type(module.GetCache) ~= "function" then
        return {}
    end
    local ok, cache = pcall(module.GetCache)
    if not ok or type(cache) ~= "table" then
        return {}
    end
    local keys = {}
    for key in pairs(cache) do
        table.insert(keys, key)
    end
    table.sort(keys, function(a, b)
        return tostring(a) < tostring(b)
    end)
    local lines, resets = {}, nil
    for _, key in ipairs(keys) do
        local entry = cache[key]
        if type(entry) == "table" and type(entry.DisplayName) == "string" then
            local pack = type(entry.Packs) == "table" and entry.Packs[1]
            local quality = pack and tonumber(pack.Quality)
            table.insert(lines, quality and ("%s - %.1f potential"):format(entry.DisplayName, quality * 5) or entry.DisplayName)
            resets = resets or tonumber(entry.NextUpdate)
        end
    end
    if resets then
        table.insert(lines, 1, ("Resets <t:%d:R>"):format(resets))
    end
    return lines
end

-- A bar per ten minutes of the last three hours (Stats.history).
local function graph()
    local history = Stats.history()
    local peak = 0
    for _, amount in ipairs(history) do
        peak = math.max(peak, amount)
    end
    if #history < 2 or peak <= 0 then
        return {}
    end
    local bars = {}
    for _, amount in ipairs(history) do
        table.insert(bars, BARS[math.clamp(math.ceil(amount / peak * #BARS), 1, #BARS)])
    end
    return {
        "`" .. table.concat(bars) .. "`",
        ("Honey per %d min, last %d min. Peak %s"):format(Stats.HISTORY_SECONDS // 60,
            #history * Stats.HISTORY_SECONDS // 60, Util.formatNumber(peak)),
    }
end

local SECTIONS = {
    { key = "graph", name = "Honey Graph", build = graph },
    { key = "nectars", name = "Nectars", build = nectars, inline = true },
    { key = "planters", name = "Planters", build = planters, inline = true },
    { key = "balloon", name = "Balloon", build = balloon, inline = true },
    { key = "drives", name = "Drives", build = drives, inline = true },
    { key = "dappershop", name = "Dapper Shop", build = dapperShop },
    { key = "items", name = "Items", build = items },
}

-- Joins lines into pieces of at most CHUNK characters.
local function chunks(lines)
    local pieces, current = {}, ""
    for _, line in ipairs(lines) do
        if current ~= "" and #current + #line + 1 > CHUNK then
            table.insert(pieces, current)
            current = ""
        end
        current = current == "" and line or (current .. "\n" .. line)
    end
    if current ~= "" then
        table.insert(pieces, current)
    end
    return pieces
end

-- Embed fields for the switched-on sections.
function Report.fields()
    local fields = {}
    for _, section in ipairs(SECTIONS) do
        if Config.get("webhook." .. section.key) then
            local ok, lines = pcall(section.build)
            if not ok then
                Logger.debug("Webhook " .. section.name .. ": " .. tostring(lines))
                lines = {}
            end
            for index, piece in ipairs(chunks(lines)) do
                if index > MAX_CHUNKS then
                    break
                end
                table.insert(fields, {
                    name = index == 1 and section.name or (section.name .. " (cont.)"),
                    value = piece,
                    inline = section.inline == true,
                })
            end
        end
    end
    return fields
end

return Report
