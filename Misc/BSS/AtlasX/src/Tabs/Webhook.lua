--[[
    Tabs/Webhook.lua
    Atlas's Webhook tab. There is no screenshot of it, so the Atlas controls
    come from Atlas's webhook.* config keys and handlers ("Send Quest Done",
    "Dashboard"). " !" marks Atlas features Atlas X does not have yet.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Webhook = require("Features/Webhook/Webhook")

return function(window)
    local tab = window:AddTab({ Name = "Webhook", Split = true })

    local webhook = tab:AddSection("Webhook")
    webhook:AddSwitch({ Text = "Enable Webhook", Flag = "webhook.enabled" })
    webhook:AddTextbox({ Flag = "webhook.url", Secret = true, Wide = true, Placeholder = "Webhook URL" })
    webhook:AddSwitch({ Text = "Send Items", Flag = "webhook.items", Tooltip = "Add your inventory to each message" })
    webhook:AddSwitch({ Text = "Send Planters", Flag = "webhook.planters", Tooltip = "Add your planters in the fields and how grown they are" })
    webhook:AddSwitch({ Text = "Send Nectars", Flag = "webhook.nectars", Tooltip = "Add the nectar buffs and their time left" })
    webhook:AddSwitch({ Text = "Send Stickers", Flag = "webhook.stickers", Tooltip = "Send a message when you collect a sticker" })
    webhook:AddSwitch({ Text = "Send Dapper Shop", Flag = "webhook.dappershop", Tooltip = "Add what the Dapper Bear's shop offers and when it changes" })
    webhook:AddSwitch({ Text = "Send Drives", Flag = "webhook.drives", Tooltip = "Add the drives you hold" })
    webhook:AddSwitch({ Text = "Send Balloon", Flag = "webhook.balloon", Tooltip = "Add the pollen in your hive balloon and the Balloon Blessing" })
    webhook:AddSwitch({ Text = "Send Honey Graph", Flag = "webhook.graph", Tooltip = "Add a small text graph of the honey made every 10 minutes" })
    webhook:AddSwitch({ Text = "Send Quest Done", Flag = "webhook.questdone", Tooltip = "Send a message when a quest is turned in" })
    -- Atlas X
    webhook:AddSlider({ Text = "Send Every", Flag = "webhook.interval", Min = 5, Max = 180, Step = 5, Suffix = "m" })
    webhook:AddSwitch({ Text = "Ping Me", Flag = "webhook.pinguser" })
    webhook:AddTextbox({ Text = "Discord User ID", Flag = "webhook.userid", Placeholder = "123456789", Wide = true })
    webhook:AddButton({
        Text = "Send Test",
        Callback = function()
            -- built in its own thread: the report reads game modules, which lowers
            -- the permissions of the thread doing it (the window needs ours)
            local done, ok, err = false, false, nil
            task.spawn(function()
                ok, err = Webhook.send("Webhook test")
                done = true
            end)
            local deadline = os.clock() + 20
            while not done and os.clock() < deadline do
                task.wait(0.1)
            end
            window:Notify("Webhook", ok and "Test message sent" or tostring(err or "No answer"))
        end,
    })
    webhook:AddLabel({ Text = "Sends honey, honey gained, honey per hour, pollen, conversions, uptime and the current task.", Sub = true })
    webhook:AddLabel({ Text = "Imported configs never bring a webhook with them.", Sub = true })

    -- Atlas's online dashboard (a third-party service Atlas X does not use)
    local dashboard = tab:AddSection("Dashboard", true, true, { Missing = true })
    dashboard:AddMissing("Switch", "Dashboard", { Note = "Not available." })
    dashboard:AddMissing("Textbox", "Dashboard Key", { Note = "Not available." })

    return tab
end
