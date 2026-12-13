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
local Theme = require("UI/Theme")
local Logo = require("UI/Logo")

return function(window)
    local tab = window:AddTab({ Name = "Special", Split = true })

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
        Tooltip = "The picture on the button that opens and hides the window",
    })
    appearance:AddSlider({ Text = "UI Scale", Flag = "ui.scale", Min = 50, Max = 150, Step = 5, Suffix = "%" })

    Binder.watch("ui.theme", function(name)
        Theme.apply(name)
    end)
    Binder.watch("ui.animatedbg", function(enabled)
        if window.Backdrop then
            window.Backdrop:SetAnimated(enabled ~= false)
        end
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
