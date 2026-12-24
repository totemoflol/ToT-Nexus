--[[
    UI/AccountList.lua
    The accounts of the Accounts tab, one press-able row each: the name and what it is doing, on the right a
    number and its state.

        local list = AccountList.new(section, function(key) end)     -- a row was pressed
        list:Set({ { Key = "TOTBALT1", Name = "TOTBALT1", Text = "Farming Rose Field", Value = "12.3M / h",
                     Note = "", Color = nil or a palette key for Text and Note } }, "TOTBALT1")
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local AccountList = {}

local ROW, GAP = 40, 4
local VALUE = 96 -- px for the number

local function makeRow(list, index)
    local row = { Selected = false }
    local button = Create("TextButton", {
        Name = "Account",
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, (index - 1) * (ROW + GAP)),
        Size = UDim2.new(1, 0, 0, ROW),
        Parent = list.Frame,
    }, { Create.corner("Corner") })
    row.Button = button
    local function text(name, y, right, properties)
        properties.Name = name
        properties.Text = ""
        properties.TextTruncate = Enum.TextTruncate.AtEnd
        properties.Position = right and UDim2.new(1, -VALUE - 9, 0, y) or UDim2.fromOffset(10, y)
        properties.Size = right and UDim2.fromOffset(VALUE, 16) or UDim2.new(1, -VALUE - 26, 0, 16)
        properties.TextXAlignment = right and Enum.TextXAlignment.Right or Enum.TextXAlignment.Left
        properties.Parent = button
        return Create.text(properties)
    end
    row.Name = text("Label", 4, false, { Font = Theme.Fonts.Bold, TextSize = 13 })
    row.Text = text("Text", 20, false, { TextSize = 11 })
    row.Value = text("Value", 4, true, { Font = Theme.Fonts.Bold, TextSize = 12 })
    row.Note = text("Note", 20, true, { TextSize = 11 })
    Theme.style(button, function(_, style, colors)
        button.BackgroundColor3 = colors[row.Selected and "Accent" or "Control"]
        button.BackgroundTransparency = row.Selected and 0.78 or 0.5
        Style.paintEdge(button, style, row.Selected and colors.Accent or colors.Text, row.Selected and 0.45 or 0.94)
        row.Name.TextColor3 = colors.Text
        row.Value.TextColor3 = colors.Text
        row.Text.TextColor3 = colors[row.Color] or colors.Hint
        row.Note.TextColor3 = colors[row.Color] or colors.Hint
    end)
    Style.hover(button, function(over)
        button.BackgroundTransparency = row.Selected and 0.78 or over and 0.3 or 0.5
    end)
    button.MouseButton1Click:Connect(function()
        list.Select(row.Key)
    end)
    return row
end

function AccountList.new(section, select)
    local list = { Rows = {}, Select = select }
    list.Frame = Create("Frame", {
        Name = "AccountList",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    local function resize()
        list.Frame.Size = UDim2.new(1, -(list.Inset or 0), 0, math.max(#list.Rows * (ROW + GAP) - GAP, 0))
    end
    Theme.layout(list.Frame, function(_, sizes)
        list.Inset = sizes.SliderInset
        resize()
    end)

    function list:Set(rows, selected)
        for index = #rows + 1, #list.Rows do
            list.Rows[index].Button:Destroy()
            list.Rows[index] = nil
        end
        for index, data in ipairs(rows) do
            local row = list.Rows[index]
            if not row then
                row = makeRow(list, index)
                list.Rows[index] = row
            end
            row.Key = data.Key
            for _, name in ipairs({ "Name", "Text", "Value", "Note" }) do
                local shown = tostring(data[name] or "")
                if row[name].Text ~= shown then
                    row[name].Text = shown
                end
            end
            if row.Selected ~= (data.Key == selected) or row.Color ~= data.Color then
                row.Selected, row.Color = data.Key == selected, data.Color
                Theme.restyle(row.Button)
            end
        end
        resize()
    end
    return list
end

return AccountList
