--[[
    Tabs/Survivor.lua
    left   Autofarm, Hacking (Auto Skill Check) and Movement (Walk Speed)
    right  Teammates (free from the pods), Alerts (Beast Alert) and Other (Anti AFK)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Alerts = require("Features/Alerts")
local Autofarm = require("Features/Autofarm")
local Config = require("Configuration/ConfigManager")
local SkillCheck = require("Features/SkillCheck")

return function(window)
    local tab = window:AddTab({ Name = "Survivor", Split = true })

    local farm = tab:AddCard("Autofarm")
    farm:AddFeature({
        Text = "Autofarm",
        Flag = "farm.enabled",
        Tooltip = "Hacks the computers one after another, answers the timing checks, then opens an exit and escapes. Normal walks there by pathfinding, Blatant teleports",
        Detail = function()
            return ("%s, %s"):format(Config.get("farm.mode"), Autofarm.status)
        end,
        Settings = function(page)
            page:AddChoice({ Text = "Mode", Options = { "Normal", "Blatant" }, Flag = "farm.mode", Tooltip = "Normal walks (pathfinding), Blatant teleports to the computer, the exit or the pod. Also used by the Free buttons" })
            page:AddSwitch({ Text = "Escape When Done", Flag = "farm.escape", Tooltip = "Once every computer is hacked: open the nearest exit and go through" })
            page:AddSwitch({ Text = "Avoid Beast", Flag = "farm.avoid", Tooltip = "Leaves computers within 50 studs of the beast for later, and stops hacking when it comes within 25 studs" })
        end,
    })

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

    local team = tab:AddCard("Teammates", true)
    local frozen = team:AddLabel({ Text = "Nobody is frozen", Sub = true })
    team:AddButton({ Text = "Free Teammate", Tooltip = "Goes to the nearest frozen teammate and frees them (by the Autofarm's mode)", Callback = Autofarm.freeNearest })
    team:AddButton({ Text = "Free All", Tooltip = "Frees every frozen teammate, nearest first", Callback = Autofarm.freeAll })
    tab:Loop("ui.frozen", 1, function()
        local count = Autofarm.frozenCount()
        frozen:Set(count == 0 and "Nobody is frozen" or count == 1 and "1 teammate is frozen" or count .. " teammates are frozen")
    end)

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
    other:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk", Tooltip = "Stops Roblox from removing you after 20 minutes without input" })
end
