--[[
    Features/Land.lua
    Get Land and Max Land (Property tab), with the player's own money: the same calls the land shop's window makes. The game names the price
    and takes it; what it does not sell does not appear, and buying ends there.

    Read live 2026-12-25 (PlayerGui.PropertyPurchasingGUI): workspace.Properties.<plot> has Owner and OriginSquare (40 x 40); every extension is another
    "Square" on its grid, two each way, so 25 in all. ReplicatedStorage.PropertyPurchasing: SetPropertyPurchasingValue:InvokeServer(true / false) round it,
    ClientPurchasedProperty:FireServer(plot, camera position), ClientExpandedProperty:FireServer(plot, CFrame of the new square). The shop only sells
    to somebody who has loaded a save slot, and nothing is bought while the game saves or loads.

        Land.plot() -> the player's plot or nil    Land.count() -> squares owned, of how many
        Land.get() -> true, or false and why       Land.max(report) -> bought, why it ended (nil: all there)
        Land.open() -> the squares not owned yet: { key, frame (its CFrame), beside (next to an owned one: can be bought now) }
        Land.expand(key) -> true, or false and why
        Land.price(count) -> what the next square costs with `count` owned, and whether that was seen     Land.money()

    Price: asked of the shop live on 2026-12-25 with 25 squares owned: 75,000, so 3,000 for each square owned (that it is so with fewer is
    worked out, not seen). What a purchase really took is remembered (SEEN_FILE) and shown from then on. The game once had a "free land exploit": when a square
    comes and no money goes, buying stops at once.
]]

local _require = ... -- module loader passed in by Main.lua (see Main.lua)

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EACH_WAY = 2 -- squares from the middle
local ANSWER = 5 -- s for the game to hand it over
local PAUSE = 0.3 -- s between two squares

local EACH = 3000 -- for every square owned
local SEEN_FILE = "ToTHub/lumber-land-prices.json"

local Land = { MAX = (2 * EACH_WAY + 1) ^ 2 }
local busy = false

local function plots()
    local list = {}
    local folder = Workspace:FindFirstChild("Properties")
    for _, plot in ipairs(folder and folder:GetChildren() or {}) do
        local owner, origin = plot:FindFirstChild("Owner"), plot:FindFirstChild("OriginSquare")
        if owner and owner:IsA("ObjectValue") and origin and origin:IsA("BasePart") then
            table.insert(list, { model = plot, owner = owner, origin = origin })
        end
    end
    return list
end

function Land.plot()
    for _, plot in ipairs(plots()) do
        if plot.owner.Value == Players.LocalPlayer then
            return plot
        end
    end
    return nil
end

-- { ["x,z"] = true } of the squares that are there
local function squares(plot)
    local there, count = {}, 0
    for _, part in ipairs(plot.model:GetChildren()) do
        if part:IsA("BasePart") then
            local at = plot.origin.CFrame:PointToObjectSpace(part.Position)
            local key = ("%d,%d"):format(math.round(at.X / plot.origin.Size.X), math.round(at.Z / plot.origin.Size.Z))
            if not there[key] then
                there[key] = true
                count += 1
            end
        end
    end
    return there, count
end

function Land.count()
    local plot = Land.plot()
    if not plot then
        return 0, Land.MAX
    end
    local _, count = squares(plot)
    return count, Land.MAX
end

-- Money and prices -----------------------------------------------------------------------------------------------------

function Land.money()
    local stats = Players.LocalPlayer:FindFirstChild("leaderstats")
    local money = stats and stats:FindFirstChild("Money")
    return money and tonumber(money.Value) or 0
end

local seen = nil -- ["squares owned"] = what the next one took
local function prices()
    if not seen then
        local ok, data = pcall(function()
            return HttpService:JSONDecode(readfile(SEEN_FILE))
        end)
        seen = ok and type(data) == "table" and data or {}
    end
    return seen
end

function Land.price(count)
    local known = tonumber(prices()[tostring(count)])
    return known or count * EACH, known ~= nil
end

function Land.priceOfAll()
    local count, total = Land.count(), 0
    for number = count, Land.MAX - 1 do
        total += Land.price(number)
    end
    return total
end

function Land.open(plot)
    plot = plot or Land.plot()
    if not plot then
        return {}
    end
    local there, list, size = squares(plot), {}, plot.origin.Size
    for x = -EACH_WAY, EACH_WAY do
        for z = -EACH_WAY, EACH_WAY do
            local key = ("%d,%d"):format(x, z)
            if not there[key] then
                local beside = there[("%d,%d"):format(x - 1, z)] or there[("%d,%d"):format(x + 1, z)] or there[("%d,%d"):format(x, z - 1)]
                    or there[("%d,%d"):format(x, z + 1)]
                table.insert(list, {
                    key = key, beside = beside == true, away = x * x + z * z,
                    frame = plot.origin.CFrame * CFrame.new(x * size.X, 0, z * size.Z),
                })
            end
        end
    end
    table.sort(list, function(a, b)
        return a.away < b.away
    end)
    return list
end

local function value(name)
    local object = Players.LocalPlayer:FindFirstChild(name)
    return object and object:IsA("ValueBase") and object.Value or nil
end

local function notNow()
    local slot = value("CurrentSaveSlot")
    if value("CurrentlySavingOrLoading") then
        return "The game is saving or loading, try again in a moment"
    elseif type(slot) == "number" and slot < 1 then
        return "Load a save slot first, the land shop asks for that too"
    end
    return nil
end

local function waitFor(done)
    local deadline = os.clock() + ANSWER
    repeat
        task.wait(0.1)
    until done() or os.clock() > deadline
    return done()
end

-- Runs `act` the way the shop does it: announced to the game, and taken back whatever happens.
local function shopping(act)
    local remotes = ReplicatedStorage:FindFirstChild("PropertyPurchasing")
    local announce = remotes and remotes:FindFirstChild("SetPropertyPurchasingValue")
    if not announce then
        return false, "The game's land shop was not found"
    elseif busy then
        return false, "Already buying"
    end
    busy = true
    local ok, first, second = pcall(function()
        announce:InvokeServer(true)
        return act(remotes)
    end)
    pcall(announce.InvokeServer, announce, false)
    busy = false
    if not ok then
        return false, tostring(first)
    end
    return first, second
end

function Land.get()
    if Land.plot() then
        return false, "You have land already"
    end
    local why = notNow()
    if why then
        return false, why
    end
    local character = Players.LocalPlayer.Character
    local here = character and character:GetPivot().Position or Vector3.zero
    local best, distance = nil, math.huge
    for _, plot in ipairs(plots()) do
        local away = (plot.origin.Position - here).Magnitude
        if plot.owner.Value == nil and away < distance then
            best, distance = plot, away
        end
    end
    if not best then
        return false, "No free plot in this server"
    end
    return shopping(function(remotes)
        remotes.ClientPurchasedProperty:FireServer(best.model, Workspace.CurrentCamera.CFrame.Position)
        if waitFor(Land.plot) then
            return true
        end
        return false, "The game did not hand it over. Not enough money?"
    end)
end

local function buy(remotes, plot, square)
    local why = notNow()
    if why then
        return false, why
    elseif plot.owner.Value ~= Players.LocalPlayer then
        return false, "The land is not yours any more"
    end
    local _, count = squares(plot)
    local before = Land.money()
    if before < Land.price(count) then
        return false, "Not enough money"
    end
    remotes.ClientExpandedProperty:FireServer(plot.model, square.frame)
    if not waitFor(function()
        return squares(plot)[square.key] == true
    end) then
        return false, "The game did not sell it. Try it at the land shop once"
    end
    if not waitFor(function()
        return Land.money() < before
    end) then
        return false, "The land came but no money was taken. Stopped, that is not how it should be"
    end
    prices()[tostring(count)] = before - Land.money()
    pcall(writefile, SEEN_FILE, HttpService:JSONEncode(prices()))
    return true
end

function Land.expand(key)
    local plot = Land.plot()
    if not plot then
        return false, "Get land first"
    end
    for _, square in ipairs(Land.open(plot)) do
        if square.key == key then
            if not square.beside then
                return false, "Buy one next to your land first"
            end
            return shopping(function(remotes)
                return buy(remotes, plot, square)
            end)
        end
    end
    return false, "You have that one"
end

function Land.max(report)
    local plot, bought = Land.plot(), 0
    if not plot then
        return 0, "Get land first"
    elseif #Land.open(plot) == 0 then
        return 0, "You have all of it already"
    end
    local ok, problem = shopping(function(remotes)
        while true do
            local square = nil
            for _, each in ipairs(Land.open(plot)) do
                if each.beside then
                    square = each
                    break
                end
            end
            if not square then
                return true
            end
            local done, why = buy(remotes, plot, square)
            if not done then
                return false, why
            end
            bought += 1
            if report then
                report(bought)
            end
            task.wait(PAUSE)
        end
    end)
    return bought, not ok and problem or nil
end

return Land
