-- SmartMacro.lua | Prestige macro that calculates every purchase
--
-- Rules read from the game's own modules (GameCalc, PlayerData):
--   * points = floor((floor(log3(CASH / 2M)) + 1) * bonus * run-time multiplier).
--     The cash held at that moment counts, not what was earned.
--   * prestiging is possible again 30 s after the last one, so short runs win:
--     ten minutes only give 1.5x the points.
--   * the server takes any number of purchases at once; nothing has to be waited for.
--   * generators make golden potatoes too, and pay far more per cash than click upgrades.
-- So: on every update from the server sell everything, put the cash into whatever
-- earns itself back before the run ends, keep the rest, prestige.
local Tato = getgenv().Tato
local Window = getgenv().Window
local RunService = game:GetService("RunService")

local Smart = {}
Tato.Smart = Smart

local COOLDOWN = 30        -- seconds between two prestiges (server rule)
local MIN_CASH = 2000000   -- below this a prestige gives nothing
local CLICK_EVERY = 0.055  -- the server counts about 14 clicks a second, however many are sent
local CLICKS = 14
local LN3 = math.log(3)
local PRICE_EVERY = 30     -- the sell prices are rolled again this often ...
local FAIR_GOLDEN = 80     -- ... golden between about 10 and 200: below this, waiting is the better bet

-- ---------------------------------------------------------------- pure maths

function Smart.basePoints(cash)
    if cash < MIN_CASH then return 0 end
    return math.floor(math.log(cash / MIN_CASH) / LN3) + 1
end

function Smart.runMultiplier(brackets, seconds)
    local best, from = 1, -1
    for _, b in ipairs(brackets or {}) do
        local min = b.MinSeconds or 0
        if min <= seconds and min > from then best, from = b.Multiplier or 1, min end
    end
    return best
end

function Smart.cost(item, owned, discount)
    return math.floor(item.BaseCost * item.CostMultiplier ^ owned * (1 - discount) + 0.5)
end

-- Is this the moment? Compares the points per second of prestiging now with the
-- next point step and with the next run-time bracket.
function Smart.shouldPrestige(seconds, cash, income, brackets)
    if seconds < COOLDOWN then return false end
    local base = Smart.basePoints(cash)
    if base < 1 then return false end
    local mult = Smart.runMultiplier(brackets, seconds)
    local rate = base * mult / seconds
    if income > 0 then
        local wait = (MIN_CASH * 3 ^ base - cash) / income
        if (base + 1) * mult / (seconds + wait) > rate then return false end
    end
    for _, b in ipairs(brackets or {}) do
        local min = b.MinSeconds or 0
        if min > seconds and base * (b.Multiplier or 1) / min > rate then return false end
    end
    return true
end

-- Keep the golden potatoes for the next price? Only when nothing is left to buy with
-- them and the new price comes well before the prestige.
function Smart.holdGolden(price, untilPrice, untilPrestige)
    return price < FAIR_GOLDEN and untilPrice > 0 and untilPrice < untilPrestige - 1.5
end

-- What to buy with `cash`. `s` = { cash, owned (id -> count), levels (id -> level),
-- free (generator slots), discount, left (seconds until the prestige), genValue
-- (cash per second for one unit of production), clickValue (the same for one unit of
-- click power), income, golden (share of the income from golden potatoes), rate
-- (golden per potato) }. Changes `s` and returns the list of actions.
function Smart.plan(s, generators, upgrades, limit)
    local actions = {}
    while #actions < (limit or 60) do
        -- the weakest generator of this run makes room when every slot is taken
        local weakest
        if s.free < 1 then
            for _, g in ipairs(generators) do
                if (s.owned[g.Id] or 0) > 0
                    and (not weakest or g.BaseProduction < weakest.BaseProduction) then
                    weakest = g
                end
            end
        end

        local best, bestScore, bestCost, isGenerator
        local function consider(item, owned, gain, generator)
            if gain <= 0 then return end
            local cost = Smart.cost(item, owned, s.discount)
            if cost > s.cash or gain * s.left <= cost then return end
            local score = gain * math.sqrt(gain / math.max(cost, 1))
            if not bestScore or score > bestScore then
                best, bestScore, bestCost, isGenerator = item, score, cost, generator
            end
        end

        if s.free >= 1 or weakest then
            local lost = weakest and weakest.BaseProduction or 0
            for _, g in ipairs(generators) do
                local owned = s.owned[g.Id] or 0
                if owned < (g.MaxOwned or 100) and g.BaseProduction > lost then
                    consider(g, owned, (g.BaseProduction - lost) * s.genValue, true)
                end
            end
        end
        for _, u in ipairs(upgrades) do
            local level = s.levels[u.Id] or 0
            if level < (u.MaxLevel or 0) then
                local gain = (u.ClickFlatBonus or 0) * s.clickValue
                if u.GoldenConversionBonus and s.rate > 0 then
                    gain = gain + s.income * s.golden * u.GoldenConversionBonus * s.goldenFactor / s.rate
                end
                consider(u, level, gain, false)
            end
        end
        if not best then break end

        if isGenerator then
            if s.free < 1 then
                actions[#actions + 1] = { "DeleteGenerator", weakest.Id, 0 }
                s.owned[weakest.Id] = s.owned[weakest.Id] - 1
                s.income = s.income - weakest.BaseProduction * s.genValue
                s.free = s.free + 1
            end
            s.owned[best.Id] = (s.owned[best.Id] or 0) + 1
            s.free = s.free - 1
            s.income = s.income + best.BaseProduction * s.genValue
            actions[#actions + 1] = { "PurchaseGenerator", best.Id, bestCost }
        else
            s.levels[best.Id] = (s.levels[best.Id] or 0) + 1
            s.income = s.income + (best.ClickFlatBonus or 0) * s.clickValue
            if best.GoldenConversionBonus and s.rate > 0 then
                local more = best.GoldenConversionBonus * s.goldenFactor
                s.income = s.income * (1 + s.golden * more / s.rate)
                s.rate = s.rate + more
            end
            actions[#actions + 1] = { "PurchaseClickUpgrade", best.Id, bestCost }
        end
        s.cash = s.cash - bestCost
    end
    return actions
end

-- Is a prestige upgrade worth its points? `base` and `bonus` = the two factors of a
-- run's points, `runs` = how many runs it has to earn itself back in.
function Smart.worthUpgrading(upgrade, level, cost, base, bonus, runs)
    local gain = 0
    if upgrade.PrestigePointBonus then
        gain = base * upgrade.PrestigePointBonus
    elseif upgrade.GeneratorPercentBonus then
        local step = upgrade.GeneratorPercentBonus
        gain = bonus * math.log((1 + step * (level + 1)) / (1 + step * level)) / LN3
    end
    return gain * runs > cost
end


-- ---------------------------------------------------------------- the game's data

local function loadGame()
    local modules = game:GetService("ReplicatedStorage"):WaitForChild("Modules", 10)
    local config = modules and require(modules:WaitForChild("GameConfig", 10))
    if type(config) ~= "table" or not config.Generators or not config.ClickUpgrades then
        return nil
    end
    local data = { config = config, generators = {}, upgrades = {}, prestige = config.PrestigeUpgrades or {} }
    for _, g in ipairs(config.Generators) do
        -- only what a prestige takes away anyway: magic, cosmic and item generators stay untouched
        if g.BaseProduction and (g.CostType or "Cash") == "Cash" then
            data.generators[#data.generators + 1] = g
        end
    end
    for _, u in ipairs(config.ClickUpgrades) do
        if (u.CostType or "Cash") == "Cash" and (u.ClickFlatBonus or u.GoldenConversionBonus) then
            data.upgrades[#data.upgrades + 1] = u
        end
    end
    return data
end

-- ---------------------------------------------------------------- the macro

local options = { potions = false, upgrades = false }
local status -- the label

local function say(text)
    if status then pcall(function() status:Set(text) end) end
end

local function run(alive)
    local data = loadGame()
    if not data then
        say("The game's price list could not be read. Use the Versatile Macro.")
        while alive() do task.wait(1) end
        return
    end
    local remotes = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
    local connections = {}
    local function fire(name, ...) remotes[name]:FireServer(...) end

    local full = remotes.GetPlayerData:InvokeServer()
    local stats, prices = full.Stats, full.SellPrices
    local owned, levels, other = {}, {}, 0 -- as the server last said
    local discount, roundTrip = 0, 0.3
    do
        local asked = os.clock()
        local ok, cost = Tato.invoke("GetGeneratorCost", "the_final_spud")
        roundTrip = os.clock() - asked
        cost = ok and Tato.extractCost(cost)
        for _, g in ipairs(data.generators) do
            if g.Id == "the_final_spud" and cost then
                local list = g.BaseCost * g.CostMultiplier ^ (full.Generators[g.Id] or 0)
                discount = math.clamp(1 - cost / list, 0, 0.5)
            end
        end
    end

    local mine = {}
    for _, g in ipairs(data.generators) do mine[g.Id] = true end
    local slots = data.config.GeneratorSlots.DefaultSlots + (stats.GeneratorSlotsUnlocked or 0)
        + (full.PermBoostGeneratorSlots or 0)

    local function readOwned(message)
        if message.Generators then
            owned, other = {}, 0
            for id, count in pairs(message.Generators) do
                if mine[id] then owned[id] = count else other = other + count end
            end
        end
        if message.ClickUpgrades then
            levels = {}
            for id, level in pairs(message.ClickUpgrades) do levels[id] = level end
        end
    end
    readOwned(full)

    local breakdown = stats.PrestigePointsBreakdown or {}
    local started = os.clock() - (breakdown.RunTimeSeconds or 0)
    local lastPrestige = -math.huge -- when prestiging was accepted last (this session)
    -- how long the server's numbers may still lack what was just sent
    local window = math.clamp(roundTrip + 0.1, 0.2, 0.8)
    local sent = {} -- { time, potatoes, golden, spent beyond the sale }
    local pending = {} -- purchases the server's counts do not show yet: { time, action }
    local priceSince, lastStep, lastAnswer = nil, 0, 0
    local genRate, goldenRate, income = nil, nil, 0
    local earned, runs, begun, finished, lastPoints = 0, 0, os.clock(), os.clock(), 0
    local ending, lastTry, lastSay = false, 0, 0
    local lastPotion = getgenv().ToTIdlePotatoPotion or -math.huge -- also from before a restart

    local function reset()
        owned, levels, sent, pending = {}, {}, {}, {}
        started, lastPrestige, ending = os.clock(), os.clock(), false
    end

    local function buyPrestigeUpgrades(points)
        -- `stats` is still from the moment before the prestige
        local b = stats.PrestigePointsBreakdown or {}
        local base, bonus = b.BasePoints or 0, b.BonusMultiplier or 1
        local cap = math.max(0, (stats.AscensionCost or 0) - points)
        local perRun = math.max(1, lastPoints)
        local toGo = cap / perRun -- runs until the next ascension takes them away again
        local have = full.PrestigeUpgrades or {}
        for _, u in ipairs(data.prestige) do
            for _ = 1, 30 do
                local level = have[u.Id] or 0
                local cost = Smart.cost(u, level, 0)
                if level >= u.MaxLevel or cost > points
                    or not Smart.worthUpgrading(u, level, cost, base, bonus, toGo * 0.8) then
                    break
                end
                fire("PurchasePrestigeUpgrade", u.Id)
                have[u.Id] = level + 1
                points = points - cost
            end
        end
    end

    local function step()
        local now = os.clock()
        local seconds = now - started
        while sent[1] and now - sent[1].time > window do table.remove(sent, 1) end
        local sentPotatoes, sentGolden, spent = 0, 0, 0
        local owned, levels = table.clone(owned), table.clone(levels) -- plus what is on its way
        for _, s in ipairs(sent) do
            sentPotatoes = sentPotatoes + s.potatoes
            sentGolden = sentGolden + s.golden
            spent = spent + s.spent
        end
        for _, p in ipairs(pending) do
            local a = p[2]
            if a[1] == "PurchaseGenerator" then
                owned[a[2]] = (owned[a[2]] or 0) + 1
            elseif a[1] == "DeleteGenerator" then
                owned[a[2]] = math.max(0, (owned[a[2]] or 0) - 1)
            else
                levels[a[2]] = (levels[a[2]] or 0) + 1
            end
        end

        local sell = { time = now, spent = 0,
            potatoes = math.max(0, (stats.Potatoes or 0) - sentPotatoes),
            golden = math.max(0, (stats.GoldenPotatoes or 0) - sentGolden) }
        local potatoPrice, goldenPrice = prices.Potato or 1, prices.Golden or 10
        local sale = sell.potatoes * potatoPrice + sell.golden * goldenPrice
        local cash = math.max(0, (stats.Cash or 0) - spent) + sale
        local sold = false
        local function sellNow()
            sold = true
            if sell.potatoes >= 1 then fire("SellPotatoes", sell.potatoes) end
            if sell.golden >= 1 then fire("SellGoldenPotatoes", sell.golden) end
        end

        -- what one unit of production is worth, from what the server reports
        local production, used = 0, other
        for _, g in ipairs(data.generators) do
            local count = owned[g.Id] or 0
            production = production + g.BaseProduction * count
            used = used + count
        end
        local clickPower = 1
        for _, u in ipairs(data.upgrades) do
            clickPower = clickPower + (u.ClickFlatBonus or 0) * (levels[u.Id] or 0)
        end
        local clickRate = (stats.PotatoesPerClick or 0) / clickPower
        if (stats.TotalPotatoesEarned or 0) > 0 and (stats.TotalGoldenPotatoesEarned or 0) > 0 then
            goldenRate = stats.TotalGoldenPotatoesEarned / stats.TotalPotatoesEarned
        end
        local rate = goldenRate or 0.01
        local perPotato = potatoPrice + rate * goldenPrice
        local genValue = (genRate or clickRate) * perPotato
        local clickValue = clickRate * CLICKS * perPotato
        income = production * genValue + clickPower * clickValue

        local readyIn = COOLDOWN - (now - lastPrestige)
        if readyIn <= 0 and Smart.shouldPrestige(math.max(seconds, COOLDOWN), cash, income, data.config.RunDurationMultiplier) then
            if now - lastTry >= 0.2 then
                ending, lastTry = true, now
                sellNow()
                fire("PerformPrestige")
            end
        else
            local left = COOLDOWN - seconds
            if left <= 0 then
                -- slow accounts: long enough for the next point step, 15 to 60 s
                left = math.clamp((MIN_CASH * 3 ^ Smart.basePoints(cash) - cash) / math.max(income, 1), 15, 60)
            else
                left = math.max(0, left - window) -- the money has to be back before the prestige
            end
            if not (ending and now - lastTry < 1) then
                local actions = Smart.plan({
                    cash = cash, owned = owned, levels = levels, free = slots - used,
                    discount = discount, left = left, genValue = genValue, clickValue = clickValue,
                    income = income, golden = rate * goldenPrice / perPotato, rate = rate,
                    goldenFactor = full.OwnedGamepasses and full.OwnedGamepasses.double_golden and 2 or 1,
                }, data.generators, data.upgrades, 25)
                if #actions == 0 and priceSince and Smart.holdGolden(goldenPrice,
                    priceSince + PRICE_EVERY - now, started + COOLDOWN - now) then
                    sell.golden = 0
                end
                sellNow()
                local total = 0
                for _, a in ipairs(actions) do
                    pending[#pending + 1] = { now, a }
                    fire(a[1], a[2])
                    total = total + a[3]
                end
                sell.spent = math.max(0, total - sale)
            end
        end
        if sold and (sell.potatoes > 0 or sell.golden > 0 or sell.spent > 0) then sent[#sent + 1] = sell end

        if now - lastSay >= 0.5 then
            lastSay = now
            local minutes = (finished - begun) / 60 -- finished runs only
            say(("Run %d: %d s, about %d points\nLast run: %d points\nPer minute: %d (%d points in %d min)"):format(
                runs + 1, math.floor(seconds), stats.PotentialPrestigePoints or 0, lastPoints,
                minutes > 0.4 and math.floor(earned / minutes) or 0, earned, math.floor(minutes)))
        end
    end

    -- The server answers every purchase with a message holding all counts. Each count
    -- that moved confirms that many orders. After a burst the answers trickle in late (each is
    -- the whole save), so orders only count as refused once the answers have stopped.
    local function confirm(name, before, after)
        for id, count in pairs(after) do
            local moved = count - (before[id] or 0)
            local action = name or (moved > 0 and "PurchaseGenerator" or "DeleteGenerator")
            for _ = 1, math.abs(moved) do
                for i, p in ipairs(pending) do
                    if p[2][1] == action and p[2][2] == id then
                        -- answered in order: whatever was sent before it was refused
                        for _ = 1, i do table.remove(pending, 1) end
                        break
                    end
                end
            end
        end
    end
    local function settle(message)
        if message.Generators and message.ClickUpgrades then
            local ownedBefore, levelsBefore = owned, levels
            lastAnswer = os.clock()
            readOwned(message)
            confirm(nil, ownedBefore, owned)
            confirm("PurchaseClickUpgrade", levelsBefore, levels)
        end
        local now = os.clock()
        while pending[1] and now - pending[1][1] > window
            and (now - lastAnswer > window or now - pending[1][1] > 3) do
            table.remove(pending, 1)
        end
    end

    connections[1] = remotes.DataUpdated.OnClientEvent:Connect(function(message)
        if type(message) ~= "table" then return end
        if message.SellPrices then
            if message.SellPrices.Golden ~= prices.Golden then priceSince = os.clock() end
            prices = message.SellPrices
        end
        if message.PrestigeUpgrades then full.PrestigeUpgrades = message.PrestigeUpgrades end
        if message.Stats and message.Generators then
            -- counts and production from the same message: the real rate per unit
            local production = 0
            for _, g in ipairs(data.generators) do
                production = production + g.BaseProduction * (message.Generators[g.Id] or 0)
            end
            if production > 0 and (message.Stats.PotatoesPerSecond or 0) > 0 then
                genRate = message.Stats.PotatoesPerSecond / production
            end
        end
        if message.Stats then
            settle(message)
            stats = message.Stats
            if not message.Generators and os.clock() - lastStep >= 0.07 then
                lastStep = os.clock()
                local ok, err = pcall(step)
                if not ok then warn("[ToT Hub] Smart Macro: " .. tostring(err)) end
            end
        end
    end)
    connections[2] = remotes.PrestigeComplete.OnClientEvent:Connect(function(result)
        local points = type(result) == "table" and result.PointsGained or 0
        reset()
        -- the first run was already going before the macro started: not counted
        if runs > 0 then earned = earned + points else begun = os.clock() end
        lastPoints, runs, finished = points, runs + 1, os.clock()
        if options.upgrades and type(result) == "table" then
            pcall(buyPrestigeUpgrades, result.TotalPoints or 0)
        end
        if options.potions and os.clock() - lastPotion >= 298 then
            lastPotion = os.clock()
            getgenv().ToTIdlePotatoPotion = lastPotion
            fire("UsePotion", "potion_production")
            fire("UsePotion", "potion_golden")
        end
    end)
    connections[3] = remotes.Error.OnClientEvent:Connect(function(text)
        local wait = tostring(text):match("Please wait (%d+)s before prestiging")
        if wait and tonumber(wait) > 1 then
            lastPrestige = os.clock() - COOLDOWN + tonumber(wait) - 0.5
            ending = false
        end
    end)
    Smart.stats = function()
        return { runs = runs, earned = earned, minutes = (finished - begun) / 60, last = lastPoints,
            seconds = os.clock() - started, income = income, owned = owned, genRate = genRate,
            goldenRate = goldenRate, discount = discount, slots = slots, other = other }
    end

    local lastClick = 0
    while alive() do
        if os.clock() - lastClick >= CLICK_EVERY then
            lastClick = os.clock()
            fire("PerformClick")
        end
        RunService.Heartbeat:Wait()
    end
    for _, c in ipairs(connections) do c:Disconnect() end
    say("Off")
end

-- ---------------------------------------------------------------- the tab

local Tab = Window:CreateTab("Smart Macro", "zap")
Tab:CreateSection("Smart Macro")
Tab:CreateParagraph({
    Title = "Prestige points, as fast as the game allows",
    Content = "Sells everything, buys only what earns itself back in time and prestiges as soon as it pays. Turn the other macros and Auto Prestige off first.",
})

Smart.toggle = Tab:CreateToggle({
    Name = "Smart Macro",
    CurrentValue = false,
    Flag = "SmartMacro",
    Callback = Tato.loop(run),
})
Tato.registerToggle("SmartMacro", Smart.toggle)

status = Tab:CreateParagraph({ Title = "Status", Content = "Off" })
do
    local paragraph = status
    status = { Set = function(_, text) paragraph:Set({ Title = "Status", Content = text }) end }
end

Tab:CreateSection("Extras (these spend things)")
Tab:CreateToggle({
    Name = "Use Potions (Production + Golden, one each per 5 min)",
    CurrentValue = false,
    Flag = "SmartMacroPotions",
    Callback = function(state) options.potions = state end,
})
Tab:CreateToggle({
    Name = "Buy Prestige Upgrades That Pay Off Before Ascending",
    CurrentValue = false,
    Flag = "SmartMacroUpgrades",
    Callback = function(state) options.upgrades = state end,
})

print("Smart Macro Loaded V1.30")
