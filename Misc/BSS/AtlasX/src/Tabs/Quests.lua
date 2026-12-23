--[[
    Tabs/Quests.lua
    Atlas's Quests tab (folders and order from screenshots of Atlas v1.0):
    Auto Quest, one switch per quest giver, and "Quest Settings" for quest
    farming. Auto Progression is in the Toys tab, as in Atlas.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local Fields = require("Game/Fields")
local QuestFarming = require("Features/Quests/QuestFarming")
local QuestTool = require("Features/Quests/QuestTool")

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

local function giverSwitch(section, name, tooltip)
    section:AddSwitch({ Text = "Auto " .. name, Flag = "autoquest.npcs", Member = name, Tooltip = tooltip })
end

return function(window)
    local tab = window:AddTab({ Name = "Quests", Split = true })

    -- Left column ------------------------------------------------------------
    -- [Atlas shot] Auto Quest and the "Auto Claim Quests" list
    local quests = tab:AddSection("Quests")
    quests:AddSwitch({ Text = "Auto Quest", Flag = "autoquest.enabled", Tooltip = "Turn in finished quests and take new ones" })
    quests:AddModal({ Text = "Auto Claim Quests", Flag = "autoquest.npcs", Options = Data.QuestGivers })

    -- [Atlas shot] one switch per quest giver. ToT Hub keeps one list of
    -- quest givers (the same list as "Auto Claim Quests") and does every
    -- quest a giver offers, so a bear in both folders has one setting.
    local main = tab:AddSection("Main Quest Toggles")
    giverSwitch(main, "Black Bear")
    giverSwitch(main, "Mother Bear")
    giverSwitch(main, "Panda Bear")
    giverSwitch(main, "Science Bear")
    giverSwitch(main, "Dapper Bear", "Needs the Dapper Shop to be open to you")
    giverSwitch(main, "Onett")
    giverSwitch(main, "Spirit Bear")

    local repeatable = tab:AddSection("Repeatable Quest Toggles")
    giverSwitch(repeatable, "Black Bear", "Same setting as Main Quest Toggles > Auto Black Bear")
    giverSwitch(repeatable, "Brown Bear")
    giverSwitch(repeatable, "Bucko Bee")
    giverSwitch(repeatable, "Riley Bee")
    giverSwitch(repeatable, "Polar Bear")
    giverSwitch(repeatable, "Honey Bee")

    -- Right column -----------------------------------------------------------
    -- [Atlas shot] in this order
    local farming = tab:AddSection("Quest Settings", true)
    farming:AddSwitch({
        Text = "Farm Quests",
        Flag = "autoquest.farm",
        Tooltip = "Farm the field, mobs or minigame the active quests from the selected quest givers ask for",
    })
    local questStatus = farming:AddLabel({ Text = QuestFarming.status(), Sub = true })
    farming:AddHeading("Fields")
    farming:AddDropdown({ Text = "Best Blue Field", Flag = "autoquest.bluefield", Options = colorFieldOptions("Blue"), Wide = true })
    farming:AddDropdown({ Text = "Best Red Field", Flag = "autoquest.redfield", Options = colorFieldOptions("Red"), Wide = true })
    farming:AddDropdown({ Text = "Best White Field", Flag = "autoquest.whitefield", Options = colorFieldOptions("White"), Wide = true })
    farming:AddDropdown({
        Text = "Goo Method",
        Flag = "autoquest.goomethod",
        Options = { "Passive", "Gumdrops" },
        Wide = true,
        Tooltip = "How a Collect Goo quest task is finished. Passive: farm the field as usual and rely on gummy gear and bees (Gummy Boots, Gummy Bee ...), nothing is used up. Gumdrops: while the task needs goo and you stand in its field, a Gumdrops is dropped about every 2.5 s (needs Gumdrops in your inventory; Passive is used when you have none). Needs Farm Quests and Farm Goo",
    })
    farming:AddHeading("Tasks to do")
    farming:AddSwitch({ Text = "Farm Pollen", Flag = "autoquest.pollen" })
    farming:AddSwitch({ Text = "Farm Goo", Flag = "autoquest.goo" })
    farming:AddSwitch({ Text = "Farm Mobs", Flag = "autoquest.mobs" })
    farming:AddSwitch({
        Text = "Farm Ants",
        Flag = "autoquest.ants",
        Tooltip = "The Ant Field cannot be farmed (it is entered by playing the Ant Challenge). When a quest task asks for it, fly to the Ant Challenge platform, where the game asks for the ticket, and wait there a few seconds (needs Farm Quests and 15 bees)",
    })
    farming:AddSwitch({
        Text = "Farm Rage Tokens",
        Flag = "autoquest.ragetokens",
        Tooltip = "For a Rage token task: farm a field with a bug ready (Rage tokens come out while bees fight) and take Rage tokens first. Needs a bee with the Rage ability",
    })
    farming:AddSwitch({ Text = "Farm Puffshrooms", Flag = "autoquest.puffshrooms" })
    farming:AddSwitch({
        Text = "Farm Blooms",
        Flag = "autoquest.blooms",
        Tooltip = "For a petal task: farm the field with the most Bloom plants of that colour and go for blooms and petals",
    })
    farming:AddSwitch({
        Text = "Do Duped Tokens",
        Flag = "autoquest.dupedtokens",
        Tooltip = "For a Duped Ability token task: stand on duped tokens while farming. Needs a Digital Bee",
    })
    farming:AddSwitch({
        Text = "Do Wind Shrine",
        Flag = "autoquest.windshrine",
        Tooltip = "For a donation task: donate the item and amount set in Toys > Wind Shrine, once every interval set there",
    })
    farming:AddSwitch({ Text = "Do Memory Match", Flag = "autoquest.memorymatch" })
    farming:AddSwitch({
        Text = "Use Old Tool",
        Flag = "autoquest.oldtool",
        Tooltip = "Wear the Quest Collector while a quest's field is farmed, then put your usual one back",
    })
    farming:AddDropdown({ Text = "Quest Collector", Flag = "autoquest.questtool", Options = QuestTool.owned, Wide = true })
    -- ToT Hub
    farming:AddSwitch({ Text = "Farm Tokens", Flag = "autoquest.tokens" })

    tab:Loop("ui.quests", 2, function()
        questStatus:Set(QuestFarming.status())
    end)

    return tab
end
