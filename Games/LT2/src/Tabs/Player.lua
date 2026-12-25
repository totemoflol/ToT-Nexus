--[[
    Tabs/Player.lua
    left   Movement: walk speed, jump power
    right  Fly: on a phone or tablet the switch for the small fly panel, on a PC the key that turns flying on and off
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Device = require("Core/Device")
local FlyPanel = require("UI/FlyPanel")

return function(window)
    local tab = window:AddTab({ Name = "Player", Split = true })

    local move = tab:AddCard("Movement")
    move:AddSwitch({ Text = "Walk Speed", Flag = "player.walk", Tooltip = "Walks at the speed below instead of the game's own (16)" })
    move:AddSlider({ Text = "Speed", Flag = "player.walkspeed", Min = 16, Max = 200, Step = 1 })
    move:AddSwitch({ Text = "Jump Power", Flag = "player.jump", Tooltip = "Jumps with the power below instead of the game's own (50)" })
    move:AddSlider({ Text = "Power", Flag = "player.jumppower", Min = 50, Max = 300, Step = 5 })

    local mobile = Device.mobile()
    local fly = tab:AddCard("Fly", true)
    fly:AddSwitch({
        Text = "Fly",
        Flag = "fly.enabled",
        Tooltip = mobile and "Flies where you look: steer with the stick, the jump button goes up. Not while you sit in a vehicle"
            or "Flies where you look: W A S D, Space goes up, Left Ctrl down. Not while you sit in a vehicle",
    })
    fly:AddSlider({ Text = "Fly Speed", Flag = "fly.speed", Min = FlyPanel.MIN, Max = FlyPanel.MAX, Step = FlyPanel.STEP })
    if mobile then
        fly:AddSwitch({ Text = "Fly GUI", Flag = "fly.gui", Tooltip = "A small panel on the screen with a Fly button and speed - and +. Drag it where you want it" })
    else
        fly:AddKeybind({ Text = "Fly Keybind", Flag = "fly.key", Clearable = true, Tooltip = "Press the box, then the key that turns flying on and off. Backspace clears it, Escape leaves it as it is" })
    end
end
