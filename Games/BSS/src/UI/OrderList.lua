--[[
    UI/OrderList.lua
    A list whose order matters (the steps of a route, the items of a step): press a row to choose
    it, then Up / Down / Remove under the list (only with Move and Remove).

        local list = OrderList.new(section, {
            Rows = 8,                               -- rows shown before it scrolls
            Select = function(index) end,
            Move = function(from, to) end,          -- Up / Down
            Remove = function(index) end,
        })
        list:Set({ { Text = "Buy Items", Note = "3/12", Color = "Good" }, ... }, selected)

    Color is a palette key for the note. Set only touches the rows that changed.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local OrderList = {}

local ROW, GAP = 24, 3
local NUMBER = 20 -- px for the number in front
local NOTE = 92 -- px for the note

local function makeRow(list, index)
    local row = { Selected = false, Color = "SubText" }
    local button = Create("TextButton", {
        Name = "Row",
        Text = "",
        AutoButtonColor = false,
        BorderSizePixel = 0,
        LayoutOrder = index,
        Size = UDim2.new(1, -5, 0, ROW),
        Parent = list.Scroll,
    }, { Create.corner("Corner") })
    row.Button = button
    row.Number = Create.text({
        Name = "Number",
        Text = tostring(index),
        TextColor3 = "@Hint",
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Center,
        Position = UDim2.fromOffset(3, 0),
        Size = UDim2.new(0, NUMBER, 1, 0),
        Parent = button,
    })
    row.Label = Create.text({
        Name = "Label",
        Text = "",
        TextSize = 12,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(NUMBER + 6, 0),
        Size = UDim2.new(1, -NUMBER - 14, 1, 0),
        Parent = button,
    })
    row.Note = Create.text({
        Name = "Note",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 11,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -8, 0, 0),
        Size = UDim2.new(0, NOTE, 1, 0),
        Parent = button,
    })
    Theme.style(button, function(_, _, colors)
        button.BackgroundColor3 = colors[row.Selected and "Accent" or "Control"]
        button.BackgroundTransparency = row.Selected and 0.7 or 0.5
        row.Label.TextColor3 = colors[row.Selected and "Text" or "SubText"]
        row.Note.TextColor3 = colors[row.Color] or colors.SubText
    end)
    Style.hover(button, function(over)
        button.BackgroundTransparency = over and 0.3 or (row.Selected and 0.7 or 0.5)
    end)
    button.MouseButton1Click:Connect(function()
        list.Options.Select(index)
    end)
    return row
end

function OrderList.new(section, options)
    local list = { Options = options, Rows = {}, Count = 0, Selected = nil }
    list.Frame = Create("Frame", {
        Name = "OrderList",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    list.Scroll = Create("ScrollingFrame", {
        Name = "List",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = "@Text",
        ScrollBarImageTransparency = 0.7,
        Parent = list.Frame,
    }, { Create.list(GAP) })
    function list:Resize()
        list.Shown = math.clamp(list.Count, 1, options.Rows)
        list.Frame.Size = UDim2.new(1, -(list.Inset or 0), 0, list.Shown * (ROW + GAP) - GAP)
    end
    Theme.layout(list.Frame, function(_, sizes)
        list.Inset = sizes.SliderInset
        list:Resize()
    end)

    -- without Move the list is only for choosing: no buttons
    local buttons = options.Move and section:AddRow() or nil
    list.Buttons = buttons and buttons.Frame or nil
    local function act(name, fn)
        if not buttons then
            return
        end
        buttons:AddButton({
            Text = name,
            Kind = name == "Remove" and "danger" or nil,
            Callback = function()
                if list.Selected and list.Selected <= list.Count then
                    fn(list.Selected)
                end
            end,
        })
    end
    act("Up", function(index)
        if index > 1 then
            options.Move(index, index - 1)
        end
    end)
    act("Down", function(index)
        if index < list.Count then
            options.Move(index, index + 1)
        end
    end)
    act("Remove", options.Remove)

    function list:Set(rows, selected)
        for index = #rows + 1, #list.Rows do
            list.Rows[index].Button:Destroy()
            list.Rows[index] = nil
        end
        list.Selected = selected
        for index, data in ipairs(rows) do
            local row = list.Rows[index]
            if not row then
                row = makeRow(list, index)
                list.Rows[index] = row
            end
            local note, color = data.Note or "", data.Color or "SubText"
            if row.Label.Text ~= data.Text then
                row.Label.Text = data.Text
            end
            if row.Note.Text ~= note then
                row.Note.Text = note
                row.Label.Size = UDim2.new(1, -NUMBER - 14 - (note ~= "" and NOTE or 0), 1, 0)
            end
            if row.Selected ~= (index == selected) or row.Color ~= color then
                row.Selected, row.Color = index == selected, color
                Theme.restyle(row.Button)
            end
        end
        if list.Count ~= #rows then
            list.Count = #rows
            list:Resize()
        end
    end

    -- brings a row into view (a step that was just added)
    function list:Show(index)
        local line = ROW + GAP
        list.Scroll.CanvasPosition = Vector2.new(0, math.max(0, index * line - list.Shown * line))
    end
    return list
end

return OrderList
