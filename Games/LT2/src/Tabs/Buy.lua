--[[
    Tabs/Buy.lua
    left   Auto Buy: what (a mini window by group, UI/ItemPicker), how many of each (slider and box, the same number) or a budget (Use All My Money fills it in), Purchase / Stop Purchasing,
           Purchase And Place (ghosts say where, UI/ArrangeView), a progress bar
    right  Options: Open Boxes, Truck Buy; Extras: Buy All Blueprints
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local ArrangeView = require("UI/ArrangeView")
local AutoBuy = require("Features/AutoBuy")
local Bar = require("UI/Bar")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local ItemPicker = require("UI/ItemPicker")
local Organiser = require("Features/Organiser")
local Phantom = require("Features/Phantom")
local Shop = require("Game/Shop")

local UNKNOWN = Vector3.new(2, 2, 2) -- studs, a box that was never on a shelf
local MOST = 1000 -- of each; with a budget there is no limit

return function(window)
    local tab = window:AddTab({ Name = "Auto Buy", Split = true })
    local card = tab:AddCard("Auto Buy")
    local picker
    local items = card:AddFeature({
        Text = "Items",
        Tooltip = "Everything the shops sell, by group. Choose as many as you like. Blueprints have their own button under Extras",
        Detail = function()
            local count, first = 0, nil
            for label, on in pairs(Config.get("buy.items")) do
                local item = on and Shop.byLabel(label)
                if item then
                    count, first = count + 1, item
                end
            end
            return count == 0 and "Choose" or count == 1 and first.title or count .. " chosen"
        end,
        Settings = function() end, -- its mini window is UI/ItemPicker
    })
    function items:Open()
        picker:Open()
    end
    Config.watch("buy.items", function()
        card:RefreshDetails()
    end)
    card:AddSwitch({ Text = "Use A Budget", Flag = "buy.bybudget", Tooltip = "Buys as many as your budget pays for, also more than 1,000. With several items chosen it buys the same number of each, and what is left over goes to the cheapest. Never more than the money you have" })
    local slider = card:AddSlider({ Text = "Amount Of Each", Flag = "buy.amount", Min = 1, Max = MOST, Step = 1 })
    local amount = card:AddTextbox({ Text = "Amount", Flag = "buy.amount", Numeric = true, Min = 1, Max = MOST, Wide = true })
    local budget = card:AddTextbox({ Text = "Budget $", Flag = "buy.budget", Numeric = true, Short = true, Min = 0, Max = 1e12, Wide = true, Placeholder = "100k" })
    local all = card:AddButton({
        Text = "Use All My Money",
        Tooltip = "Sets the budget to all the money you have right now",
        Callback = function()
            Config.set("buy.budget", AutoBuy.money())
        end,
    })
    Config.watch("buy.bybudget", function(on)
        slider.Frame.Visible, amount.Frame.Visible, budget.Frame.Visible = not on, not on, on
        all.Frame.Visible = on
    end)

    local function chosen()
        local list = {}
        for label, on in pairs(Config.get("buy.items")) do
            local item = on and Shop.byLabel(label)
            if item then
                table.insert(list, item)
            end
        end
        table.sort(list, function(a, b)
            return a.label < b.label
        end)
        return list
    end
    local function counts()
        return Config.get("buy.bybudget") and AutoBuy.share(chosen(), Config.get("buy.budget")) or Config.get("buy.amount")
    end
    local function free()
        if Config.get("opener.enabled") then
            window:Notify("Auto Buy", "Switch the Gift Opener off first, both need your character", 5)
            return false
        end
        if Phantom.busy() and not AutoBuy.running() and not Organiser.running() then
            window:Notify("Auto Buy", "Your character is busy with something else", 4)
            return false
        end
        if Organiser.running() then
            window:Notify("Auto Buy", "Your items are still being organised", 4)
            return false
        end
        return true
    end
    local function begin(items, amount, open, place)
        if not free() then
            return
        end
        if ArrangeView.mode == "buy" then
            ArrangeView.cancel()
        end
        Config.set("fly.enabled", false)
        local ok, why = AutoBuy.start(items, amount, { open = open, truck = Config.get("buy.fast"), place = place })
        if not ok then
            window:Notify("Auto Buy", why, 4)
        end
    end
    local total = card:AddLabel({ Text = "", Sub = true })
    local purchase = card:AddButton({
        Text = "Purchase",
        Kind = "primary",
        Tooltip = "Buys it with your money and puts it down in front of where you stand now. You go on as a phantom meanwhile; others see your real character in the shops",
        Callback = function()
            if AutoBuy.running() then
                AutoBuy.stop()
                return
            end
            begin(chosen(), counts(), Config.get("buy.open"))
        end,
    })
    local placing = card:AddButton({
        Text = "Purchase And Place (EXP)",
        Tooltip = "Shows where the boxes will lie before anything is bought. Press the ground to move them, use the stick on the right for small steps, set width and length, then press Buy. Works with a finger too",
        Callback = function()
            if AutoBuy.running() or not free() then
                return
            end
            local items, amount, open = chosen(), counts(), Config.get("buy.open")
            local wants, total = AutoBuy.wants(items, amount)
            if total == 0 then
                window:Notify("Auto Buy", #items == 0 and "Choose something to buy first" or "That budget does not pay for any of it", 4)
                return
            end
            local groups = {}
            for _, want in ipairs(wants) do
                table.insert(groups, { key = want.item.id, count = want.count, size = want.item.size or UNKNOWN })
            end
            local ok, why = ArrangeView.spot(groups, function(place)
                begin(items, amount, open, place)
            end)
            if not ok then
                window:Notify("Auto Buy", why, 4)
            end
        end,
    })
    local bar = Bar.new(card.Box, Create.nextOrder(), 74)
    AutoBuy.OnEnd = function(state, why)
        window:Notify("Auto Buy", ("%d of %d bought for $%s%s"):format(state.done, state.total, Shop.commas(state.spent), why and ". " .. why or ""), 8)
    end

    local options = tab:AddCard("Options", true)
    options:AddSwitch({
        Text = "Open Boxes",
        Flag = "buy.open",
        Tooltip = "Opens the boxes of axes and loose items once they are here, about 2 seconds each. Machines, furniture, vehicles and wires stay in their box: opening those means placing them",
    })
    options:AddSwitch({
        Text = "Truck Buy",
        Flag = "buy.fast",
        Tooltip = "Much faster for 4 things and more. Your character gets into an empty truck of yours by itself, empties whole shelves at once, parks it exactly where it stood and gets out. You walk on meanwhile. Without a free truck it goes by hand. You can also sit in one yourself",
    })

    local extras = tab:AddCard("Extras", true)
    extras:AddButton({
        Text = "Buy All Blueprints",
        Tooltip = "Buys every blueprint you do not have yet, one of each, and opens the boxes. Stop it with Stop Purchasing",
        Callback = function()
            local missing = Shop.blueprints()
            if AutoBuy.running() then
                window:Notify("Auto Buy", "Still buying", 3)
            elseif #missing == 0 then
                window:Notify("Auto Buy", "You already have every blueprint", 4)
            else
                begin(missing, 1, true)
            end
        end,
    })
    local blueprints = extras:AddLabel({ Text = "", Sub = true })

    local function sum()
        if Config.get("buy.bybudget") then
            local items = chosen()
            local _, count, cost = AutoBuy.share(items, Config.get("buy.budget"))
            return #items == 0 and "Nothing chosen" or ("%s %s for $%s"):format(Shop.commas(count), count == 1 and "item" or "items", Shop.commas(cost))
        end
        local count, cost, kinds = 0, 0, 0
        for _, item in ipairs(chosen()) do
            local each = Config.get("buy.amount")
            kinds, count, cost = kinds + 1, count + each, cost + each * item.price
        end
        return kinds == 0 and "Nothing chosen" or ("%d %s, %d in all, $%s"):format(kinds, kinds == 1 and "kind" or "kinds", count, Shop.commas(cost))
    end
    picker = ItemPicker.new(window, {
        Title = "Items",
        Items = Shop.list,
        Get = function()
            return Config.get("buy.items")
        end,
        Set = function(value)
            Config.set("buy.items", value)
        end,
        Sum = sum,
    })

    local looked = -math.huge
    local function refresh()
        if os.clock() - looked > 2 then
            looked = os.clock()
            local missing, all = Shop.blueprints()
            local cost = 0
            for _, item in ipairs(missing) do
                cost += item.price
            end
            blueprints:Set(all == 0 and "No blueprints on the shelves" or #missing == 0 and ("You have all %d"):format(all) or ("%d of %d missing, $%s"):format(#missing, all, Shop.commas(cost)))
        end
        local running, state = AutoBuy.running(), AutoBuy.state
        purchase:SetText(running and "Stop Purchasing" or "Purchase")
        placing.Frame.Visible = not running
        bar.Frame.Visible = running or state.total > 0
        if state.total > 0 then
            bar:Set(state.text, ("%d / %d"):format(state.done, state.total), state.done / state.total, not running and state.done >= state.total)
        end
        total:Set(sum())
    end
    refresh()
    tab:Loop("buy.state", 0.2, refresh)
end
