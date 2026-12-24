--[[
    UI/QuestList.lua
    Quests with a bar for every task (Quests tab > Quest Progress).

        local list = QuestList.new(section)
        list:Set({ { Title = "Riley Bee: Skirmish", Note = "1 of 2 done", Done = false,
            Tasks = { { Text = "Defeat Ladybugs", Count = "5 / 10", Share = 0.5, Done = false }, ... } }, ... })

    The rows are rebuilt only when the quests or their number of tasks change.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bar = require("UI/Bar")
local Create = require("UI/Create")
local Theme = require("UI/Theme")

local QuestList = {}
QuestList.__index = QuestList

local HEAD = 20 -- px of a quest's title row
local NOTE = 90 -- px for the note beside it
local COUNT = 104 -- px for "313.7M / 313.7M"

function QuestList.new(section)
    local list = setmetatable({ Rows = {}, Signature = "" }, QuestList)
    list.Frame = Create("Frame", {
        Name = "QuestList",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.list(3) })
    Theme.layout(list.Frame, function(_, sizes)
        list.Frame.Size = UDim2.new(1, -sizes.SliderInset, 0, 0)
    end)
    return list
end

local function makeHead(parent, order)
    local frame = Create("Frame", {
        Name = "Quest",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, HEAD),
        LayoutOrder = order,
        Parent = parent,
    })
    return {
        Frame = frame,
        Title = Create.text({
            Name = "Title",
            Font = Theme.Fonts.Bold,
            TextSize = 13,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Size = UDim2.new(1, -NOTE, 1, 0),
            Parent = frame,
        }),
        Note = Create.text({
            Name = "Note",
            TextColor3 = "@SubText",
            TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Right,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -9, 0, 0),
            Size = UDim2.new(0, NOTE - 9, 1, 0),
            Parent = frame,
        }),
    }
end

function QuestList:Set(quests)
    local parts = {}
    for _, quest in ipairs(quests) do
        table.insert(parts, quest.Title .. "#" .. #quest.Tasks)
    end
    local signature = table.concat(parts, "|")
    if signature ~= self.Signature then
        self.Signature = signature
        for _, row in ipairs(self.Rows) do
            row.Head.Frame:Destroy()
            for _, bar in ipairs(row.Bars) do
                bar:Destroy()
            end
        end
        table.clear(self.Rows)
        local order = 0
        for index, quest in ipairs(quests) do
            order += 1
            local row = { Head = makeHead(self.Frame, order), Bars = {} }
            row.Head.Title.Text = quest.Title
            for task = 1, #quest.Tasks do
                order += 1
                row.Bars[task] = Bar.new(self.Frame, order, COUNT)
            end
            self.Rows[index] = row
        end
    end
    for index, quest in ipairs(quests) do
        local row = self.Rows[index]
        if row.Head.Note.Text ~= quest.Note then
            row.Head.Note.Text = quest.Note
        end
        for task, entry in ipairs(quest.Tasks) do
            row.Bars[task]:Set(entry.Text, entry.Count, entry.Share, entry.Done)
        end
    end
end

return QuestList
