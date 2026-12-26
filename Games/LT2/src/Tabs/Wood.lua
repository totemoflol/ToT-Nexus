--[[
    Tabs/Wood.lua
    left   Trees: which kind, a small turning picture of it, how many stand in the game and which axe cuts them; how many to get, Get Tree / Stop, a bar
    right  Sell Wood: Select Wood (trees and planks, single or a whole kind, UI/WoodPanel.lua on the screen), Sell Selected / Stop, Sell All Planks, a bar
           Sawmill: which one, Dismember, Saw Into Planks, Dismember And Saw, a bar; all of them for the selected trees
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bar = require("UI/Bar")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Trees = require("Game/Trees")
local TreeView = require("UI/TreeView")
local Sawmills = require("Game/Sawmills")
local Shop = require("Game/Shop")
local TreeSelect = require("Features/TreeSelect")
local WoodPanel = require("UI/WoodPanel")
local WoodSeller = require("Features/WoodSeller")
local WoodWorker = require("Features/WoodWorker")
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

    local shop = tab:AddCard("Sell Wood", true)
    shop:AddSwitch({
        Text = "Select Wood",
        Flag = "wood.select",
        Tooltip = "Closes this window and puts a small panel on the screen. Then press your cut trees or planks in the world. Off again with the cross on the panel",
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
    shop:AddButton({
        Text = "Sell All Planks",
        Confirm = "Press again to sell them all",
        Tooltip = "Every plank of yours that lies around, wherever it is. Planks in your trucks and in things you built stay",
        Callback = function()
            local planks = TreeSelect.loosePlanks()
            if #planks == 0 then
                window:Notify("Wood", "You have no planks lying around", 4)
            else
                WoodPanel.sell(window, planks)
            end
        end,
    })
    shop:AddButton({ Text = "Deselect All", Callback = TreeSelect.clear })
    local income = Bar.new(shop.Box, Create.nextOrder(), 90)

    local mills = tab:AddCard("Sawmill", true)
    local NONE = "You have no sawmill"
    local which = mills:AddDropdown({ Text = "Sawmill", Flag = "wood.mill", Options = { NONE }, Wide = true })
    local limits = mills:AddLabel({ Text = "", Sub = true })
    local doing = {}
    for _, entry in ipairs({
        { "Dismember", "Dismember", "Cuts the selected trees apart at their joints, one straight piece for each branch, and to the length your sawmills take. The pieces stay where they fall and stay selected" },
        { "Saw", "Saw Into Planks", "Puts the selected pieces into your sawmills and stacks the planks beside you. Whole trees do not go in: dismember them first" },
        { "Both", "Dismember And Saw", "Both in one go: cuts the selected trees apart and feeds the sawmills meanwhile" },
    }) do
        local mode, text = entry[1], entry[2]
        doing[mode] = { text = text, button = mills:AddButton({
            Text = text,
            Kind = mode == "Both" and "primary" or nil,
            Tooltip = entry[3],
            Callback = function()
                if WoodWorker.running() then
                    WoodWorker.stop()
                else
                    WoodPanel.work(window, mode)
                end
            end,
        }) }
    end
    local progress = Bar.new(mills.Box, Create.nextOrder(), 60)
    local offered, asked = "", -math.huge
    local seen, chosen = nil, {}
    local function refreshMill()
        if os.clock() - asked > LOOK then
            asked, seen = os.clock(), nil
            local titles = { Sawmills.ALL }
            for _, mill in ipairs(Sawmills.list()) do
                table.insert(titles, mill.title)
            end
            local joined = table.concat(titles, "|")
            if joined ~= offered then
                offered = joined
                which:SetOptions(#titles > 1 and titles or { NONE })
            end
            if #titles > 1 and not table.find(titles, Config.get("wood.mill")) then
                Config.set("wood.mill", titles[1])
            end
        end
        local title = Config.get("wood.mill")
        if title ~= seen then
            seen, chosen = title, Sawmills.chosen(title) -- looks through everything on the land: not at every refresh
        end
        limits:Set(#chosen == 0 and "Put one on your land, then it shows up here" or #chosen > 1 and #chosen .. " sawmills, each piece goes to the smallest that takes it"
            or ("Takes pieces up to %g long and %g thick"):format(chosen[1].length, chosen[1].thick))
        local running, state = WoodWorker.running(), WoodWorker.state
        for mode, entry in pairs(doing) do
            entry.button:SetText(running and state.mode == mode and "Stop" or entry.text)
        end
        progress.Frame.Visible = running or state.total > 0
        if state.total > 0 then
            progress:Set(running and state.doing or state.text, ("%d / %d"):format(state.done, state.total), math.min(state.done / state.total, 1), not running and state.done >= state.total)
        end
    end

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
        local running, state = WoodSeller.running(), WoodSeller.state
        help:Set(Config.get("wood.mode") == "Group" and "Press one: all your trees or planks of that kind" or "Press a tree or plank to pick it, again to drop it")
        picked:Set(TreeSelect.words())
        sell:SetText(running and "Stop" or "Sell Selected")
        income.Frame.Visible = running or state.total > 0
        if state.total > 0 then
            income:Set(running and state.doing or state.text, ("%d / %d  $%s"):format(state.done, state.total, Shop.commas(state.spent)), state.done / state.total, not running and state.done >= state.total)
        end
    end
    refresh()
    refreshSale()
    refreshMill()
    Config.watch("wood.tree", function(name)
        if tab.Frame.Visible then
            look(name)
        end
    end)
    tab:Loop("wood.state", 0.2, function()
        refresh()
        refreshSale()
        refreshMill()
    end)
end
