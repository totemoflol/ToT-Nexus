--[[
    Features/Progression/TicketShop.lua
    Materials the game sells for tickets, for an item that lacks nothing else (Progression > Buy With Tickets, off by
    default). With every hunt off nothing brings a Stinger, so a Belt Bag for 440k honey was passed over for good; its
    three Stingers are 30 tickets. Read live 2026-12-25: Stinger 10 tickets, Magic Bean 20.

        TicketShop.price(list)     tickets for all of { { Type, Amount } }, or nil: one of them is not sold for tickets
                                   alone, it is more than may be spent or is there, or the switch is off
        TicketShop.supply(list)    buys them; true when all came

    Every account counts what it has spent (progression.ticketspent) against the limit (progression.ticketlimit), so
    that the rest stays for event bees. The count starts again when the limit is changed.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Backoff = require("Core/Backoff")
local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Remotes = require("Game/Remotes")
local GameModules = require("Game/GameModules")
local Util = require("Core/Util")

local TicketShop = {}

local TICKET = "Ticket"
local SPENT = "progression.ticketspent"
local ANSWER_SECONDS = 4

local tries = Backoff.new(60, 1800) -- after a purchase that did not arrive
local statusText = "Nothing bought yet"

local function limit()
    return tonumber(Config.get("progression.ticketlimit")) or 0
end

local function spent()
    return tonumber(Config.get(SPENT)) or 0
end

function TicketShop.on()
    return Config.get("progression.buytickets") == true
end

local function cost(material, amount)
    local price = GameModules.price(material, "Eggs", amount)
    local only = price and price.honey == 0 and #price.materials == 1 and price.materials[1]
    return only and only.Type == TICKET and only.Amount or nil
end

function TicketShop.price(list)
    if not TicketShop.on() or tries:Waiting(TICKET) then
        return nil
    end
    local total = 0
    for _, material in ipairs(list) do
        local tickets = cost(material.Type, material.Amount)
        if not tickets then
            return nil
        end
        total += tickets
    end
    local held = GameModules.itemCount(TICKET)
    return total <= math.min(limit() - spent(), held) and total or nil
end

function TicketShop.supply(list)
    if not TicketShop.price(list) then
        return false
    end
    for _, material in ipairs(list) do
        local before, tickets = GameModules.itemCount(material.Type), GameModules.itemCount(TICKET)
        local ok, problem = Remotes.purchase(material.Type, "Eggs", material.Amount)
        local came = ok and Util.waitFor(function()
            return GameModules.itemCount(material.Type) >= before + material.Amount
        end, ANSWER_SECONDS, 0.25)
        local paid = math.max(tickets - GameModules.itemCount(TICKET), 0)
        if paid > 0 then
            Config.set(SPENT, spent() + paid)
        end
        if not came then
            statusText = ("%s: %s, next try in %s"):format(material.Type, ok and "it did not arrive" or tostring(problem), Util.formatDuration(tries:Fail(TICKET)))
            Logger.warn("Buy With Tickets: " .. statusText)
            return false
        end
        statusText = ("%d %s for %d tickets"):format(material.Amount, material.Type, paid)
        Logger.info("Buy With Tickets: " .. statusText)
    end
    tries:Clear(TICKET)
    return true
end

-- For the tab: "30 of 50", and what it did last.
function TicketShop.share()
    return ("%s of %s"):format(Util.formatNumber(spent()), Util.formatNumber(limit()))
end

function TicketShop.status()
    return TicketShop.on() and statusText or "Off"
end

function TicketShop.reset()
    Config.set(SPENT, 0)
end

function TicketShop.init()
    Config.onChanged("progression.ticketlimit", TicketShop.reset)
end

return TicketShop
