-- SellTab.lua | Auto Sell
local Tato = getgenv().Tato
local Window = getgenv().Window

local SellTab = Window:CreateTab("Sell", Tato.Icon)
Tato.header(SellTab, "Auto Sell")

local Amount, Delay = 1, 1

SellTab:CreateInput({
    Name = "Amount Of Gold Potatoes",
    CurrentValue = "",
    PlaceholderText = "Enter Amount",
    RemoveTextAfterFocusLost = false,
    Flag = "AmountInput",
    Callback = function(v) Amount = tonumber(v) or 0 end,
})

SellTab:CreateInput({
    Name = "Delay (seconds)",
    CurrentValue = "",
    PlaceholderText = "Enter Delay",
    RemoveTextAfterFocusLost = false,
    Flag = "DelayInput",
    Callback = function(v) Delay = tonumber(v) or 0 end,
})

SellTab:CreateToggle({
    Name = "Auto Sell",
    CurrentValue = false,
    Flag = "AutoSellToggle",
    Callback = Tato.loop(function()
        Tato.fire("SellGoldenPotatoes", Amount)
        task.wait(Delay)
    end),
})

-- Sell all: the exact amounts come from the server's own messages (Tato.stats)
SellTab:CreateSection("Sell All")

local sellGold, sellPotatoes = false, false

local AutoSellGoldenToggle = SellTab:CreateToggle({
    Name = "Auto Sell Golden Potatoes",
    CurrentValue = false,
    Flag = "AutoSellGolden",
    Callback = function(state) sellGold = state end,
})
Tato.registerToggle("AutoSellGolden", AutoSellGoldenToggle)

local AutoSellPotatoesToggle = SellTab:CreateToggle({
    Name = "Auto Sell Potatoes",
    CurrentValue = false,
    Flag = "AutoSellPotatoes",
    Callback = function(state) sellPotatoes = state end,
})
Tato.registerToggle("AutoSellPotatoes", AutoSellPotatoesToggle)

task.spawn(function()
    while Tato.current() do
        local fired = false

        if sellGold then
            local gold = Tato.stats().GoldenPotatoes or 0
            if gold >= 1 then
                Tato.fire("SellGoldenPotatoes", gold)
                fired = true
            end
        end

        if sellPotatoes then
            local potatoes = Tato.stats().Potatoes or 0
            if potatoes >= 1 then
                Tato.fire("SellPotatoes", potatoes)
                fired = true
            end
        end

        task.wait(fired and 0.25 or 0.1)
    end
end)

print("Sell Tab Loaded")
