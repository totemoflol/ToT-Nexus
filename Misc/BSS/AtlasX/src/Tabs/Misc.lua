--[[
    Tabs/Misc.lua
    Movement, player modifiers, utility, performance, codes and webhook.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Codes = require("Features/Misc/Codes")
local Webhook = require("Features/Webhook/Webhook")

return function(window)
    local tab = window:AddTab({ Name = "Misc", Icon = "M", Split = true })

    local movement = tab:AddSection("Movement")
    movement:AddDropdown({ Text = "Travel mode", Flag = "vars.movement", Options = { "Tween", "Walk" } })
    movement:AddSlider({ Text = "Tween speed", Flag = "vars.tweenspeed", Min = 20, Max = 150, Suffix = " st/s" })
    movement:AddSwitch({ Text = "Walk speed", Flag = "vars.walkspeedenabled" })
    movement:AddSlider({ Text = "Walk speed value", Flag = "vars.walkspeed", Min = 16, Max = 120 })
    movement:AddSwitch({ Text = "Jump power", Flag = "vars.jumpenabled" })
    movement:AddSlider({ Text = "Jump power value", Flag = "vars.jumppower", Min = 50, Max = 150 })

    local utility = tab:AddSection("Utility")
    utility:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk" })
    utility:AddSwitch({ Text = "Auto rejoin", Flag = "misc.autorejoin" })
    utility:AddSwitch({ Text = "Disable dangerous triggers", Flag = "misc.safetriggers", Tooltip = "Diamond Mask Hall, Retro portal, 30 Bee Zone pit" })

    local performance = tab:AddSection("Performance", true)
    performance:AddSwitch({ Text = "Disable pollen pop-ups", Flag = "misc.disablepopups" })
    performance:AddSwitch({ Text = "Hide particles", Flag = "misc.hideparticles" })

    local codes = tab:AddSection("Codes", true)
    codes:AddTextbox({ Flag = "misc.codes", Placeholder = "Codes (comma separated)" })
    codes:AddButton({
        Text = "Redeem",
        Callback = function()
            local Config = require("Configuration/ConfigManager")
            local ok, result = Codes.redeem(Config.get("misc.codes"))
            window:Notify("Codes", ok and ("Tried " .. result .. " code(s)") or result)
        end,
    })

    local webhook = tab:AddSection("Discord Webhook", true)
    webhook:AddSwitch({ Text = "Enabled", Flag = "webhook.enabled" })
    webhook:AddTextbox({ Text = "URL", Flag = "webhook.url", Secret = true, Placeholder = "https://discord.com/api/webhooks/..." })
    webhook:AddSlider({ Text = "Every", Flag = "webhook.interval", Min = 5, Max = 180, Step = 5, Suffix = "m" })
    webhook:AddSwitch({ Text = "Ping me", Flag = "webhook.pinguser" })
    webhook:AddTextbox({ Text = "Discord user ID", Flag = "webhook.userid", Placeholder = "123456789" })
    webhook:AddButton({
        Text = "Send Test",
        Callback = function()
            local ok, err = Webhook.send("Atlas X webhook test")
            window:Notify("Webhook", ok and "Test message sent" or tostring(err))
        end,
    })

    return tab
end
