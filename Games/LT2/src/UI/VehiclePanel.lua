--[[
    UI/VehiclePanel.lua
    Two small panels on the screen (Vehicle tab): one while spawn pads are chosen or rolled (every empty one, Deselect, Start / Stop), and one with a Flip button
    that comes by itself when a vehicle of the player's has tipped over, driven or close by.

        VehiclePanel.build(window)        VehiclePanel.roll(window)        VehiclePanel.flip(window)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Driving = require("Features/Driving")
local PadSelect = require("Features/PadSelect")
local Repainter = require("Features/Repainter")
local ScreenPanel = require("UI/ScreenPanel")
local TaskManager = require("Core/TaskManager")

local LYING = 1.2 -- s that it lies there before the button comes

local VehiclePanel = {}

function VehiclePanel.roll(window)
    if Repainter.running() then
        Repainter.stop()
        return
    end
    local ok, why = Repainter.start(PadSelect.list(), Config.get("vehicle.colour"), Config.get("vehicle.budget"))
    if not ok then
        window:Notify("Vehicle", why, 4)
    end
end

function VehiclePanel.flip(window)
    local ok, why = Driving.flip()
    if not ok then
        window:Notify("Vehicle", why, 4)
    end
end

function VehiclePanel.build(window)
    local panel = ScreenPanel.new(window, { Name = "VehiclePanel", Place = "vehicle.panelplace", Close = function()
        Config.set("vehicle.select", false)
    end })
    local choosing = panel.Page("Choose")
    panel.Row(choosing, {
        { name = "Empty", text = "All Empty Ones", share = 1.2, tapped = function()
            if PadSelect.empty() == 0 then
                window:Notify("Vehicle", "None of your spawn pads is free", 3)
            end
        end },
        { name = "Deselect", text = "Deselect All", tapped = PadSelect.clear },
    })
    local start = panel.Row(choosing, { { name = "Start", text = "Start", kind = "primary", tapped = function()
        VehiclePanel.roll(window)
    end } })
    panel.Row(panel.Page("Rolling"), { { name = "Stop", text = "Stop", kind = "primary", tapped = Repainter.stop } })

    local function refresh()
        local rolling, state = Repainter.running(), Repainter.state
        panel.Frame.Visible = (Config.get("vehicle.select") or rolling) and not window.Visible
        if not panel.Frame.Visible then
            return
        end
        panel.Show(rolling and "Rolling" or "Choose")
        panel.Cross.Visible = not rolling
        local count = PadSelect.count()
        panel.Title.Text = rolling and ("%d / %d, %d rolls"):format(state.done, state.total, state.rolls) or count == 0 and "Press your spawn pads"
            or count == 1 and "1 pad selected" or count .. " pads selected"
        local text = "Roll For " .. Config.get("vehicle.colour")
        if start.Start.label.Text ~= text then
            start.Start.label.Text = text
        end
    end
    local link = Config.watch("vehicle.select", refresh)
    window.Maid:Give(function()
        link.Disconnect()
    end)
    PadSelect.onChanged(refresh)
    TaskManager:Loop("vehicle.panel", 0.15, refresh)

    local tipped, since, closed = nil, 0, nil
    local help = ScreenPanel.new(window, { Name = "FlipPanel", Place = "vehicle.flipplace", Close = function()
        closed = tipped
    end })
    help.Row(help.Page("Flip"), { { name = "Flip", text = "Flip", kind = "primary", tapped = function()
        VehiclePanel.flip(window)
    end } })
    help.Title.Text = "Your vehicle tipped over"
    help.Show("Flip")
    TaskManager:Loop("vehicle.tipped", 0.4, function()
        local model = Driving.tipped()
        if model ~= tipped then
            tipped, since = model, os.clock()
        end
        if not model then
            closed = nil
        end
        help.Frame.Visible = model ~= nil and model ~= closed and os.clock() - since > LYING and not window.Visible
    end)
    return panel.Frame
end

return VehiclePanel
