--[[
    Tabs/Player.lua
    left   Movement: walk speed, jump power, infinite jump, noclip
    right  Fly: on a phone or tablet the switch for the small fly panel, on a PC the key that turns flying on and off;
           Tools: BTools, Hard Dragger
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
    move:AddSwitch({ Text = "Infinite Jump", Flag = "player.infinitejump", Tooltip = "Jump again in the air, as often as you press" })
    move:AddSwitch({ Text = "Noclip", Flag = "player.noclip", Tooltip = "Walk and fly through walls. The ground still holds you" })

    local mobile = Device.mobile()
    local fly = tab:AddCard("Fly", true)
    fly:AddSwitch({
        Text = "Fly",
        Flag = "fly.enabled",
        Tooltip = mobile and "Flies where you look, also up and down, and your character points there too: steer with the stick, the jump button goes up. Not while you sit in a vehicle"
            or "Flies where you look, also up and down, and your character points there too: W A S D, Space goes up, Left Ctrl down. Not while you sit in a vehicle",
    })
    fly:AddSlider({ Text = "Fly Speed", Flag = "fly.speed", Min = FlyPanel.MIN, Max = FlyPanel.MAX, Step = FlyPanel.STEP })
    if mobile then
        fly:AddSwitch({ Text = "Fly GUI", Flag = "fly.gui", Tooltip = "A small panel on the screen with a Fly button and speed - and +. Drag it where you want it" })
    else
        fly:AddKeybind({ Text = "Fly Keybind", Flag = "fly.key", Clearable = true, Tooltip = "Press the box, then the key that turns flying on and off. Backspace clears it, Escape leaves it as it is" })
    end

    local tools = tab:AddCard("Tools", true)
    tools:AddSwitch({ Text = "BTools", Flag = "player.btools", Tooltip = "Four tools in your hotbar: Delete, Copy, Move (click the part, then the spot) and Undo. Only you see the changes, and switching this off puts everything back" })
    tools:AddSwitch({ Text = "Hard Dragger", Flag = "player.harddrag", Tooltip = "What you drag follows at once, however heavy it is. What you may drag, and from how far, stays as the game has it" })
end
