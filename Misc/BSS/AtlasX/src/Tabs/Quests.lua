--[[
    Tabs/Quests.lua
    Auto Quest settings.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local AutoQuest = require("Features/Quests/AutoQuest")

return function(window)
    local tab = window:AddTab({ Name = "Quests", Icon = "Q" })

    local quests = tab:AddSection("Auto Quest")
    quests:AddSwitch({ Text = "Enabled", Flag = "autoquest.enabled", Tooltip = "Turn in finished quests and take new ones" })
    quests:AddModal({ Text = "Quest givers", Flag = "autoquest.npcs", Options = Data.QuestGivers })
    quests:AddSlider({ Text = "Check every", Flag = "autoquest.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
    quests:AddButton({
        Text = "Check Once Now",
        Callback = function()
            AutoQuest.cycle()
            window:Notify("Auto Quest", "Checked the selected quest givers")
        end,
    })
    quests:AddLabel({
        Text = "Quests are turned in through the quest-pool remotes. Farming the field a quest asks for is not automated; pick Autofarm fields to match your quests.",
        Sub = true,
    })

    return tab
end
