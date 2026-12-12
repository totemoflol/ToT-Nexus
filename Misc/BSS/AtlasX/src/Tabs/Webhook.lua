--[[
    Tabs/Webhook.lua
    Discord webhook reports (Atlas has a Webhook tab of its own).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Webhook = require("Features/Webhook/Webhook")

return function(window)
    local tab = window:AddTab({ Name = "Webhook", Icon = "W", Split = true })

    local webhook = tab:AddSection("Webhook")
    webhook:AddSwitch({ Text = "Enable Webhook", Flag = "webhook.enabled" })
    webhook:AddTextbox({ Flag = "webhook.url", Secret = true, Wide = true, Placeholder = "Webhook URL" })
    webhook:AddSlider({ Text = "Send Every", Flag = "webhook.interval", Min = 5, Max = 180, Step = 5, Suffix = "m" })
    webhook:AddSwitch({ Text = "Ping Me", Flag = "webhook.pinguser" })
    webhook:AddTextbox({ Text = "Discord User ID", Flag = "webhook.userid", Placeholder = "123456789", Wide = true })
    webhook:AddButton({
        Text = "Send Test",
        Callback = function()
            local ok, err = Webhook.send("Atlas X webhook test")
            window:Notify("Webhook", ok and "Test message sent" or tostring(err))
        end,
    })

    local about = tab:AddSection("About Reports", true)
    about:AddLabel({ Text = "Sends honey, honey gained, honey per hour, pollen, conversions, uptime and the current task to a Discord channel.", Sub = true })
    about:AddLabel({ Text = "Imported configs never bring a webhook with them (Atlas's import rule).", Sub = true })

    return tab
end
