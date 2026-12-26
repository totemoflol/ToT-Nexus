--[[
    Tabs/Items.lua
    left   Select: on / off, the way of selecting, how far a frame reaches, loaded trucks left alone, Deselect All
    right  Teleport; Organisers: rows on the ground (X across, Z along, how high follows), a truck; Keys (with a keyboard)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local ArrangeView = require("UI/ArrangeView")
local Config = require("Configuration/ConfigManager")
local ItemsPanel = require("UI/ItemsPanel")
local Selection = require("Features/Selection")

local UserInputService = game:GetService("UserInputService")

return function(window)
    local tab = window:AddTab({ Name = "Items", Split = true })
    local function say(ok, why)
        if not ok and why then
            window:Notify("Items", why, 4)
        end
    end

    local card = tab:AddCard("Select")
    card:AddSwitch({
        Text = "Select Items",
        Flag = "items.select",
        Tooltip = "Closes this window and puts a small panel on the screen. Then press your items in the world. Off again with the cross on the panel",
    })
    card:AddChoice({ Text = "How", Options = ItemsPanel.MODES, Flag = "items.mode" })
    local help = card:AddLabel({ Text = "", Sub = true })
    card:AddSwitch({
        Text = "Skip Loaded Trucks",
        Flag = "items.skiptrucks",
        Tooltip = "Drag leaves out what lies in your trucks. Group always does. Single and Smart can still pick from them",
    })
    card:AddSlider({ Text = "Drag Reach", Flag = "items.reach", Min = 20, Max = 500, Step = 10, Tooltip = "How far away, in studs, a frame still picks things up" })
    local count = card:AddLabel({ Text = "Nothing selected" })
    card:AddButton({ Text = "Deselect All", Callback = Selection.clear })

    local teleport = tab:AddCard("Teleport", true)
    teleport:AddButton({
        Text = "Teleport Selected",
        Kind = "primary",
        Tooltip = "Shows a shadow of them. Press where it should go, move it a little with the stick at the lower right, then press Done",
        Callback = function()
            say(ArrangeView.teleport())
        end,
    })
    teleport:AddSwitch({
        Text = "Teleport To Me",
        Flag = "items.tome",
        Tooltip = "On: they come right next to you, without a shadow and without asking",
    })
    teleport:AddSwitch({
        Text = "Use My Truck",
        Flag = "items.fast",
        Tooltip = "Much faster for 8 things and more, also for Organise and Load Truck. Your character gets into an empty truck of yours by itself, takes the whole pile at once, parks it exactly where it stood and gets out. What lies right beside vehicles is brought by hand. You can also sit in one yourself",
    })

    local organise = tab:AddCard("Organisers", true)
    organise:AddSlider({ Text = "X (Across)", Flag = "items.wide", Min = 1, Max = ArrangeView.MOST, Step = 1 })
    organise:AddSlider({ Text = "Z (Along)", Flag = "items.long", Min = 1, Max = ArrangeView.MOST, Step = 1 })
    organise:AddButton({
        Text = "Organise Selected",
        Kind = "primary",
        Tooltip = "Shows a shadow of them. Press where it should go, move it a little with the stick at the lower right, then press Done. What does not fit into X times Z is stacked, and Y on the panel says how high",
        Callback = function()
            say(ArrangeView.grid())
        end,
    })
    organise:AddButton({
        Text = "Load Truck",
        Kind = "primary",
        Tooltip = "Then press one of your trucks: it is filled with what you selected, from the cabin backwards. Nothing else is touched, not in this truck and not in others",
        Callback = function()
            say(ArrangeView.truck())
        end,
    })
    organise:AddSwitch({
        Text = "Double Layer",
        Flag = "items.double",
        Tooltip = "Loads trucks in two layers: the floor first, then a second one on top. Off: only one. Big things on the second layer stand above the walls and can fall off while you drive",
    })
    organise:AddSlider({
        Text = "Stack Above Walls",
        Flag = "items.higher",
        Min = 0,
        Max = 8,
        Step = 0.5,
        Tooltip = "Above 0 the truck gets as many layers as fit, up to so many studs over its walls, whatever Double Layer says. It holds while parked, but falls off when you drive wildly",
    })

    if UserInputService.KeyboardEnabled then
        local keys = tab:AddCard("Keys", true)
        local hint = "One more with every press, with Shift one less. After the most it starts at 1 again"
        keys:AddKeybind({ Text = "X (Across)", Flag = "items.xkey", Clearable = true, Tooltip = hint })
        keys:AddKeybind({ Text = "Y (Up)", Flag = "items.ykey", Clearable = true, Tooltip = hint })
        keys:AddKeybind({ Text = "Z (Along)", Flag = "items.zkey", Clearable = true, Tooltip = hint })
        keys:AddKeybind({ Text = "Turn", Flag = "items.turnkey", Clearable = true })
        keys:AddKeybind({ Text = "Done", Flag = "items.donekey", Clearable = true })
        keys:AddKeybind({ Text = "Deselect All", Flag = "items.deselectkey", Clearable = true })
        keys:AddKeybind({ Text = "Select On / Off", Flag = "items.selectkey", Clearable = true })
    end

    local HELP = {
        Single = "Press an item to pick it, again to drop it",
        Group = "Press one: every one like it that lies around. Loads in trucks stay out",
        Smart = "Press an item in a truck: every one like it in that truck only",
        Drag = "Pull a frame over them, like on a desktop",
    }
    tab:Loop("items.state", 0.3, function()
        local number = Selection.count()
        count:Set(number == 0 and "Nothing selected" or number .. " selected")
        help:Set(HELP[Config.get("items.mode")] or "")
    end)
end
