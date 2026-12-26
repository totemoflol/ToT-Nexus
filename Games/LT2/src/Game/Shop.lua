--[[
    Game/Shop.lua
    What the shops sell and where it lies. Read live 2026-12-25 (place 13822889):

      workspace.Stores.<store>       six stores with a Counter (part) and a cashier (a model with a Dialog); some have opening hours (Hours.Open / Close,
                                     minutes of the day)
      workspace.Stores.ShopItems     several folders of that name, one for each store: the goods on its shelves. Each is a model with BoxItemName, Type,
                                     Owner (somebody who is carrying it, let go of after a few seconds) and Main
      ReplicatedStorage.ClientItemInfo   name and price of every item
    Type "Blueprint" is bought once; the ones the player has (PlayerBlueprints) are not sold to them again, the cashier says nothing.

        Shop.goods() -> models      Shop.list() -> { { id, label, name, price, kind, size (of its box) } } sorted by label; what was seen once stays in it while the shelf is empty
        Shop.blueprints() -> the missing ones, how many there are      Shop.hasBlueprint(id)
        Shop.byLabel(label)    Shop.onShelf(id) -> model, store: a free one, or nil
        Shop.stores() -> { { model, counter, folder } }    Shop.hours(store) -> "07:00", "19:00", open now; or nil    Shop.isOpen(store)    Shop.storeName(store)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local World = require("Features/World")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shop = {}
local known = {} -- id -> { id, name, price, kind }
local labels = {} -- label -> id
local homes = {} -- ShopItems folder -> store

function Shop.main(model)
    local main = model:FindFirstChild("Main")
    return main and main:IsA("BasePart") and main or nil
end

function Shop.idOf(model)
    local name = model:FindFirstChild("BoxItemName") or model:FindFirstChild("PurchasedBoxItemName")
    return name and name:IsA("StringValue") and name.Value or nil
end

local function folders()
    local list, root = {}, Workspace:FindFirstChild("Stores")
    for _, child in ipairs(root and root:GetChildren() or {}) do
        if child.Name == "ShopItems" then
            table.insert(list, child)
        end
    end
    return list
end

function Shop.stores()
    local list, root = {}, Workspace:FindFirstChild("Stores")
    for _, child in ipairs(root and root:GetChildren() or {}) do
        local counter = child:FindFirstChild("Counter")
        if counter and counter:IsA("BasePart") then
            table.insert(list, { model = child, counter = counter })
        end
    end
    return list
end

-- A shelf folder belongs to the store whose counter is nearest to the middle of its goods.
local function storeOf(folder)
    if homes[folder] then
        return homes[folder]
    end
    local middle, count = Vector3.zero, 0
    for _, model in ipairs(folder:GetChildren()) do
        local main = Shop.main(model)
        if main then
            middle += main.Position
            count += 1
        end
    end
    local best, distance = nil, math.huge
    for _, store in ipairs(count > 0 and Shop.stores() or {}) do
        local away = (store.counter.Position - middle / count).Magnitude
        if away < distance then
            best, distance = store, away
        end
    end
    homes[folder] = best
    return best
end

function Shop.hasBlueprint(id)
    local folder = Players.LocalPlayer:FindFirstChild("PlayerBlueprints")
    return folder ~= nil and folder:FindFirstChild(id, true) ~= nil
end

local function commas(value)
    local text = tostring(math.floor(value))
    repeat
        local changed
        text, changed = text:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
    until changed == 0
    return text
end

local function look()
    local info = ReplicatedStorage:FindFirstChild("ClientItemInfo")
    for _, folder in ipairs(folders()) do
        for _, model in ipairs(folder:GetChildren()) do
            local id = Shop.idOf(model)
            if id and known[id] and not known[id].size then
                known[id].size = Shop.main(model) and Shop.main(model).Size
            end
            if id and not known[id] then
                local entry = info and info:FindFirstChild(id, true)
                local price, name = entry and entry:FindFirstChild("Price"), entry and entry:FindFirstChild("ItemName")
                local kind = model:FindFirstChild("Type")
                if price and tonumber(price.Value) then
                    known[id] = { id = id, name = name and name.Value or id, price = tonumber(price.Value), kind = kind and kind.Value or "", size = Shop.main(model) and Shop.main(model).Size }
                end
            end
        end
    end
end

function Shop.list()
    look()
    local list, times = {}, {}
    for _, item in pairs(known) do
        if item.kind ~= "Blueprint" then -- those have a button of their own: Shop.blueprints
            table.insert(list, item)
            times[item.name] = (times[item.name] or 0) + 1
        end
    end
    for _, item in ipairs(list) do -- several items share a name in the game: those show their own as well
        item.title = item.name .. (times[item.name] > 1 and " [" .. item.id .. "]" or "")
        item.label = ("%s  $%s"):format(item.title, commas(item.price))
        labels[item.label] = item.id
    end
    table.sort(list, function(a, b)
        return a.label:lower() < b.label:lower()
    end)
    return list
end

-- The blueprints on the shelves that the player lacks, and how many there are in all.
function Shop.blueprints()
    look()
    local list, all = {}, 0
    for _, item in pairs(known) do
        if item.kind == "Blueprint" then
            all += 1
            if not Shop.hasBlueprint(item.id) then
                table.insert(list, item)
            end
        end
    end
    table.sort(list, function(a, b)
        return a.name .. a.id < b.name .. b.id
    end)
    return list, all
end

function Shop.byLabel(label)
    if not labels[label] then
        Shop.list()
    end
    return known[labels[label]]
end

-- Everything unpaid in the shops.
function Shop.goods()
    local list = {}
    for _, folder in ipairs(folders()) do
        for _, model in ipairs(folder:GetChildren()) do
            if model:IsA("Model") then
                table.insert(list, model)
            end
        end
    end
    return list
end

-- Free: on nobody's hands but the player's own.
function Shop.onShelf(id, except)
    for _, folder in ipairs(folders()) do
        for _, model in ipairs(folder:GetChildren()) do
            if Shop.idOf(model) == id and not (except and except[model]) then
                local owner, main = model:FindFirstChild("Owner"), Shop.main(model)
                if main and not main.Anchored and (not owner or owner.Value == nil or owner.Value == Players.LocalPlayer) then
                    local store = storeOf(folder)
                    if store then
                        return model, store
                    end
                end
            end
        end
    end
    return nil
end

function Shop.hours(store)
    local hours = store.model:FindFirstChild("Hours")
    local from, to = hours and hours:FindFirstChild("Open"), hours and hours:FindFirstChild("Close")
    if not (from and to) then
        return nil
    end
    local function clock(minutes)
        return ("%02d:%02d"):format(minutes // 60, minutes % 60)
    end
    local now = World.clock() * 60
    return clock(from.Value), clock(to.Value), now >= from.Value and now < to.Value
end

function Shop.isOpen(store)
    local _, _, open = Shop.hours(store)
    return open ~= false
end

-- "FurnitureStore" -> "Furniture Store"
function Shop.storeName(store)
    return store.model.Name == "WoodRUs" and "Wood R Us" or (store.model.Name:gsub("(%l)(%u)", "%1 %2"))
end

Shop.commas = commas

return Shop
