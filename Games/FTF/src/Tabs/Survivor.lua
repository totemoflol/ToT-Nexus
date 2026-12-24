--[[
    Tabs/Survivor.lua
    left   Hacking (Auto Skill Check) and Movement (Walk Speed)
    right  Alerts (Beast Alert) and Other (Anti AFK)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Alerts = require("Features/Alerts")
local Config = require("Configuration/ConfigManager")
local SkillCheck = require("Features/SkillCheck")

return function(window)
    local tab = window:AddTab({ Name = "Survivor", Split = true })

    local hacking = tab:AddCard("Hacking")
    hacking:AddFeature({
        Text = "Auto Skill Check",
        Flag = "skill.enabled",
        Tooltip = "Presses E for you when the timing check comes up while hacking, with the pin inside the window. The key goes through the game's own controls, like a press of yours",
        Detail = function()
            return ("%d pressed"):format(SkillCheck.pressed)
        end,
        Settings = function(page)
            page:AddSlider({
                Text = "Press At",
                Flag = "skill.aim",
                Min = 10,
                Max = 90,
                Step = 5,
                Suffix = "%",
                Tooltip = "How far into the window E is pressed. 50% is the middle, the safest at any frame rate",
            })
        end,
    })

    local moving = tab:AddCard("Movement")
    moving:AddFeature({
        Text = "Walk Speed",
        Flag = "move.walkspeed",
        Tooltip = "Walk at least this fast while standing. Crawling, down and frozen keep the game's speed, and a faster speed from the game wins",
        Detail = function()
            return tostring(Config.get("move.speed"))
        end,
        Settings = function(page)
            page:AddSlider({ Text = "Speed", Flag = "move.speed", Min = 16, Max = 30, Step = 1, Tooltip = "The game's own speed is 16" })
        end,
    })

    local alerts = tab:AddCard("Alerts", true)
    alerts:AddFeature({
        Text = "Beast Alert",
        Flag = "alert.beast",
        Tooltip = "A message when the beast comes close, once each time it does",
        Detail = function()
            local distance = Alerts.beastDistance
            return distance and ("%d studs away"):format(math.floor(distance)) or ""
        end,
        Settings = function(page)
            page:AddSlider({ Text = "Range", Flag = "alert.range", Min = 20, Max = 200, Step = 5, Suffix = " studs" })
        end,
    })

    local other = tab:AddCard("Other", true)
    other:AddFeature({ Text = "Anti AFK", Flag = "misc.antiafk", Tooltip = "Stops Roblox from removing you after 20 minutes without input" })
end
