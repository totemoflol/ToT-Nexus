--[[
    Tabs/Quests.lua
    left   Quests: who gives them, and what is done for them
    right  Quest Progress: every task of the open quests
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local Fields = require("Game/Fields")
local QuestFarming = require("Features/Quests/QuestFarming")
local QuestTool = require("Features/Quests/QuestTool")
local Pacer = require("Loading/Pacer")
local QuestList = require("UI/QuestList")
local Notes = require("Tabs/Notes")

local TASKS = {
    { Text = "Pollen", Flag = "autoquest.pollen" },
    { Text = "Goo", Flag = "autoquest.goo" },
    { Text = "Tokens", Flag = "autoquest.tokens", Tooltip = "picks up the kind the quest asks for first" },
    { Text = "Mobs", Flag = "autoquest.mobs", Tooltip = "goes to the mob's field while one is up" },
    { Text = "Puffshrooms", Flag = "autoquest.puffshrooms" },
    { Text = "Memory Match", Flag = "autoquest.memorymatch" },
    { Text = "Feed Bees", Flag = "autoquest.feedbees", Tooltip = "raises bees with your Treats when a quest wants higher levels, and feeds them the fruit a quest asks for" },
    { Text = "Use Items", Flag = "autoquest.useitems", Tooltip = "uses up what the quest wants, such as Cloud Vials or Field Dice" },
    { Text = "Wind Shrine", Flag = "autoquest.windshrine", Tooltip = "gives it what the quest wants donated" },
    { Text = "Rage Tokens", Flag = "autoquest.ragetokens", Tooltip = "farms a field with a bug ready. Needs a bee with the Rage ability" },
    { Text = "Blooms", Flag = "autoquest.blooms", Tooltip = "farms the field with the most Bloom plants of that colour" },
    { Text = "Duped Tokens", Flag = "autoquest.dupedtokens", Tooltip = "needs a Digital Bee" },
    { Text = "Ants", Flag = "autoquest.ants", Tooltip = "flies to the Ant Challenge platform, where the game asks for the ticket, and waits a few seconds (15 bees)" },
}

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
    local tab = window:AddTab({ Name = "Quests", Split = true })

    local quests = tab:AddCard("Quests")
    quests:AddSwitch({ Text = "Auto Quest", Flag = "autoquest.enabled", Tooltip = "Turns in finished quests and takes new ones from the Quest Givers you ticked" })
    quests:AddModal({ Text = "Quest Givers", Flag = "autoquest.npcs", Options = Data.QuestGivers, Tooltip = "The bears and bees whose quests are taken, done and turned in. Dapper Bear needs his shop to be open to you" })
    quests:AddFeature({
        Text = "Farm Quests",
        Flag = "autoquest.farm",
        Tooltip = "Does what the open quests of your quest givers ask for",
        Detail = Notes.on(TASKS),
        Wide = true,
        Settings = function(page)
            page:AddChips({ Text = "Tasks To Do", Items = TASKS })
            page:AddHeading("Fields for colour tasks")
            for _, color in ipairs({ "Blue", "Red", "White" }) do
                page:AddDropdown({ Text = color, Flag = ("autoquest.%sfield"):format(color:lower()), Options = colorFieldOptions(color), Wide = true })
            end
            local how = page.Right
            how:AddDropdown({
                Text = "Goo Comes From",
                Flag = "autoquest.goomethod",
                Options = { "Passive", "Gumdrops" },
                Wide = true,
                Tooltip = "Passive: farm the field as usual and rely on gummy gear and bees (Gummy Boots, Gummy Bee ...), nothing is used up. Gumdrops: while the task needs goo and you stand in its field, a Gumdrops is dropped about every 2.5 s (Passive is used when you have none)",
            })
            how:AddTextbox({
                Text = "Buy Treats For",
                Flag = "autoquest.treatlimit",
                Numeric = true,
                Short = true,
                Min = 0,
                Placeholder = "0",
                Tooltip = "The most honey one quest task may cost in Treats when you have too few. 0 = none are bought. A Treat costs up to 10k: a bee needs 100 of them for level 5, 2,000 for level 7, 8,000 for level 8",
            })
            how:AddSwitch({
                Text = "Wear Another Collector",
                Flag = "autoquest.oldtool",
                Tooltip = "Wear the Collector For Quests while a quest's field is farmed, then put your usual one back",
            })
            how:AddDropdown({ Text = "Collector For Quests", Flag = "autoquest.questtool", Options = QuestTool.owned, Wide = true })
        end,
    })
    local questStatus = quests:AddLabel({ Text = QuestFarming.status(), Sub = true })

    local progress = tab:AddCard("Quest Progress", true)
    local questList = QuestList.new(progress)
    local progressNote = progress:AddLabel({ Text = "Reading your quests", Sub = true })

    tab:Loop("ui.quests", 2, function()
        questStatus:Set(QuestFarming.status())
        if not Pacer.isComplete() then
            return
        end
        local list, others = QuestFarming.overview()
        questList:Set(list or {})
        local note = not list and "Your quests cannot be read yet"
            or others > 0 and ("%d more from quest givers you have not ticked"):format(others)
            or #list == 0 and "No quest is open" or ""
        progressNote:Set(note)
        progress:SetShown(progressNote.Frame, note ~= "")
    end)

    return tab
end
