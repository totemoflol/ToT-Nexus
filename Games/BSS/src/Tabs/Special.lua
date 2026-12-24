--[[
    Tabs/Special.lua
    Features only ToT Hub has: Lite Mode with the FPS limit, and how the window looks (theme,
    animated background, scale, the toggle button's picture and the status beside it). Their settings
    are saved in Atlas X's own part of a config file (the "atlasx" block).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local FpsLimit = require("Features/Misc/FpsLimit")
local Theme = require("UI/Theme")
local Logo = require("UI/Logo")

return function(window)
    local tab = window:AddTab({ Name = "Special", Split = true })

    local lite = tab:AddSection("Lite")
    lite:AddSwitch({
        Text = "Lite Mode",
        Flag = "special.lite",
        Tooltip = "For farming on slow devices. The map is not drawn but as solid as before; switch it off and everything comes back",
    })
    lite:AddLabel({ Text = "Not drawn: the map, flowers, all bees (yours still work), other players, effects, pollen numbers and the buff bar", Sub = true })
    lite:AddLabel({ Text = "Still there: bears, machines, shops, gates, tokens, planters, monsters and your hive. Fields are flat plates", Sub = true })
    if FpsLimit.possible() then
        lite:AddSlider({
            Text = "FPS Limit",
            Flag = "special.fpslimit",
            Min = 0,
            Max = 60,
            Step = 5,
            Zero = "Off",
            Tooltip = "For several accounts on one device: 15 to 20 each leaves enough for all of them. Never lower than 10; under 15 the character gets slower too",
        })
    end

    local appearance = tab:AddSection("Appearance", true)
    appearance:AddDropdown({ Text = "Theme", Flag = "ui.theme", Options = Theme.names(), Wide = true })
    appearance:AddSwitch({
        Text = "Animated Background",
        Flag = "ui.animatedbg",
        Tooltip = "Moving stars, petals, embers and lights behind the window on the scene themes. Off keeps the still picture (a little lighter on slow devices).",
    })
    appearance:AddDropdown({
        Text = "Toggle Icon",
        Flag = "ui.toggleicon",
        Options = Logo.Icons,
        Wide = true,
        Tooltip = "The picture on the round button that opens and hides the window. Every bee has its own colours, ring and click effect",
    })
    appearance:AddSwitch({
        Text = "Mini Status",
        Flag = "ui.ministatus",
        Tooltip = "While the window is hidden, the round button shows the running task, honey per hour and how full the bag is",
    })
    appearance:AddSlider({ Text = "UI Scale", Flag = "ui.scale", Min = 50, Max = 150, Step = 5, Suffix = "%" })
end
