--[[
    Tabs/Vehicle.lua
    left   Driving: Truck Speed and how much, Tokyo Drift and its angle, how fast it goes now, Flip Vehicle; Keys (with a keyboard)
    right  Colour Spawner: Select Spawn Pads (UI/VehiclePanel.lua on the screen), the colour, the most to spend, Start / Stop, a bar
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bar = require("UI/Bar")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Driving = require("Features/Driving")
local PadSelect = require("Features/PadSelect")
local Repainter = require("Features/Repainter")
local Shop = require("Game/Shop")
local VehiclePanel = require("UI/VehiclePanel")
local Vehicles = require("Game/Vehicles")

local UserInputService = game:GetService("UserInputService")

return function(window)
    local tab = window:AddTab({ Name = "Vehicle", Split = true })

    local drive = tab:AddCard("Driving")
    drive:AddSwitch({ Text = "Truck Speed", Flag = "vehicle.fast", Tooltip = "The vehicle you drive goes as many times faster as you set below. Back to normal when you get out. Loose things in the bed can fly off" })
    drive:AddSlider({ Text = "Times Faster", Flag = "vehicle.speed", Min = 1, Max = 5, Step = 0.25, Suffix = "x" })
    drive:AddSwitch({ Text = "Tokyo Drift", Flag = "vehicle.drift", Tooltip = "Steer while you go fast and the vehicle slides through the curve, with smoke and tyre marks that only you see. Let go of the steering and it straightens. Not with a trailer" })
    drive:AddSlider({ Text = "Drift Angle", Flag = "vehicle.driftangle", Min = 15, Max = 75, Step = 5 })
    local now = drive:AddLabel({ Text = "", Sub = true })
    drive:AddButton({
        Text = "Flip Vehicle",
        Kind = "primary",
        Tooltip = "Puts the vehicle you sit in back on its wheels, or one of yours close by that has tipped over. A button for it also comes on the screen when one tips over",
        Callback = function()
            VehiclePanel.flip(window)
        end,
    })
    if UserInputService.KeyboardEnabled then
        local keys = tab:AddCard("Keys")
        keys:AddKeybind({ Text = "Flip", Flag = "vehicle.flipkey", Clearable = true })
        keys:AddKeybind({ Text = "Drift On / Off", Flag = "vehicle.driftkey", Clearable = true })
    end

    local roll = tab:AddCard("Colour Spawner", true)
    roll:AddSwitch({
        Text = "Select Spawn Pads",
        Flag = "vehicle.select",
        Tooltip = "Closes this window and puts a small panel on the screen. Then press your vehicle spawn pads, or the vehicles on them. Off again with the cross on the panel",
    })
    local picked = roll:AddLabel({ Text = "Nothing selected", Sub = true })
    roll:AddDropdown({ Text = "Colour", Flag = "vehicle.colour", Options = Vehicles.COLOURS, Wide = true })
    roll:AddSlider({ Text = "Spend Limit ($)", Flag = "vehicle.budget", Min = 1000, Max = 250000, Step = 1000, Tooltip = "It stops before one run costs more than this many dollars. Every spawn costs money, the price is on the pad" })
    local start = roll:AddButton({
        Text = "Start",
        Kind = "primary",
        Tooltip = "Spawns the vehicle of each pad again until it comes in your colour. The one that stands there goes away. Vehicles with a load, a driver or a trailer are never replaced",
        Callback = function()
            VehiclePanel.roll(window)
        end,
    })
    roll:AddButton({ Text = "Deselect All", Callback = PadSelect.clear })
    local bar = Bar.new(roll.Box, Create.nextOrder(), 100)

    local priced, asked = "", -math.huge
    local function refresh()
        local driven, state = Vehicles.driven(), Repainter.state
        now:Set(not driven and "You are not driving" or Driving.now.sliding and ("Drifting at %d degrees, %d studs a second"):format(Driving.now.angle + 0.5, Driving.now.speed)
            or ("%d of %d studs a second"):format(Driving.now.speed, Driving.now.top))
        local count, running = PadSelect.count(), Repainter.running()
        if os.clock() - asked > 2 then
            asked, priced = os.clock(), ""
            local pad = PadSelect.list()[1]
            local cost = pad and Vehicles.cost(pad)
            if cost then
                priced = ("$%s a spawn, up to %d spawns"):format(Shop.commas(cost), Config.get("vehicle.budget") // cost)
            end
        end
        picked:Set(count == 0 and "Nothing selected" or (count == 1 and "1 pad selected" or count .. " pads selected") .. (priced ~= "" and ", " .. priced or ""))
        start:SetText(running and "Stop" or "Start")
        bar.Frame.Visible = running or state.total > 0
        if state.total > 0 then
            bar:Set(running and state.doing or state.text, ("%d / %d  $%s"):format(state.done, state.total, Shop.commas(state.spent)), state.done / state.total, not running and state.done >= state.total)
        end
    end
    refresh()
    tab:Loop("vehicle.state", 0.25, refresh)
end
