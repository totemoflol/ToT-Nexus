--[[
    UI/CompList.lua
    The list of bees a hive comp needs (Hive tab > Comps): one bar per bee type with its name on the
    left and "have/need" on the right. The bar fills as bees are found; a bee type that is complete
    turns its name, its count and its bar green.

        local list = CompList.new(section)
        list:Set(rows)                -- rows from HiveComps.rows(comp, owned): { type, need, have, done, manual }
        list:SetSummary(have, need)   -- one more bar on top: "Comp progress" (hidden while need is 0)

    The bars are rebuilt only when the bees of the list change; every later Set just moves the fills.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local BeePicker = require("UI/BeePicker")
local Create = require("UI/Create")
local Theme = require("UI/Theme")

local CompList = {}

local DONE_FILL = Color3.fromRGB(46, 125, 50) -- Classic
local MANUAL_NOTE = " (event)"

local function makeBar(parent, order)
    local entry = { Done = false }
    local bar = Create("Frame", {
        Name = "CompBar",
        BackgroundColor3 = "@Control",
        BorderSizePixel = 0,
        LayoutOrder = order,
        Parent = parent,
    }, { Create.corner("Corner") })
    local fill = Create("Frame", {
        Name = "Indicator",
        BorderSizePixel = 0,
        Size = UDim2.fromScale(0, 1),
        Parent = bar,
    }, { Create.corner("Corner") })
    entry.Bar, entry.Fill = bar, fill
    entry.Name = Create.text({ Name = "Label", TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2, Parent = bar })
    entry.Count = Create.text({
        Name = "Count",
        Font = Theme.Fonts.Bold,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -9, 0, 0),
        Size = UDim2.new(0, 60, 1, 0),
        ZIndex = 2,
        Parent = bar,
    })
    Theme.layout(bar, function(_, sizes, modern)
        bar.Size = UDim2.new(1, 0, 0, modern and 20 or sizes.ControlHeight)
        entry.Name.Font = modern and Theme.Fonts.Regular or Theme.Fonts.Bold
        entry.Name.TextSize = modern and 12 or sizes.TextSize
        entry.Count.TextSize = modern and 12 or sizes.TextSize
        entry.Name.Position = UDim2.fromOffset(9, 0)
        entry.Name.Size = UDim2.new(1, -78, 1, 0)
    end)
    Theme.style(bar, function(_, style, colors)
        local modern = style == "Modern"
        bar.BackgroundTransparency = modern and 0.55 or 0
        fill.BackgroundTransparency = modern and 0.6 or 0
        fill.BackgroundColor3 = entry.Done and (modern and colors.Good or DONE_FILL) or (modern and colors.Accent or colors.SliderFill)
        entry.Name.TextColor3 = entry.Done and colors.Good or colors.SubText
        entry.Count.TextColor3 = entry.Done and colors.Good or colors.SubText
    end)
    return entry
end

local function show(entry, text, have, need, done)
    local count = ("%d/%d"):format(have, need)
    if entry.Name.Text ~= text or entry.Count.Text ~= count then
        entry.Name.Text = text
        entry.Count.Text = count
        entry.Fill.Size = UDim2.fromScale(need > 0 and math.clamp(have / need, 0, 1) or 0, 1)
    end
    if entry.Done ~= done then
        entry.Done = done
        Theme.restyle(entry.Bar)
    end
end

function CompList.new(section)
    local list = { Entries = {}, Signature = nil }
    local frame = Create("Frame", {
        Name = "CompList",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.list(3) })
    Theme.layout(frame, function(_, sizes)
        frame.Size = UDim2.new(1, -sizes.SliderInset, 0, 0)
    end)
    list.Frame = frame
    list.Summary = makeBar(frame, 0)

    function list:SetSummary(have, need)
        list.Summary.Bar.Visible = need > 0
        show(list.Summary, "Comp progress", have, need, need > 0 and have >= need)
    end
    list:SetSummary(0, 0)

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
            for index in ipairs(rows) do
                list.Entries[index] = makeBar(frame, index)
            end
            list.Signature = signature
        end
        for index, row in ipairs(rows) do
            show(list.Entries[index], BeePicker.displayName(row.type) .. (row.manual and MANUAL_NOTE or ""), row.have, row.need, row.done)
        end
    end

    return list
end

return CompList
