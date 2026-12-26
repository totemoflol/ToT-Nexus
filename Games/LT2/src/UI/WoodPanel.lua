--[[
    UI/WoodPanel.lua
    The small panel on the screen while trees are chosen to sell (Wood tab): Single / Group, Sell, Deselect, and Dismember / Saw / Both for the sawmill; while something
    runs Stop.

        WoodPanel.build(window)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Sawmills = require("Game/Sawmills")
local ScreenPanel = require("UI/ScreenPanel")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")
local TreeSelect = require("Features/TreeSelect")
local WoodSeller = require("Features/WoodSeller")
local WoodWorker = require("Features/WoodWorker")

local WoodPanel = { MODES = { "Single", "Group" } }

function WoodPanel.sell(window)
    local ok, why = WoodSeller.start(TreeSelect.list())
    if not ok then
        window:Notify("Wood", why, 4)
    end
end

function WoodPanel.work(window, mode)
    local mill = Sawmills.find(Config.get("wood.mill"))
    local ok, why = WoodWorker.start(TreeSelect.list(), mode, mill)
    if not ok then
        window:Notify("Wood", why, 4)
    end
end

function WoodPanel.build(window)
    local panel = ScreenPanel.new(window, { Name = "WoodPanel", Place = "wood.panelplace", Close = function()
        Config.set("wood.select", false)
    end })
    local choosing, entries = panel.Page("Choose"), {}
    for _, mode in ipairs(WoodPanel.MODES) do
        table.insert(entries, {
            name = mode,
            text = mode,
            kind = function()
                return Config.get("wood.mode") == mode and "primary" or nil
            end,
            tapped = function()
                Config.set("wood.mode", mode)
            end,
        })
    end
    local modes = panel.Row(choosing, entries)
    panel.Row(choosing, {
        { name = "Sell", text = "Sell", kind = "primary", tapped = function()
            WoodPanel.sell(window)
        end },
        { name = "Deselect", text = "Deselect All", tapped = TreeSelect.clear },
    })
    panel.Row(choosing, {
        { name = "Dismember", text = "Dismember", share = 1.25, tapped = function()
            WoodPanel.work(window, "Dismember")
        end },
        { name = "Saw", text = "Saw", tapped = function()
            WoodPanel.work(window, "Saw")
        end },
        { name = "Both", text = "Both", tapped = function()
            WoodPanel.work(window, "Both")
        end },
    })
    panel.Row(panel.Page("Selling"), { { name = "Stop", text = "Stop", kind = "primary", tapped = function()
        WoodSeller.stop()
        WoodWorker.stop()
    end } })

    local function refresh()
        local selling = WoodSeller.running() or WoodWorker.running()
        local state = WoodWorker.running() and WoodWorker.state or WoodSeller.state
        panel.Frame.Visible = (Config.get("wood.select") or selling) and not window.Visible
        if not panel.Frame.Visible then
            return
        end
        panel.Show(selling and "Selling" or "Choose")
        panel.Cross.Visible = not selling
        local count = TreeSelect.count()
        panel.Title.Text = selling and ("%s  %d / %d"):format(state.text, state.done, state.total)
            or count == 0 and "Press your cut trees" or count == 1 and "1 tree selected" or count .. " trees selected"
    end
    local links = { Config.watch("wood.mode", function()
        for _, entry in pairs(modes) do
            Theme.restyle(entry.button)
        end
    end), Config.watch("wood.select", refresh) }
    window.Maid:Give(function()
        for _, link in ipairs(links) do
            link.Disconnect()
        end
    end)
    TreeSelect.onChanged(refresh)
    TaskManager:Loop("wood.panel", 0.15, refresh)
    return panel.Frame
end

return WoodPanel
