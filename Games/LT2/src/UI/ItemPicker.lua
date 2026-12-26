--[[
    UI/ItemPicker.lua
    The mini window that chooses what to buy: the groups on the left (Game/Catalog) with how many of each are chosen, the things of the
    open group on the right with their price, a search over all of them on top. "Chosen" lists what is chosen, to look it over.

        local picker = ItemPicker.new(window, {
            Title = "Items",
            Items = function() return Shop.list() end,      -- asked whenever it opens
            Get = function() return { [label] = true } end,
            Set = function(chosen) end,
            Sum = function() return "3 kinds, $1,200" end,  -- the line at the bottom
        })
        picker:Open()
        picker:Refresh()        -- the choice or the sum changed elsewhere
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Catalog = require("Game/Catalog")
local Create = require("UI/Create")
local Shop = require("Game/Shop")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local ItemPicker = {}
ItemPicker.__index = ItemPicker

local WIDTH, HEADER, SIDE, PAD = 620, 44, 150, 10 -- px
local MOST = 0.92 -- share of the window it may take
local GROUP, ROW, HEAD, GAP, FOOT = 27, 30, 20, 3, 28
local PRICE = 92
local CHOSEN = "Chosen"

function ItemPicker.new(window, options)
    return setmetatable({ Window = window, Options = options, Group = Catalog.ORDER[1], IsOpen = false }, ItemPicker)
end

local function list(name, parent, position, size)
    return Create("ScrollingFrame", {
        Name = name,
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = "@Text",
        ScrollBarImageTransparency = 0.7,
        Position = position,
        Size = size,
        Parent = parent,
    }, { Create.list(GAP), Create.padding(0, 7, 6, 1) })
end

local function textButton(name, text, parent, kind, position, size, pressed)
    local button = Create("TextButton", {
        Name = name,
        Text = "",
        AutoButtonColor = false,
        AnchorPoint = Vector2.new(1, 0),
        Position = position,
        Size = size,
        Parent = parent,
    }, { Create.corner("Corner") })
    Style.button(button, Create.text({
        Name = "Label",
        Text = text,
        Font = Theme.Fonts.Bold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 2,
        Parent = button,
    }), kind)
    button.MouseButton1Click:Connect(pressed)
    return button
end

local function setText(label, text)
    if label.Text ~= text then
        label.Text = text
    end
end

function ItemPicker:_buildHeader(frame)
    Create.text({
        Name = "Title",
        Text = self.Options.Title,
        Font = Theme.Fonts.Bold,
        TextSize = 15,
        Position = UDim2.fromOffset(14, 0),
        Size = UDim2.fromOffset(SIDE - 14, HEADER),
        Parent = frame,
    })
    self.Search = Create("TextBox", {
        Name = "Search",
        Position = UDim2.fromOffset(SIDE + PAD, 8),
        Size = UDim2.new(1, -SIDE - PAD - 44, 0, HEADER - 16),
        Font = Theme.Fonts.Regular,
        PlaceholderText = "Search all items",
        PlaceholderColor3 = "@Hint",
        Text = "",
        TextColor3 = "@Text",
        TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        Parent = frame,
    }, { Create.corner("Corner"), Create.padding(0, 6, 0, 10) })
    Style.surface(self.Search, "Control", 0.93)
    self.Search:GetPropertyChangedSignal("Text"):Connect(function()
        self:_show()
    end)
    local close = Create("TextButton", {
        Name = "Close",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -4, 0, 4),
        Size = UDim2.fromOffset(36, HEADER - 8),
        Text = "",
        AutoButtonColor = false,
        Parent = frame,
    })
    for _, angle in ipairs({ 45, -45 }) do
        Create("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            BackgroundColor3 = "@SubText",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(12, 2),
            Rotation = angle,
            Parent = close,
        }, { Create.corner(1) })
    end
    close.MouseButton1Click:Connect(function()
        self:Close()
    end)
    for _, line in ipairs({
        { UDim2.fromOffset(0, HEADER - 1), UDim2.new(1, 0, 0, 1) },
        { UDim2.fromOffset(SIDE, HEADER), UDim2.new(0, 1, 1, -HEADER) },
    }) do
        Create("Frame", { Name = "Line", BorderSizePixel = 0, BackgroundColor3 = "@SidebarDivider", Position = line[1], Size = line[2], Parent = frame })
    end
end

-- A line on the left. The number: how many are chosen, else how many there are.
function ItemPicker:_group(name, order)
    local row = { Name = name }
    local over = false
    local button = Create("TextButton", {
        Name = "Group",
        BorderSizePixel = 0,
        BackgroundColor3 = "@Text",
        Size = UDim2.new(1, 0, 0, GROUP),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = order,
        Parent = self.Side,
    }, { Create.corner("Corner") })
    local label = Create.text({
        Name = "Label",
        Text = name,
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(9, 0),
        Size = UDim2.new(1, -40, 1, 0),
        Parent = button,
    })
    row.Count = Create.text({
        Name = "Count",
        Text = "",
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -9, 0, 0),
        Size = UDim2.new(0, 28, 1, 0),
        Parent = button,
    })
    row.Button = button
    Theme.style(button, function(_, _, colors)
        local open = self.Group == name and self.Search.Text == ""
        button.BackgroundTransparency = open and 0.88 or over and 0.94 or 1
        label.Font = open and Theme.Fonts.Bold or Theme.Fonts.Regular
        label.TextColor3 = (open or over) and colors.Text or colors.SubText
        row.Count.TextColor3 = (row.Chosen or 0) > 0 and colors.Accent or colors.Hint
        row.Count.Font = (row.Chosen or 0) > 0 and Theme.Fonts.Bold or Theme.Fonts.Regular
    end)
    Style.hover(button, function(on)
        over = on
        Theme.restyle(button)
    end)
    button.MouseButton1Click:Connect(function()
        self.Group = name
        if self.Search.Text ~= "" then
            self.Search.Text = "" -- shows it
        else
            self:_show()
        end
    end)
    return row
end

-- A thing on the right: a tick box, its name, its price.
function ItemPicker:_item(item, order)
    local row = { Item = item, On = false }
    local over = false
    local button = Create("TextButton", {
        Name = "Item",
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, ROW),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = order,
        Parent = self.List,
    }, { Create.corner("Corner") })
    local box = Create("Frame", {
        Name = "Box",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 8, 0.5, 0),
        Size = UDim2.fromOffset(16, 16),
        Parent = button,
    }, { Create.corner(5) })
    local tick = Create.text({
        Name = "Tick",
        Text = Theme.CheckMark,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 2,
        Parent = box,
    })
    local label = Create.text({
        Name = "Label",
        Text = item.title,
        TextSize = 13,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(33, 0),
        Size = UDim2.new(1, -33 - PRICE - 14, 1, 0),
        Parent = button,
    })
    local price = Create.text({
        Name = "Price",
        Text = "$" .. Shop.commas(item.price),
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -10, 0, 0),
        Size = UDim2.new(0, PRICE, 1, 0),
        Parent = button,
    })
    Theme.style(button, function(_, style, colors)
        local on = row.On
        button.BackgroundColor3 = on and colors.Accent or colors.Control
        button.BackgroundTransparency = on and (over and 0.74 or 0.82) or (over and 0.25 or 0.5)
        Style.paintEdge(button, style, on and colors.Accent or colors.Text, on and 0.55 or 0.95)
        box.BackgroundColor3 = on and colors.Accent or colors.Text
        box.BackgroundTransparency = on and 0 or 0.88
        tick.TextColor3 = Style.onAccent(colors)
        tick.Visible = on
        label.TextColor3 = (on or over) and colors.Text or colors.SubText
        price.TextColor3 = on and colors.Text or colors.Hint
    end)
    Style.hover(button, function(on)
        over = on
        Theme.restyle(button)
    end)
    button.MouseButton1Click:Connect(function()
        local chosen = table.clone(self.Options.Get())
        chosen[item.label] = not chosen[item.label] or nil
        self.Options.Set(chosen)
        self:Refresh()
    end)
    row.Button = button
    return row
end

-- Marks and numbers as they are now.
function ItemPicker:Refresh()
    if not self.IsOpen then
        return
    end
    local chosen, all = self.Options.Get(), 0
    for _, group in ipairs(self.Groups) do
        if group.Name ~= CHOSEN then
            local count, items = 0, self.Sorted[group.Name]
            for _, item in ipairs(items) do
                count += chosen[item.label] and 1 or 0
            end
            all += count
            group.Chosen = count
            setText(group.Count, tostring(count > 0 and count or #items))
        end
    end
    self.Groups[1].Chosen = all
    setText(self.Groups[1].Count, tostring(all))
    for _, group in ipairs(self.Groups) do
        Theme.restyle(group.Button)
    end
    for _, row in ipairs(self.Rows) do
        local on = chosen[row.Item.label] == true
        if row.On ~= on then
            row.On = on
            Theme.restyle(row.Button)
        end
    end
    setText(self.Sum, self.Options.Sum())
end

-- The right side: the open group, what is chosen, or what the search finds.
function ItemPicker:_show()
    for _, child in ipairs(self.List:GetChildren()) do
        if child:IsA("GuiObject") then
            child:Destroy()
        end
    end
    self.Rows = {}
    local query = self.Search.Text:lower():match("^%s*(.-)%s*$")
    local searching = query ~= ""
    local mixed = searching or self.Group == CHOSEN
    local chosen, order = self.Options.Get(), 0
    for _, name in ipairs(Catalog.ORDER) do
        local headed = false
        for _, item in ipairs(self.Sorted[name]) do
            local shown = searching and (item.title:lower():find(query, 1, true) or name:lower():find(query, 1, true))
                or not searching and (name == self.Group or self.Group == CHOSEN and chosen[item.label])
            if shown then
                if mixed and not headed then
                    headed = true
                    order += 1
                    Create.text({
                        Name = "Heading",
                        Text = name,
                        Font = Theme.Fonts.Bold,
                        TextSize = 11,
                        TextColor3 = "@Hint",
                        Size = UDim2.new(1, 0, 0, HEAD),
                        LayoutOrder = order,
                        Parent = self.List,
                    })
                end
                order += 1
                table.insert(self.Rows, self:_item(item, order))
            end
        end
    end
    if #self.Rows == 0 then
        Create.text({
            Name = "Nothing",
            Text = searching and "Nothing found" or self.Group == CHOSEN and "Nothing chosen yet" or "Not sold right now",
            TextColor3 = "@Hint",
            TextSize = 13,
            Size = UDim2.new(1, 0, 0, ROW),
            Parent = self.List,
        })
    end
    self.List.CanvasPosition = Vector2.zero
    self:Refresh()
end

function ItemPicker:_build(overlay)
    local window = self.Window
    self.Sorted = Catalog.sort(self.Options.Items())
    local frame = Create("Frame", {
        Name = "ItemPicker",
        Active = true, -- a press on it must not close it
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, 8),
        Size = UDim2.new(0, math.min(WIDTH, window.Size.X - 20), MOST, 0),
        BackgroundColor3 = "@Section",
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = overlay,
    }, { Create.corner("CardCorner") })
    Style.edge(frame, 0.84)
    self.Frame = frame
    self:_buildHeader(frame)
    self.Side = list("Groups", frame, UDim2.fromOffset(6, HEADER + 7), UDim2.new(0, SIDE - 8, 1, -HEADER - 8))
    self.List = list("Items", frame, UDim2.fromOffset(SIDE + PAD, HEADER + PAD), UDim2.new(1, -SIDE - PAD - 4, 1, -HEADER - PAD * 2 - FOOT - 6))
    self.Groups = { self:_group(CHOSEN, 1) }
    for order, name in ipairs(Catalog.ORDER) do
        if #self.Sorted[name] > 0 then
            table.insert(self.Groups, self:_group(name, order + 1))
        end
    end
    if self.Group ~= CHOSEN and #self.Sorted[self.Group] == 0 then
        self.Group = self.Groups[2] and self.Groups[2].Name or CHOSEN
    end
    self.Sum = Create.text({
        Name = "Sum",
        Text = "",
        TextSize = 12,
        TextColor3 = "@SubText",
        TextTruncate = Enum.TextTruncate.AtEnd,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, SIDE + PAD, 1, -PAD),
        Size = UDim2.new(1, -SIDE - PAD * 2 - 196, 0, FOOT),
        Parent = frame,
    })
    textButton("Clear", "Unselect All", frame, nil, UDim2.new(1, -PAD - 88, 1, -PAD - FOOT), UDim2.fromOffset(98, FOOT), function()
        self.Options.Set({})
        if self.Group == CHOSEN and self.Search.Text == "" then
            self:_show()
        else
            self:Refresh()
        end
    end)
    textButton("Done", "Done", frame, "primary", UDim2.new(1, -PAD, 1, -PAD - FOOT), UDim2.fromOffset(80, FOOT), function()
        self:Close()
    end)
    Animate.tween(frame, { Position = UDim2.fromScale(0.5, 0.5) }, 0.18)
    return frame
end

function ItemPicker:Open()
    if self.IsOpen then
        return
    end
    self.IsOpen = true
    self.Window:OpenOverlay(function(overlay)
        self:_build(overlay)
        self:_show()
        return self.Frame
    end, function()
        self.IsOpen = false
    end)
end

function ItemPicker:Close()
    if self.IsOpen then
        self.Window:CloseOverlay(self.Frame)
    end
end

return ItemPicker
