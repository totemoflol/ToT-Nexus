--[[
    Tabs/Buy.lua
    left   Auto Buy: what (several), Unselect All, how many of each (slider and box, the same number), Purchase / Stop Purchasing, a progress bar
    right  Options: Open Boxes, Truck Buy
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local AutoBuy = require("Features/AutoBuy")
local Bar = require("UI/Bar")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Shop = require("Game/Shop")

local MOST = 200 -- of each

return function(window)
    local tab = window:AddTab({ Name = "Auto Buy", Split = true })
    local card = tab:AddCard("Auto Buy")
    card:AddDropdown({
        Text = "Items",
        Flag = "buy.items",
        Multi = true,
        Wide = true,
        Options = function()
            local labels = {}
            for _, item in ipairs(Shop.list()) do
                table.insert(labels, item.label)
            end
            return labels
        end,
        Tooltip = "Everything the shops sell, with its price. Choose as many as you like. Blueprints you already have are left out, the shop does not sell them twice",
    })
    card:AddButton({
        Text = "Unselect All",
        Callback = function()
            Config.set("buy.items", {})
        end,
    })
    card:AddSlider({ Text = "Amount Of Each", Flag = "buy.amount", Min = 1, Max = MOST, Step = 1 })
    card:AddTextbox({ Text = "Amount", Flag = "buy.amount", Numeric = true, Min = 1, Max = MOST, Wide = true })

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
            if Config.get("opener.enabled") then
                window:Notify("Auto Buy", "Switch the Gift Opener off first, both need your character", 5)
                return
            end
            Config.set("fly.enabled", false)
            local ok, why = AutoBuy.start(chosen(), Config.get("buy.amount"), { open = Config.get("buy.open"), truck = Config.get("buy.truck") })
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
        Flag = "buy.truck",
        Tooltip = "Sit in the driver's seat of your own empty truck, parked away from other loads and loose items, then press Purchase. The truck empties the whole shelf at once instead of box after box and comes back to where it stood. The boxes land beside it",
    })

    local function refresh()
        local running, state = AutoBuy.running(), AutoBuy.state
        purchase:SetText(running and "Stop Purchasing" or "Purchase")
        bar.Frame.Visible = running or state.total > 0
        if state.total > 0 then
            bar:Set(state.text, ("%d / %d"):format(state.done, state.total), state.done / state.total, not running and state.done >= state.total)
        end
        local count, cost, kinds = 0, 0, 0
        for _, item in ipairs(chosen()) do
            local each = item.kind == "Blueprint" and 1 or Config.get("buy.amount")
            kinds, count, cost = kinds + 1, count + each, cost + each * item.price
        end
        total:Set(kinds == 0 and "Nothing chosen" or ("%d %s, %d in all, $%s"):format(kinds, kinds == 1 and "kind" or "kinds", count, Shop.commas(cost)))
    end
    refresh()
    tab:Loop("buy.state", 0.2, refresh)
end
