--[[
    Tabs/Game.lua
    left   Sky (day, night, fog), Water (on hold)
    right  Teleport: a player, and that player's base
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Teleport = require("Features/Teleport")

return function(window)
    local tab = window:AddTab({ Name = "Game", Split = true })

    local sky = tab:AddCard("Sky")
    sky:AddSwitch({ Text = "Always Day", Flag = "game.day", Tooltip = "Keeps it midday for you. Others see the game's own time" })
    sky:AddSwitch({ Text = "Always Night", Flag = "game.night", Tooltip = "Keeps it midnight for you. Others see the game's own time" })
    sky:AddSwitch({ Text = "No Fog", Flag = "game.nofog", Tooltip = "Takes the fog away for you, so you see far" })
    -- one of the two at a time
    Config.onChanged("game.day", function(on)
        if on then
            Config.set("game.night", false)
        end
    end)
    Config.onChanged("game.night", function(on)
        if on then
            Config.set("game.day", false)
        end
    end)

    -- On hold until the game's water has been looked at live (CLAUDE.md, Lumber Tycoon 2)
    local water = tab:AddCard("Water")
    water:AddMissing("Switch", "Walk On Water")
    water:AddMissing("Switch", "Remove Water")

    local travel = tab:AddCard("Teleport", true)
    local player = travel:AddDropdown({ Text = "Player", Options = Teleport.names, Wide = true })
    local function button(text, tooltip, act)
        travel:AddButton({
            Text = text,
            Tooltip = tooltip,
            Callback = function()
                local ok, why = act(player:Get())
                if not ok then
                    window:Notify(text, why, 4)
                end
            end,
        })
    end
    button("Teleport To Player", "Puts you right behind the chosen player. Not while you sit in a vehicle", Teleport.toPlayer)
    button("Teleport To Base", "Puts you on the chosen player's plot. Not while you sit in a vehicle", Teleport.toBase)
end
