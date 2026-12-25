--[[
    Features/Progression/JellyShop.lua
    Royal Jelly for crafting, bought with honey (Progression > Buy Royal Jelly, off by default). The game gives
    little of it away, and one extract at the Blender takes 10.

    Read live 2026-12-24: the first one an account buys costs 250,000 honey and each one after that 10,000 more,
    up to 1,000,000. The 1,250 for a Honeycomb Belt are about 1.2B.

        JellyShop.supply(short, per)   buys up to `short` for the next order at the Blender; `per`: what one unit
                                       of it takes. When not all can be paid, for as many units as can
        JellyShop.canPay(most)         how many of `most` could be bought right now (roughly)
        JellyShop.cost(amount)         honey for so many

    Every account counts what it has spent (progression.jellyspent) against the limit (progression.jellylimit).
    The count starts again when the limit is changed. Keep Honey is left alone.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Backoff = require("Core/Backoff")
local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Player = require("Game/Player")
local Shop = require("Game/Shop")
local Util = require("Core/Util")

local JellyShop = {}

local JELLY = "RoyalJelly"
local SPENT = "progression.jellyspent"

local tries = Backoff.new(60, 1800) -- after a purchase that did not arrive
local careful = false -- then the next one is for a single unit
local statusText = "Buys when the Blender lacks nothing else"

local function limit()
    return tonumber(Config.get("progression.jellylimit")) or 0
end

local function spent()
    return tonumber(Config.get(SPENT)) or 0
end

-- honey it may spend now
local function budget()
    local keep = tonumber(Config.get("progression.keephoney")) or 0
    return math.min(Player.honey() - keep, limit() - spent())
end

function JellyShop.on()
    return Config.get("progression.buyjelly") == true
end

function JellyShop.cost(amount)
    return Shop.cost(JELLY, amount)
end

function JellyShop.canPay(most)
    if not JellyShop.on() or tries:Waiting(JELLY) then
        return 0
    end
    local honey = budget()
    while most >= 1 do
        local cost = honey > 0 and JellyShop.cost(most)
        if cost and cost <= honey then
            return most
        end
        most //= 2
    end
    return 0
end

local logged = nil -- the last text without its numbers

local function say(text, always)
    statusText = text
    local plain = text:gsub("%d[%d%.,]*%a?", "#")
    if always or plain ~= logged then
        logged = plain
        Logger.info("Royal Jelly for crafting: " .. text)
    end
end
JellyShop.say = say

function JellyShop.supply(short, per)
    if not JellyShop.on() or tries:Waiting(JELLY) then
        return false
    end
    local honey, amount, cost = budget(), nil, nil
    local least = (short - 1) % per + 1 -- for one unit
    for count = careful and least or short, 1, -per do
        cost = JellyShop.cost(count)
        if not cost then
            say("the shop does not sell it")
            return false
        elseif cost <= honey then
            amount = count
            break
        end
    end
    if not amount then
        cost = JellyShop.cost(least)
        if cost > limit() - spent() then
            say(("the limit is used up (%s of %s)"):format(Util.formatNumber(spent()), Util.formatNumber(limit())))
        else
            say(("saving %s honey for %d"):format(Util.formatNumber(cost), least))
        end
        return false
    end
    local came, paid = Shop.buy(JELLY, amount)
    if came < 1 then
        careful = true
        say(("%s, next try in %s"):format(paid, Util.formatDuration(tries:Fail(JELLY))))
        return false
    end
    careful = false
    tries:Clear(JELLY)
    Config.set(SPENT, spent() + paid)
    say(("bought %d for %s honey (%s of %s)"):format(came, Util.formatNumber(paid), Util.formatNumber(spent()), Util.formatNumber(limit())), true)
    return true
end

-- For the tab: "84M of 1B", and what it did last.
function JellyShop.share()
    return ("%s of %s"):format(Util.formatNumber(spent()), Util.formatNumber(limit()))
end

function JellyShop.status()
    return JellyShop.on() and statusText or "Off"
end

function JellyShop.reset()
    Config.set(SPENT, 0)
end

function JellyShop.init()
    Config.onChanged("progression.jellylimit", JellyShop.reset)
end

return JellyShop
