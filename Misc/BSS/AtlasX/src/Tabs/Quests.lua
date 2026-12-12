--[[
    Tabs/Quests.lua
    Auto Quest (turn-ins) and quest farming ("Quest Settings"), laid out like
    Atlas's Quests tab. Auto Progression is in the Toys tab, as in Atlas.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local AutoQuest = require("Features/Quests/AutoQuest")
local QuestFarming = require("Features/Quests/QuestFarming")

local function colorFieldOptions(color)
    return function()
        local options = { "Auto" }
        for _, field in ipairs(Fields.names()) do
            local info = Data.FieldInfo[field]
            if info and info.color == color then
                table.insert(options, field)
            end
        end
        return options
    end
end

return function(window)
    local tab = window:AddTab({ Name = "Quests", Icon = "Q", Split = true })

    -- Turn-ins ------------------------------------------------------------------
    local quests = tab:AddSection("Quests")
    quests:AddSwitch({ Text = "Auto Quest", Flag = "autoquest.enabled", Tooltip = "Turn in finished quests and take new ones" })
    quests:AddModal({ Text = "Quest Givers", Flag = "autoquest.npcs", Options = Data.QuestGivers })
    quests:AddSlider({ Text = "Check Every", Flag = "autoquest.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
    quests:AddButton({
        Text = "Check Once Now",
        Callback = function()
            AutoQuest.cycle()
            window:Notify("Auto Quest", "Checked the selected quest givers")
        end,
    })

    -- Quest farming (Atlas "Quest Settings") -------------------------------------
    local farming = tab:AddSection("Quest Settings", true)
    farming:AddSwitch({
        Text = "Farm Quests",
        Flag = "autoquest.farm",
        Tooltip = "Farm the field, mobs or minigame the active quests from the selected quest givers ask for",
    })
    local wide = Theme.Sizes.WideControlWidth
    farming:AddDropdown({ Text = "Best Blue Field", Flag = "autoquest.bluefield", Options = colorFieldOptions("Blue"), Width = wide })
    farming:AddDropdown({ Text = "Best Red Field", Flag = "autoquest.redfield", Options = colorFieldOptions("Red"), Width = wide })
    farming:AddDropdown({ Text = "Best White Field", Flag = "autoquest.whitefield", Options = colorFieldOptions("White"), Width = wide })
    farming:AddSwitch({ Text = "Farm Pollen", Flag = "autoquest.pollen" })
    farming:AddSwitch({ Text = "Farm Goo", Flag = "autoquest.goo" })
    farming:AddSwitch({ Text = "Farm Mobs", Flag = "autoquest.mobs" })
    farming:AddSwitch({ Text = "Farm Tokens", Flag = "autoquest.tokens" })
    farming:AddSwitch({ Text = "Farm Puffshrooms", Flag = "autoquest.puffshrooms" })
    farming:AddSwitch({ Text = "Do Memory Match", Flag = "autoquest.memorymatch" })
    local questStatus = farming:AddLabel({ Text = QuestFarming.status(), Sub = true })

    TaskManager:Loop("ui.quests", 2, function()
        questStatus:Set(QuestFarming.status())
    end)

    return tab
end
