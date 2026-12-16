--[[
    Tabs/Special.lua
    Features only Atlas X has; Atlas does not have them. Controls added here
    use settings that are saved in Atlas X's own part of a config file
    (the "atlasx" block), so Atlas never reads them.

    Appearance: theme, animated background, UI scale and the picture on the
    toggle button (the Atlas X badge or a bee: Atlas's own button is the
    Windy Bee).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binder = require("Features/Binder")
local Config = require("Configuration/ConfigManager")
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

    local appearance = tab:AddSection("Appearance")
    appearance:AddDropdown({ Text = "Theme", Flag = "ui.theme", Options = Theme.names() })
    appearance:AddSwitch({
        Text = "Animated Background",
        Flag = "ui.animatedbg",
        Tooltip = "Moving stars, petals, embers and lights behind the window on the scene themes. Off keeps the still picture (a little lighter on slow devices).",
    })
    appearance:AddDropdown({
        Text = "Toggle Icon",
        Flag = "ui.toggleicon",
        Options = Logo.Icons,
        Tooltip = "The picture on the button that opens and hides the window. Every bee has its own colours, ring and click effect (Windy: wind streaks, Precise: crosshairs, Buoyant: bubbles, Fire: embers ...)",
    })
    appearance:AddSlider({ Text = "UI Scale", Flag = "ui.scale", Min = 50, Max = 150, Step = 5, Suffix = "%" })

    -- An icon from an older list (all 46 bees were offered once) that is gone goes back to the badge.
    local iconKnown = false
    for _, name in ipairs(Logo.Icons) do
        iconKnown = iconKnown or name == Config.get("ui.toggleicon")
    end
    if not iconKnown then
        Config.set("ui.toggleicon", "Atlas X")
    end

    if Config.get("ui.theme") == "Atlas Blue" then
        Config.set("ui.theme", "Classic Blue") -- renamed theme
    end
    Binder.watch("ui.theme", function(name)
        Theme.apply(name)
    end)
    local function updateBackground()
        if window.Backdrop then
            window.Backdrop:SetAnimated(Config.get("ui.animatedbg") ~= false and not Config.get("special.lite"))
        end
    end
    Binder.watch("ui.animatedbg", updateBackground)
    Binder.watch("special.lite", function(enabled)
        window:SetLite(enabled == true)
        updateBackground()
    end)
    Binder.watch("ui.toggleicon", function(name)
        window:SetToggleIcon(name)
    end)
    Binder.watch("ui.scale", function(scale)
        window:SetUserScale((tonumber(scale) or 100) / 100)
    end)
    -- The switch is in Debug, where Atlas has it.
    Binder.watch("ui.mobilebutton", function(visible)
        window:SetToggleButtonVisible(visible ~= false)
    end)
end
