--[[
    UI/ItemsPanel.lua
    The small panel on the screen while things are selected (Items tab): the way of selecting, Deselect, Organise, Load Truck, Teleport; while something is placed its
    width and length, Turn, Done; while a truck is chosen Double Layer; while things are moved Stop. Every button is big enough for a finger, with a keyboard it names its key. It can be dragged
    by any part of it and stays where it was put.

        ItemsPanel.build(window)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local ArrangeView = require("UI/ArrangeView")
local Config = require("Configuration/ConfigManager")
local Organiser = require("Features/Organiser")
local ScreenPanel = require("UI/ScreenPanel")
local Selection = require("Features/Selection")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")

local UserInputService = game:GetService("UserInputService")

local ItemsPanel = {}

ItemsPanel.MODES = { "Single", "Group", "Smart", "Drag" }

function ItemsPanel.build(window)
    local panel = ScreenPanel.new(window, { Name = "ItemsPanel", Place = "items.panelplace", Close = function()
        ArrangeView.cancel()
        Config.set("items.select", false)
    end })
    local frame, title, page, row = panel.Frame, panel.Title, panel.Page, panel.Row
    local function say(ok, why)
        if not ok and why then
            window:Notify("Items", why, 4)
        end
    end

    local choosing = page("Choose")
    local entries = {}
    for _, mode in ipairs(ItemsPanel.MODES) do
        table.insert(entries, {
            name = mode,
            text = mode,
            kind = function()
                return Config.get("items.mode") == mode and "primary" or nil
            end,
            tapped = function()
                Config.set("items.mode", mode)
            end,
        })
    end
    local modes = row(choosing, entries)
    row(choosing, {
        { name = "Organise", text = "Organise", tapped = function()
            say(ArrangeView.grid())
        end },
        { name = "Load", text = "Load Truck", tapped = function()
            say(ArrangeView.truck())
        end },
    })
    local move = row(choosing, { { name = "Teleport", text = "Teleport", kind = "primary", tapped = function()
        say(ArrangeView.teleport())
    end }, { name = "UseTruck", text = "Truck: Off", kind = function()
        return Config.get("items.fast") and "primary" or nil
    end, tapped = function()
        Config.set("items.fast", not Config.get("items.fast"))
    end } })
    local deselect = row(choosing, { { name = "Deselect", text = "Deselect All", tapped = Selection.clear } })

    local grid = page("Grid")
    local wide = row(grid, {
        { name = "WideName", text = "Width", align = Enum.TextXAlignment.Left, share = 1.5 },
        { name = "WideLess", text = "-", big = true, tapped = function()
            ArrangeView.wider(-1)
        end },
        { name = "Wide", text = "1", share = 0.8 },
        { name = "WideMore", text = "+", big = true, tapped = function()
            ArrangeView.wider(1)
        end },
    })
    local long = row(grid, {
        { name = "LongName", text = "Length", align = Enum.TextXAlignment.Left, share = 1.5 },
        { name = "LongLess", text = "-", big = true, tapped = function()
            ArrangeView.longer(-1)
        end },
        { name = "Long", text = "1", share = 0.8 },
        { name = "LongMore", text = "+", big = true, tapped = function()
            ArrangeView.longer(1)
        end },
    })
    local last = row(grid, {
        { name = "Turn", text = "Turn", tapped = ArrangeView.turn },
        { name = "Done", text = "Done", kind = "primary", tapped = ArrangeView.place },
        { name = "Cancel", text = "Cancel", tapped = ArrangeView.back },
    })
    local heap = row(page("Teleport"), {
        { name = "Turn", text = "Turn", tapped = ArrangeView.turn },
        { name = "Done", text = "Done", kind = "primary", tapped = ArrangeView.place },
        { name = "Cancel", text = "Cancel", tapped = ArrangeView.back },
    })
    local truck = page("Truck")
    local layers = row(truck, { {
        name = "Double",
        text = "Double Layer",
        kind = function()
            return Config.get("items.double") and "primary" or nil
        end,
        tapped = function()
            Config.set("items.double", not Config.get("items.double"))
        end,
    } })
    row(truck, { { name = "Cancel", text = "Cancel", tapped = ArrangeView.back } })
    row(page("Moving"), { { name = "Stop", text = "Stop", kind = "primary", tapped = Organiser.stop } })

    local function key(flag)
        local name = Config.get(flag)
        return UserInputService.KeyboardEnabled and name ~= "None" and " (" .. name .. ")" or ""
    end
    local function set(entry, text)
        if entry.label.Text ~= text then
            entry.label.Text = text
        end
    end
    local function refresh()
        local now = Organiser.running() and "Moving" or ArrangeView.rows() and "Grid" or ArrangeView.mode == "teleport" and "Teleport" or ArrangeView.mode == "truck" and "Truck" or "Choose"
        frame.Visible = (Config.get("items.select") or Organiser.running()) and not window.Visible
        if not frame.Visible then
            return
        end
        panel.Show(now)
        panel.Cross.Visible = now == "Choose"
        if now == "Choose" then
            local count = Selection.count()
            title.Text = count == 0 and "Nothing selected" or count .. " selected"
            set(move.UseTruck, Config.get("items.fast") and "Truck: On" or "Truck: Off")
            set(deselect.Deselect, "Deselect All" .. key("items.deselectkey"))
        elseif now == "Grid" then
            local info = ArrangeView.info
            local buying = ArrangeView.mode == "buy"
            title.Text = info.tall and "Too high, make it wider" or ("%d x %d%s, %d %s"):format(info.wide, info.long, info.high > 1 and ", " .. info.high .. " high" or "", info.count, buying and "boxes" or "items")
            set(wide.WideName, "Width" .. key("items.widekey"))
            set(long.LongName, "Length" .. key("items.longkey"))
            set(wide.Wide, tostring(info.wide))
            set(long.Long, tostring(info.long))
            set(last.Turn, "Turn" .. key("items.turnkey"))
            set(last.Done, (buying and "Buy" or "Done") .. key("items.donekey"))
        elseif now == "Teleport" then
            title.Text = ArrangeView.info.count .. (ArrangeView.info.free and " items: press where to" or " items: no room there")
            set(heap.Turn, "Turn" .. key("items.turnkey"))
            set(heap.Done, "Done" .. key("items.donekey"))
        elseif now == "Truck" then
            title.Text = "Press the truck to fill"
            set(layers.Double, Config.get("items.double") and "Double Layer: On" or "Double Layer: Off")
        else
            title.Text = ("%s  %d / %d"):format(Organiser.state.text, Organiser.state.done, Organiser.state.total)
        end
    end
    local links = { Config.watch("items.mode", function()
        for _, entry in pairs(modes) do
            Theme.restyle(entry.button)
        end
        Selection.showSheet()
    end), Config.watch("items.double", function()
        Theme.restyle(layers.Double.button)
        refresh()
    end), Config.watch("items.fast", function()
        Theme.restyle(move.UseTruck.button)
        refresh()
    end), Config.watch("items.select", refresh) }
    window.Maid:Give(function()
        for _, link in ipairs(links) do
            link.Disconnect()
        end
    end)
    Selection.onChanged(refresh)
    ArrangeView.onChanged(refresh)
    TaskManager:Loop("items.panel", 0.15, refresh)
    return frame
end

return ItemsPanel
