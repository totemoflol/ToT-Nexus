--[[
    Features/Toys/DapperShop.lua
    Toys > Auto Dapper Bear Shop (planters) and Auto BQ Buy (beequips): both are sold in
    Dapper Bear's shop, so one visit does both.

    Beequips come in six offers that change every few hours:
        ShopTools.CyclingShopTools.GetCache()["Dapper Bundle 1" .. "6"] = { DisplayName,
            Packs = { { Type, Category = "Beequip", Quality = 0..1 } }, Cost = { ... },
            Requirements, CycleLimit, CycleCount, PurchaseCycle, NextUpdate }
    Only ticked kinds are bought, only what honey (above Keep Honey) and tickets pay for,
    each offer once. The door asks for a nice hat and cool boots.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Backoff = require("Core/Backoff")
local Pace = require("Core/Pace")
local Runner = require("Features/Runner")
local Trip = require("Features/Trip")
local AutoProgression = require("Features/Progression/AutoProgression")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Remotes = require("Game/Remotes")
local Toys = require("Game/Toys")

local DapperShop = {}

DapperShop.Planters = { "Candy Planter", "Plastic Planter", "Tacky Planter", "Pesticide Planter", "The Planter Of Plenty" }

local NAME = "Dapper Bear's shop"
local LOOK_EVERY = 30
local trips = Backoff.new(60, 1800)
local tried = {} -- offer key -> true: bought or refused, not asked for again
local busy, nextLook, found, status = false, 0, nil, "Off"

local function amount(cost, kind)
    local total = 0
    for _, entry in ipairs(cost) do
        if (entry.Type or entry.Category) == kind then
            total += tonumber(entry.Amount) or 0
        end
    end
    return total
end

-- True when honey (above Keep Honey) and every material are there.
local function affordable(stats, honey, materials)
    if honey > (tonumber(stats.Honey) or 0) - (tonumber(Config.get("progression.keephoney")) or 0) then
        return false
    end
    for _, material in ipairs(materials) do
        if material.Amount > (GameModules.itemCount(material.Type)) then
            return false
        end
    end
    return true
end

-- What to buy now: { name, buy = { type, category }, key, shop }, or nil and a reason.
function DapperShop.pick()
    local stats = GameModules.stats()
    if not stats then
        return nil, "Your stats cannot be read"
    end
    local reason = "Nothing ticked is on offer"
    if Config.get("hive.bqbuy") == true then
        local kinds = Config.get("hive.bqbuytypes") or {}
        local lowest = (tonumber(Config.get("hive.bqbuyquality")) or 0) / 100
        local tools, statReqs = GameModules.get("ShopTools/CyclingShopTools"), GameModules.get("StatReqs")
        local ok, offers = pcall(function()
            return tools.GetCache()
        end)
        for id, offer in pairs(ok and type(offers) == "table" and offers or {}) do
            local pack = type(offer) == "table" and type(offer.Packs) == "table" and offer.Packs[1]
            if type(id) == "string" and id:find("^Dapper Bundle") and pack and pack.Category == "Beequip" and kinds[pack.Type] == true then
                local key = ("%s %s %s"):format(id, pack.Type, tostring(offer.NextUpdate or offer.PurchaseCycle))
                local sold = (tonumber(offer.CycleCount) or 0) >= (tonumber(offer.CycleLimit) or 1)
                local met = true
                if offer.Requirements and statReqs then
                    local checked, answer = pcall(statReqs.Check, stats, offer.Requirements)
                    met = not checked or answer ~= false
                end
                local honey, tickets = amount(offer.Cost or {}, "Honey"), amount(offer.Cost or {}, "Ticket")
                if sold or tried[key] then
                    reason = pack.Type .. " is bought already"
                elseif (tonumber(pack.Quality) or 0) < lowest then
                    reason = ("%s has only %d%% potential"):format(pack.Type, (tonumber(pack.Quality) or 0) * 100)
                elseif not met then
                    reason = pack.Type .. " needs more Dapper Bear quests"
                elseif #(offer.Cost or {}) == 0 or not affordable(stats, honey, { { Type = "Ticket", Amount = tickets } }) then
                    reason = pack.Type .. " costs too much right now"
                else
                    return { name = pack.Type, type = id, category = "Bundle", key = key, shop = "DapperItemShop" }
                end
            end
        end
    end
    if Config.get("toys.dappershop") == true then
        for _, name in ipairs(DapperShop.Planters) do
            local id = Data.planterId(name)
            if (Config.get("toys.dapperitems") or {})[name] == true and id and not tried[id]
                and AutoProgression.owns(stats, name, "Eggs") == false then
                local price = GameModules.price(id, "Eggs")
                if not price then
                    reason = name .. " has no price"
                elseif not affordable(stats, price.honey, price.materials) then
                    reason = name .. " costs too much right now"
                else
                    return { name = name, type = id, category = "Eggs", key = id, shop = "DapperPlanterShop" }
                end
            end
        end
    end
    return nil, reason
end

local function shopPosition(name)
    local shops = workspace:FindFirstChild("Shops")
    local shop = shops and shops:FindFirstChild(name)
    local part = shop and shop:FindFirstChildWhichIsA("BasePart", true)
    if not part then
        return nil
    end
    -- "Terrain" is an invisible box round the whole room: stand on the floor under its middle
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { part }
    local floor = workspace:Raycast(part.Position, Vector3.new(0, -60, 0), params)
    return (floor and floor.Position or part.Position) + Vector3.new(0, 3, 0)
end

local function ready()
    if Config.get("toys.dappershop") ~= true and Config.get("hive.bqbuy") ~= true then
        status = "Off"
        return false
    elseif busy then
        return true
    elseif trips:Waiting(NAME) then
        return false
    elseif os.clock() >= nextLook then
        nextLook = os.clock() + LOOK_EVERY
        local reason
        found, reason = DapperShop.pick()
        if found then
            local gate = Toys.gateReason("Dapper Shop")
            if gate then
                found, reason = nil, "The shop is " .. gate
            end
        end
        status = found and ("Can buy " .. found.name) or reason
    end
    return found ~= nil
end

local function owned(item)
    if item.category == "Eggs" then
        return (GameModules.itemCount(item.type))
    end
    local bag, count = (GameModules.stats() or {}).Beequips, 0
    for _, list in ipairs(type(bag) == "table" and { bag.Storage or {}, bag.Inbox or {}, bag.Case or {} } or {}) do
        for _ in pairs(list) do
            count += 1
        end
    end
    return count
end

local function visit(job)
    local item = found
    local position = item and shopPosition(item.shop)
    if not position then
        trips:Fail(NAME)
        return
    end
    local arrived, why = Trip.go(job, position, NAME, 8)
    if not arrived then
        if why ~= "cancelled" then
            Logger.warn(("Dapper Bear Shop: could not get there (%s); next try in %d s"):format(tostring(why), trips:Fail(NAME)))
        end
        return
    end
    trips:Clear(NAME)
    while item and Runner.shouldContinue(job) do
        local before = owned(item)
        tried[item.key] = true
        Remotes.purchase(item.type, item.category, 1)
        local deadline = Pace.clock() + 4
        while owned(item) <= before and Pace.clock() < deadline do
            task.wait(0.25)
        end
        if owned(item) > before then
            Logger.success("Dapper Bear Shop: bought " .. item.name)
        else
            Logger.warn("Dapper Bear Shop: " .. item.name .. " did not arrive; not asking for it again")
        end
        item = DapperShop.pick()
    end
end

function DapperShop.status()
    return status
end

function DapperShop.init()
    for _, flag in ipairs({ "toys.dappershop", "toys.dapperitems", "hive.bqbuy", "hive.bqbuytypes", "hive.bqbuyquality" }) do
        Config.onChanged(flag, function()
            nextLook = 0
        end)
    end
    Runner.register({
        Name = "Dapper Bear Shop",
        Priority = 81,
        StuckWatch = true,
        TripPauseMax = 0, -- waits by itself
        Ready = ready,
        Run = function(job)
            busy = true
            local ok, err = pcall(visit, job)
            busy, found, nextLook = false, nil, 0
            if not ok then
                error(err, 0)
            end
        end,
    })
end

return DapperShop
