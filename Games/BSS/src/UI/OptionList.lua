--[[
    UI/OptionList.lua
    The scrolling list of choices of a dropdown or a picker.

        local list = OptionList.new({
            Parent = frame, Name = "List", Position = ..., Size = ...,  -- properties of the page
        }, {
            Columns = 1,                       -- 2: two side by side (Modern picker)
            IsSelected = function(option) end,
            Pick = function(option) end,       -- pressed
        })
        list:Show(options, "query")   -- builds the rows (only when the options or query changed)
        list:Mark()                   -- shows the current selection on the rows
        list.Height                   -- px the rows need
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Style = require("UI/Style")

local OptionList = {}
OptionList.__index = OptionList

local GAP = 3

function OptionList.new(properties, spec)
    local sizes, modern = Theme.Sizes, Theme.isModern()
    local self = setmetatable({ Spec = spec, Rows = {}, Height = 0 }, OptionList)
    self.RowHeight = modern and 24 or 20 -- [Atlas] DropdownButton: UDim2.new(1, 0, 0, 20)
    self.Gap = modern and GAP or sizes.ControlGap
    self.Columns = modern and spec.Columns or 1
    properties.BackgroundTransparency = 1
    properties.BorderSizePixel = 0
    properties.CanvasSize = UDim2.new()
    properties.AutomaticCanvasSize = Enum.AutomaticSize.Y
    properties.ScrollingDirection = Enum.ScrollingDirection.Y
    properties.ScrollBarThickness = properties.ScrollBarThickness or 3
    properties.ScrollBarImageColor3 = "@SubText"
    properties.ScrollBarImageTransparency = 0.5
    self.Frame = Create("ScrollingFrame", properties)
    if self.Columns > 1 then
        Create("UIGridLayout", {
            CellPadding = UDim2.fromOffset(self.Gap, self.Gap),
            CellSize = UDim2.new(1 / self.Columns, -self.Gap - 3, 0, self.RowHeight),
            SortOrder = Enum.SortOrder.LayoutOrder,
            Parent = self.Frame,
        })
    else
        Create.list(self.Gap).Parent = self.Frame
    end
    return self
end

local function paint(self, row)
    local selected = self.Spec.IsSelected(row.Option) == true
    if selected == row.Selected then
        return
    end
    row.Selected = selected
    local button = row.Button
    if Theme.isModern() then
        button.TextColor3 = Theme.Colors[selected and "Text" or "SubText"]
        button.BackgroundColor3 = Theme.Colors[selected and "Accent" or "Control"]
        button.BackgroundTransparency = selected and 0.72 or 0.5
        if selected and not row.Mark then
            row.Mark = Create.text({
                Name = "Mark",
                Text = Theme.CheckMark,
                TextColor3 = "@Text",
                TextSize = 14,
                TextXAlignment = Enum.TextXAlignment.Right,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 18, 0, 0), -- into the button's right padding
                Size = UDim2.new(0, 16, 1, 0),
                Parent = button,
            })
        elseif row.Mark then
            row.Mark.Visible = selected
        end
    else
        -- [Atlas] "   " .. (selected and "✓ " or "") .. name, GothamBold 14, grey 200
        button.Text = Theme.TextIndent .. (selected and (Theme.CheckMark .. " ") or "") .. tostring(row.Option)
        button.TextColor3 = Theme.Colors[selected and "Text" or "SubText"]
    end
end

function OptionList:Mark()
    for _, row in ipairs(self.Rows) do
        paint(self, row)
    end
end

function OptionList:Show(options, query)
    query = string.lower(query or "")
    for _, row in ipairs(self.Rows) do
        row.Button:Destroy()
    end
    self.Rows = {}
    local sizes, modern = Theme.Sizes, Theme.isModern()
    for _, option in ipairs(options) do
        local text = tostring(option)
        if query == "" or string.find(string.lower(text), query, 1, true) then
            local button = Create("TextButton", {
                Name = "Option",
                BackgroundColor3 = "@Control",
                Size = UDim2.new(1, modern and -6 or -4, 0, self.RowHeight),
                Font = modern and Theme.Fonts.Regular or Theme.Fonts.Bold,
                Text = text,
                TextSize = sizes.LabelTextSize,
                TextXAlignment = Enum.TextXAlignment.Left,
                TextTruncate = Enum.TextTruncate.AtEnd,
                AutoButtonColor = false,
                LayoutOrder = #self.Rows + 1,
                Parent = self.Frame,
            }, { Create.corner(sizes.Corner) })
            if modern then
                Create.padding(0, 26, 0, 9).Parent = button
            end
            button:SetAttribute("Option", text)
            local row = { Option = option, Button = button }
            table.insert(self.Rows, row)
            button.MouseButton1Click:Connect(function()
                self.Spec.Pick(option)
            end)
            if modern then
                Style.hover(button, function(over)
                    button.BackgroundTransparency = over and 0.2 or (row.Selected and 0.72 or 0.5)
                end)
            end
        end
    end
    local lines = math.ceil(#self.Rows / self.Columns)
    self.Height = math.max(lines * (self.RowHeight + self.Gap) - self.Gap, 0)
    self:Mark()
end

return OptionList
