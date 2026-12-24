--[[
    Tabs/Visuals.lua
    left   ESP: computers, survivors, beast, freeze pods, exits; an arrow only where there is more to set
    right  How it looks (labels, tracers, range and fill) and the world (Fullbright)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Esp = require("Features/Esp")
local Facility = require("Game/Facility")

return function(window)
    local tab = window:AddTab({ Name = "Visuals", Split = true })

    local esp = tab:AddCard("ESP")
    esp:AddFeature({
        Text = "Computers",
        Flag = "esp.computers",
        Tooltip = "Every computer through walls: orange still to hack, green done. A colour the script does not know shows as the screen's own colour with a ?",
        Detail = function()
            local left = Facility.round().computersLeft
            return left and (left .. " left") or ""
        end,
        Settings = function(page)
            page:AddSwitch({ Text = "Show Hacked Ones", Flag = "esp.hacked", Tooltip = "Off: a computer disappears from the ESP once it is done" })
        end,
    })
    esp:AddSwitch({ Text = "Survivors", Flag = "esp.survivors", Tooltip = "Your teammates in blue, with what they are doing: hacking, crawling, down (yellow) or frozen (light blue)" })
    esp:AddSwitch({ Text = "Beast", Flag = "esp.beast", Tooltip = "The beast in red, with its power and whether the power is in use" })
    esp:AddSwitch({ Text = "Freeze Pods", Flag = "esp.pods", Tooltip = "Every pod. One with a survivor in it is lit and named; an empty one only has its label" })
    esp:AddSwitch({ Text = "Exits", Flag = "esp.exits", Tooltip = "Both exit doors, green once they are open" })

    local look = tab:AddCard("Look", true)
    look:AddFeature({
        Text = "Labels",
        Flag = "esp.labels",
        Tooltip = "The name and state above each thing",
        Settings = function(page)
            page:AddSwitch({ Text = "Show Distance", Flag = "esp.distance" })
        end,
    })
    look:AddFeature({
        Text = "Tracers",
        Flag = "esp.tracers",
        Tooltip = "Lines from your screen to the beast and the survivors. Needs the executor's Drawing library",
        Detail = function()
            return Config.get("esp.tracerfrom")
        end,
        Settings = function(page)
            page:AddChoice({ Text = "From", Options = { "Bottom", "Centre" }, Flag = "esp.tracerfrom" })
        end,
    })
    look:AddFeature({
        Text = "Range And Fill",
        Tooltip = "How far the ESP reaches and how strongly things are filled in",
        Detail = function()
            local range = Config.get("esp.range")
            return (range > 0 and range .. " studs" or "all") .. ", " .. Esp.count() .. " shown"
        end,
        Settings = function(page)
            page:AddSlider({ Text = "Range", Flag = "esp.range", Min = 0, Max = 1000, Step = 25, Suffix = " studs", Zero = "All" })
            page:AddSlider({ Text = "Fill See-Through", Flag = "esp.fill", Min = 0, Max = 100, Step = 5, Suffix = "%", Tooltip = "100% shows only the outline" })
        end,
    })

    local world = tab:AddCard("World", true)
    world:AddSwitch({ Text = "Fullbright", Flag = "world.fullbright", Tooltip = "The map as bright as at noon, no fog, shadows or haze. Switched off, the map's own light comes back" })
end
