--[[
    Tabs/Wood.lua
    left   Trees: which kind, a small turning picture of it, how many stand in the game and which axe cuts them; how many to get, Get Tree / Stop, a bar
    right  Sell Trees: Select Trees (single or a whole kind, UI/WoodPanel.lua on the screen), Sell Selected / Stop, a bar. There is room left on purpose
           (owner: more comes there)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bar = require("UI/Bar")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Trees = require("Game/Trees")
local TreeView = require("UI/TreeView")
local Shop = require("Game/Shop")
local TreeSelect = require("Features/TreeSelect")
local WoodPanel = require("UI/WoodPanel")
local WoodSeller = require("Features/WoodSeller")
local Woodcutter = require("Features/Woodcutter")

local MOST = 20
local LOOK = 4 -- s between two counts of the trees
local PICTURE = 120 -- px
local PARTS = 200 -- of the one that is shown

return function(window)
    local tab = window:AddTab({ Name = "Wood", Split = true })
    local card = tab:AddCard("Trees")
    card:AddDropdown({ Text = "Tree", Flag = "wood.tree", Options = Trees.NAMES, Wide = true })
    local view = TreeView.new(window, card.Box, Create.nextOrder(), PICTURE, function()
        return tab.Frame.Visible and window:IsOpen()
    end)
    local about = card:AddLabel({ Text = "", Sub = true })
    card:AddSlider({ Text = "Amount", Flag = "wood.amount", Min = 1, Max = MOST, Step = 1 })
    local button = card:AddButton({
        Text = "Get Tree",
        Kind = "primary",
        Tooltip = "Your character flies to the biggest tree that fits, cuts it at the root and brings it to where you stand now. You walk on as a phantom meanwhile. Stand on open ground: it needs room to lie down",
        Callback = function()
            if Woodcutter.running() then
                Woodcutter.stop()
                return
            end
            local ok, why = Woodcutter.start(Config.get("wood.tree"), Config.get("wood.amount"))
            if not ok then
                window:Notify("Wood", why, 4)
            end
        end,
    })
    local bar = Bar.new(card.Box, Create.nextOrder(), 60)

    local shop = tab:AddCard("Sell Trees", true)
    shop:AddSwitch({
        Text = "Select Trees",
        Flag = "wood.select",
        Tooltip = "Closes this window and puts a small panel on the screen. Then press your cut trees in the world. Off again with the cross on the panel",
    })
    shop:AddChoice({ Text = "How", Options = WoodPanel.MODES, Flag = "wood.mode" })
    local help = shop:AddLabel({ Text = "", Sub = true })
    local picked = shop:AddLabel({ Text = "Nothing selected" })
    local sell = shop:AddButton({
        Text = "Sell Selected",
        Kind = "primary",
        Tooltip = "Your character brings them to the wood dropoff at Wood R Us, one after the other. You walk on as a phantom meanwhile. Sold wood does not come back",
        Callback = function()
            if WoodSeller.running() then
                WoodSeller.stop()
            else
                WoodPanel.sell(window)
            end
        end,
    })
    shop:AddButton({ Text = "Deselect All", Callback = TreeSelect.clear })
    local income = Bar.new(shop.Box, Create.nextOrder(), 90)

    local shown, looked = nil, -math.huge
    local function look(name)
        looked = os.clock()
        local list = Trees.standing(name)
        local tool = Trees.axe(name)
        about:Set((#list == 0 and "None" or #list) .. " in the game, " .. (tool and "cut with your " .. tool.title or "but you have no axe with you"))
        if shown ~= name then
            local from = nil
            for index = math.max(math.ceil(#list / 2), 1), #list do -- a middling one; the biggest have hundreds of parts
                from = from or list[index].count <= PARTS and list[index].model or nil
            end
            from = from or list[#list] and list[#list].model
            view.Show(from)
            shown = from and name or nil
        end
    end
    local function refresh()
        local name = Config.get("wood.tree")
        if name ~= shown and os.clock() - looked > 0.5 or os.clock() - looked > LOOK then
            look(name)
        end
        local running, state = Woodcutter.running(), Woodcutter.state
        button:SetText(running and "Stop" or Config.get("wood.amount") == 1 and "Get Tree" or "Get Trees")
        bar.Frame.Visible = running or state.total > 0
        if state.total > 0 then
            bar:Set(running and state.doing or state.text, ("%d / %d"):format(state.done, state.total), state.done / state.total, not running and state.done >= state.total)
        end
    end
    local function refreshSale()
        local running, state, number = WoodSeller.running(), WoodSeller.state, TreeSelect.count()
        help:Set(Config.get("wood.mode") == "Group" and "Press one: every one of that kind you have" or "Press a tree to pick it, again to drop it")
        picked:Set(number == 0 and "Nothing selected" or number == 1 and "1 tree selected" or number .. " trees selected")
        sell:SetText(running and "Stop" or "Sell Selected")
        income.Frame.Visible = running or state.total > 0
        if state.total > 0 then
            income:Set(running and state.doing or state.text, ("%d / %d  $%s"):format(state.done, state.total, Shop.commas(state.spent)), state.done / state.total, not running and state.done >= state.total)
        end
    end
    refresh()
    refreshSale()
    Config.watch("wood.tree", function(name)
        if tab.Frame.Visible then
            look(name)
        end
    end)
    tab:Loop("wood.state", 0.2, function()
        refresh()
        refreshSale()
    end)
end
