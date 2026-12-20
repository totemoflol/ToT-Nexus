--[[
    UI/CompList.lua
    The list of bees a hive comp needs (Hive tab > Comps): one bar per bee type with its name on the
    left and "have/need" on the right. The bar fills as bees are found; a bee type that is complete
    turns its name, its count and its bar green.

        local list = CompList.new(section)
        list:Set(rows)          -- rows from HiveComps.rows(comp, owned): { type, need, have, done, manual }
        list:SetSummary(have, need)   -- one more bar on top: "Comp progress"
        list.OnSelect = function(row) end   -- called with the row of a bee type when its bar is pressed

    The bars are rebuilt only when the bees of the list change; every later Set just moves the fills.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")

local CompList = {}

local DONE_TEXT = Color3.fromRGB(110, 220, 130) -- the colour of a finished bee type's name and count
local DONE_FILL = Color3.fromRGB(46, 125, 50)
local MANUAL_NOTE = " (event)"

-- "PreciseBee" -> "Precise Bee"
local function displayName(beeType)
    local name = string.gsub(tostring(beeType), "Bee$", "")
    name = string.gsub(name, "(%l)(%u)", "%1 %2")
    return name .. " Bee"
end
CompList.displayName = displayName

local function makeBar(parent, order)
    local bar = Create("TextButton", {
        Name = "CompBar",
        Text = "",
        AutoButtonColor = false,
        BackgroundColor3 = Theme.Colors.Control,
        ClipsDescendants = true,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        LayoutOrder = order,
        Parent = parent,
    }, { Create.corner(Theme.Sizes.Corner) })
    local fill = Create("Frame", {
        Name = "Indicator",
        BorderSizePixel = 0,
        BackgroundColor3 = Theme.Colors.SliderFill,
        Size = UDim2.fromScale(0, 1),
        Parent = bar,
    }, { Create.corner(Theme.Sizes.Corner) })
    local name = Create.text({
        Name = "Label",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(9, 0),
        Size = UDim2.new(1, -78, 1, 0),
        ZIndex = 2,
        Parent = bar,
    })
    local count = Create.text({
        Name = "Count",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -9, 0, 0),
        Size = UDim2.new(0, 68, 1, 0),
        ZIndex = 2,
        Parent = bar,
    })
    return { Bar = bar, Fill = fill, Name = name, Count = count }
end

local function paint(entry, text, have, need, done)
    entry.Name.Text = text
    entry.Count.Text = ("%d/%d"):format(have, need)
    entry.Fill.Size = UDim2.fromScale(need > 0 and math.clamp(have / need, 0, 1) or 0, 1)
    entry.Fill.BackgroundColor3 = done and DONE_FILL or Theme.Colors.SliderFill
    entry.Name.TextColor3 = done and DONE_TEXT or Theme.Colors.SubText
    entry.Count.TextColor3 = done and DONE_TEXT or Theme.Colors.SubText
end

function CompList.new(section)
    local list = { Entries = {}, Signature = nil }
    local frame = Create("Frame", {
        Name = "CompList",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -Theme.Sizes.SliderInset, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.list(3) })
    list.Frame = frame

    local summary = makeBar(frame, 0)
    list.Summary = summary
    paint(summary, "Comp progress", 0, 0, false)

    function list:SetSummary(have, need)
        paint(summary, "Comp progress", have, need, need > 0 and have >= need)
    end

    -- rows: HiveComps.rows(comp, owned)
    function list:Set(rows)
        local parts = {}
        for _, row in ipairs(rows) do
            table.insert(parts, row.type .. ":" .. row.need .. (row.manual and "m" or ""))
        end
        local signature = table.concat(parts, ",")
        if signature ~= list.Signature then
            for _, entry in ipairs(list.Entries) do
                entry.Bar:Destroy()
            end
            table.clear(list.Entries)
            for index, row in ipairs(rows) do
                local entry = makeBar(frame, index)
                entry.Row = row
                entry.Bar.MouseButton1Click:Connect(function()
                    if list.OnSelect then
                        list.OnSelect(entry.Row)
                    end
                end)
                table.insert(list.Entries, entry)
            end
            list.Signature = signature
        end
        for index, row in ipairs(rows) do
            local entry = list.Entries[index]
            entry.Row = row
            paint(entry, displayName(row.type) .. (row.manual and MANUAL_NOTE or ""), row.have, row.need, row.done)
        end
    end

    return list
end

return CompList
