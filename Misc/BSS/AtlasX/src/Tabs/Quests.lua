--[[
    Tabs/Quests.lua
    Auto Quest (turn-ins), Quest Farming and Auto Progression.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local TaskManager = require("Core/TaskManager")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local AutoQuest = require("Features/Quests/AutoQuest")
local QuestFarming = require("Features/Quests/QuestFarming")
local AutoProgression = require("Features/Progression/AutoProgression")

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

    -- Quest farming -------------------------------------------------------------
    local farming = tab:AddSection("Quest Farming")
    farming:AddSwitch({
        Text = "Farm quests",
        Flag = "autoquest.farm",
        Tooltip = "Farm the field, mobs or minigame the active quests from the selected quest givers ask for",
    })
    farming:AddSwitch({ Text = "Pollen", Flag = "autoquest.pollen" })
    farming:AddSwitch({ Text = "Goo", Flag = "autoquest.goo" })
    farming:AddSwitch({ Text = "Defeat monsters", Flag = "autoquest.mobs" })
    farming:AddSwitch({ Text = "Tokens", Flag = "autoquest.tokens" })
    farming:AddSwitch({ Text = "Memory Match", Flag = "autoquest.memorymatch" })
    farming:AddSwitch({ Text = "Puffshrooms", Flag = "autoquest.puffshrooms" })
    farming:AddDropdown({ Text = "White field", Flag = "autoquest.whitefield", Options = colorFieldOptions("White") })
    farming:AddDropdown({ Text = "Red field", Flag = "autoquest.redfield", Options = colorFieldOptions("Red") })
    farming:AddDropdown({ Text = "Blue field", Flag = "autoquest.bluefield", Options = colorFieldOptions("Blue") })
    local questStatus = farming:AddLabel({ Text = QuestFarming.status(), Sub = true })

    -- Auto Progression ------------------------------------------------------------
    local progression = tab:AddSection("Auto Progression", true)
    progression:AddSwitch({
        Text = "Auto Progression",
        Flag = "progression.enabled",
        Tooltip = "Works through the route in order: purchases, bees (hive slots + basic eggs), fields, codes",
    })
    progression:AddSwitch({ Text = "Equip after buying", Flag = "progression.equip" })
    progression:AddTextbox({ Text = "Keep honey", Flag = "progression.keephoney", Numeric = true, Min = 0, Placeholder = "0" })
    progression:AddSwitch({
        Text = "Farm best field",
        Flag = "progression.bestfield",
        Tooltip = "Send Autofarm to the best field your bee count allows (quest farming comes first)",
    })
    progression:AddDropdown({ Text = "Field colour", Flag = "progression.fieldcolor", Options = { "Any", "White", "Red", "Blue" } })
    progression:AddSlider({ Text = "Check every", Flag = "progression.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
    local progressionStatus = progression:AddLabel({ Text = AutoProgression.status(), Sub = true })

    local routeSection = tab:AddSection("Progression Route", true)
    routeSection:AddLabel({
        Text = 'Atlas route format (config toys.route): [{"Type":"Purchase","Data":["Rake","Jar"]},{"Type":"Bees","Data":10},{"Type":"Field","Data":["Clover Field"]}]',
        Sub = true,
    })
    local routeBox = routeSection:AddTextbox({ Placeholder = "Paste route JSON here" })
    local routeRow = routeSection:AddRow()
    routeRow:AddButton({
        Text = "Import",
        Callback = function()
            local _, message = AutoProgression.importRoute(routeBox:Get())
            window:Notify("Auto Progression", message)
        end,
    })
    routeRow:AddButton({
        Text = "Export",
        Callback = function()
            local json = AutoProgression.exportRoute()
            if Env.setclipboard and json then
                Env.setclipboard(json)
                window:Notify("Auto Progression", "Exported route to clipboard")
            else
                routeBox:Set(json or "")
                window:Notify("Auto Progression", "Clipboard unavailable; route placed in the box")
            end
        end,
    })
    local resetRow = routeSection:AddRow()
    resetRow:AddButton({
        Text = "Reset Route",
        Callback = function()
            AutoProgression.resetRoute()
            window:Notify("Auto Progression", "Using the built-in route")
        end,
    })
    resetRow:AddButton({
        Text = "Reset Progress",
        Danger = true,
        Callback = function()
            AutoProgression.resetProgress()
            window:Notify("Auto Progression", "Route progress reset")
        end,
    })

    TaskManager:Loop("ui.quests", 2, function()
        questStatus:Set(QuestFarming.status())
        progressionStatus:Set(AutoProgression.status())
    end)

    return tab
end
