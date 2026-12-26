--[[
    Tabs/Wood.lua
    left   Trees: which kind, how many, Get Tree / Stop, a progress bar
    right  Preview: one of that kind, turning; how many stand in the game and with which axe they are cut
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bar = require("UI/Bar")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Trees = require("Game/Trees")
local TreeView = require("UI/TreeView")
local Woodcutter = require("Features/Woodcutter")

local MOST = 20
local LOOK = 4 -- s between two counts of the trees
local PARTS = 200 -- of the one that is shown

return function(window)
    local tab = window:AddTab({ Name = "Wood", Split = true })
    local card = tab:AddCard("Trees")
    card:AddDropdown({ Text = "Tree", Flag = "wood.tree", Options = Trees.NAMES, Wide = true })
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

    local preview = tab:AddCard("Preview", true)
    local view = TreeView.new(window, preview.Box, Create.nextOrder(), 190, function()
        return tab.Frame.Visible and window:IsOpen()
    end)
    local count = preview:AddLabel({ Text = "" })
    local axe = preview:AddLabel({ Text = "", Sub = true })

    local shown, looked = nil, -math.huge
    local function look(name)
        looked = os.clock()
        local list = Trees.standing(name)
        count:Set(#list == 0 and "None in the game right now" or #list == 1 and "1 in the game right now" or #list .. " in the game right now")
        local tool = Trees.axe(name)
        axe:Set(tool and "Cuts with your " .. tool.title or "You have no axe with you")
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
    refresh()
    Config.watch("wood.tree", function(name)
        if tab.Frame.Visible then
            look(name)
        end
    end)
    tab:Loop("wood.state", 0.2, refresh)
end
