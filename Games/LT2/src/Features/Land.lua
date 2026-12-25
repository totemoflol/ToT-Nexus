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
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EACH_WAY = 2 -- squares from the middle
local ANSWER = 5 -- s for the game to hand it over
local PAUSE = 0.3 -- s between two squares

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

-- The next one: beside a square that is there, nearest to the middle.
local function nextSquare(plot)
    local there = squares(plot)
    local best, distance = nil, math.huge
    for x = -EACH_WAY, EACH_WAY do
        for z = -EACH_WAY, EACH_WAY do
            local beside = there[("%d,%d"):format(x - 1, z)] or there[("%d,%d"):format(x + 1, z)] or there[("%d,%d"):format(x, z - 1)]
                or there[("%d,%d"):format(x, z + 1)]
            if beside and not there[("%d,%d"):format(x, z)] and x * x + z * z < distance then
                best, distance = { x = x, z = z, key = ("%d,%d"):format(x, z) }, x * x + z * z
            end
        end
    end
    return best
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

function Land.max(report)
    local plot, bought = Land.plot(), 0
    if not plot then
        return 0, "Get land first"
    elseif not nextSquare(plot) then
        return 0, "You have all of it already"
    end
    local why = notNow()
    if why then
        return 0, why
    end
    local ok, problem = shopping(function(remotes)
        while true do
            local square = nextSquare(plot)
            if not square then
                return true
            elseif plot.owner.Value ~= Players.LocalPlayer or notNow() then
                return false, notNow() or "The land is not yours any more"
            end
            local size = plot.origin.Size
            remotes.ClientExpandedProperty:FireServer(plot.model, plot.origin.CFrame * CFrame.new(square.x * size.X, 0, square.z * size.Z))
            local came = waitFor(function()
                return squares(plot)[square.key] == true
            end)
            if not came then
                return false, "The game did not sell the next one. Not enough money?"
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
