--[[
    Tabs/Special.lua
    Features only Atlas X has: Lite Mode, and how the window looks (theme, animated background,
    scale, the toggle button's picture and the status beside it). Their settings are saved in Atlas
    X's own part of a config file (the "atlasx" block).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Logo = require("UI/Logo")

return function(window)
    local tab = window:AddTab({ Name = "Special", Split = true })

    local lite = tab:AddSection("Lite")
    lite:AddSwitch({
        Text = "Lite Mode",
        Flag = "special.lite",
        Tooltip = "Makes the game and this window as light as possible; switch it off and everything comes back",
    })
    lite:AddLabel({ Text = "Lowest graphics, no shadows, fog, post effects or grass", Sub = true })
    lite:AddLabel({ Text = "Particles, the game's effects and pollen pop-ups off", Sub = true })
    lite:AddLabel({ Text = "No animated background, turning logo or turning border here", Sub = true })
    lite:AddLabel({ Text = "Fully reversible. Hide Flowers / Bees etc. (Debug > Anti Lag) are not part of it: they cannot be undone", Sub = true })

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
