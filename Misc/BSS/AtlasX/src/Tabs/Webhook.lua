--[[
    Tabs/Webhook.lua
    Atlas's Webhook tab. There is no screenshot of it, so the Atlas controls
    come from Atlas's webhook.* config keys and handlers ("Send Quest Done",
    "Dashboard"). " !" marks Atlas features Atlas X does not have yet.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Webhook = require("Features/Webhook/Webhook")

return function(window)
    local tab = window:AddTab({ Name = "Webhook", Icon = "W", Split = true })

    local webhook = tab:AddSection("Webhook")
    webhook:AddSwitch({ Text = "Enable Webhook", Flag = "webhook.enabled" })
    webhook:AddTextbox({ Flag = "webhook.url", Secret = true, Wide = true, Placeholder = "Webhook URL" })
    webhook:AddMissing("Switch", "Send Items")
    webhook:AddMissing("Switch", "Send Planters")
    webhook:AddMissing("Switch", "Send Nectars")
    webhook:AddMissing("Switch", "Send Stickers")
    webhook:AddMissing("Switch", "Send Dapper Shop")
    webhook:AddMissing("Switch", "Send Drives")
    webhook:AddMissing("Switch", "Send Balloon")
    webhook:AddMissing("Switch", "Send Honey Graph")
    webhook:AddMissing("Switch", "Send Quest Done")
    -- Atlas X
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
    webhook:AddLabel({ Text = "Sends honey, honey gained, honey per hour, pollen, conversions, uptime and the current task.", Sub = true })
    webhook:AddLabel({ Text = "Imported configs never bring a webhook with them (Atlas's import rule).", Sub = true })

    -- Atlas's online dashboard (a third-party service Atlas X does not use)
    local dashboard = tab:AddSection("Dashboard", true, true, { Missing = true })
    dashboard:AddMissing("Switch", "Dashboard", { Note = "Atlas X does not send data to Atlas's online dashboard." })
    dashboard:AddMissing("Textbox", "Dashboard Key", { Note = "Atlas X does not send data to Atlas's online dashboard." })

    return tab
end
