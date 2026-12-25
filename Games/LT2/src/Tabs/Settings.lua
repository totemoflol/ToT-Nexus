--[[
    Tabs/Settings.lua
    How the window looks and closing the script.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Logo = require("UI/Logo")
local Theme = require("UI/Theme")

return function(window, app)
    local tab = window:AddTab({ Name = "Settings", Split = true })

    local look = tab:AddSection("Appearance")
    look:AddDropdown({ Text = "Theme", Flag = "ui.theme", Options = Theme.names(), Wide = true })
    look:AddSwitch({ Text = "Animated Background", Flag = "ui.animatedbg", Tooltip = "Off keeps the picture behind the window still, a little lighter on slow devices" })
    look:AddDropdown({ Text = "Toggle Icon", Flag = "ui.toggleicon", Options = Logo.Icons, Wide = true, Tooltip = "The picture on the round button that opens and hides the window" })
    look:AddSlider({ Text = "UI Scale", Flag = "ui.scale", Min = 50, Max = 150, Step = 5, Suffix = "%" })

    local use = tab:AddSection("Window", true)
    use:AddKeybind({ Text = "Toggle Key", Flag = "ui.togglekey" })
    use:AddSwitch({ Text = "Mini Status", Flag = "ui.ministatus", Tooltip = "While the window is hidden, the round button shows your money" })
    use:AddSwitch({ Text = "Messages", Flag = "ui.notifications" })
    use:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk", Tooltip = "Stops Roblox from removing you after 20 minutes without input" })
    local updates = tab:AddCard("Updates", true)
    updates:AddSwitch({ Text = "Auto Update", Flag = "ui.autoupdate", Tooltip = "Looks on GitHub every 20 seconds and starts a new version by itself, at a moment it spoils nothing. Off: it still looks, and Update Now starts it" })
    updates:AddButton({ Text = "Update Now", Tooltip = "Starts the new version at once, when there is one", Callback = function()
        app.updateNow = true
    end })
    updates:AddLabel({ Text = "Version " .. Info.Version, Sub = true })
    local line = updates:AddLabel({ Text = app.watch:Status(), Sub = true })
    tab:Loop("ui.version", 2, function()
        local text = app.watch:Status()
        if not Config.get("ui.autoupdate") and not app.updateNow then
            text = text:gsub("starts as soon as the character is done", "waits for Update Now")
        end
        line:Set(text)
    end)
    use:AddButton({ Text = "Close ToT Hub", Kind = "danger", Confirm = "Press again to close", Callback = app.unload })
end
