--[[
    UI/Widgets.lua
    Read-only displays for a card (Home uses them all):

        local now = Widgets.headline(section)               -- a state dot, a bold line, a dim note
        now:Set("Farming Rose Field", "Good", "note")
        local tiles = Widgets.tiles(section, { { "Honey / hour", "Honey" }, { "Uptime" } })
        tiles:Set("Honey", "5M")
        local bag = Widgets.meter(section, "Bag")
        bag:Set(0.62, "620K / 1M")
        local chart = Widgets.columns(section, { Text = "Honey per 10 min", Count = 18, From = "3 h ago" })
        chart:Set({ 0, 120000, ... }, Util.formatNumber)    -- oldest first, the last one is still growing
        local lines = Widgets.lines(section, 5)
        lines:Set({ { "Wealth Clock", "12m 30s", "Good" }, ... })

    Every Set only touches what changed, so a page can refresh once a second.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Pacer = require("Loading/Pacer")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Widgets = {}

local SMALL = 11 -- text size of names above and beside the numbers

-- A transparent block of the card, `height` px high.
local function block(section, name, height)
    Pacer.step()
    local frame = Create("Frame", {
        Name = name,
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    Theme.layout(frame, function(_, sizes)
        frame.Size = UDim2.new(1, -sizes.SliderInset, 0, height)
    end)
    return frame
end

local function setText(label, text)
    text = tostring(text)
    if label.Text ~= text then
        label.Text = text
    end
end

function Widgets.headline(section)
    local widget = { Frame = block(section, "Headline", 20) }
    local dot = Create("Frame", {
        Name = "Dot",
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 1, 0.5, 0),
        Size = UDim2.fromOffset(8, 8),
        Parent = widget.Frame,
    }, { Create.corner(4) })
    local label = Create.text({
        Name = "Text",
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(17, 0),
        Parent = widget.Frame,
    })
    local note = Create.text({
        Name = "Note",
        TextSize = 12,
        TextColor3 = "@Hint",
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Parent = widget.Frame,
    })
    local state

    function widget:Set(text, color, noteText)
        noteText = noteText or ""
        if note.Text ~= noteText or label.Text ~= text then
            local width = noteText ~= "" and Create.textWidth(noteText, 12, note.Font) or 0
            note.Text = noteText
            note.Size = UDim2.new(0, width, 1, 0)
            label.Text = text
            label.Size = UDim2.new(1, -17 - (width > 0 and width + 8 or 0), 1, 0)
        end
        if color ~= state then
            state = color
            Theme.bind(dot, "BackgroundColor3", color)
        end
    end
    widget:Set("", "Disabled")
    return widget
end

-- rows: a list of rows, each a list of tile names.
function Widgets.tiles(section, rows)
    local HEIGHT, GAP = 40, 5
    local widget = { Frame = block(section, "Tiles", #rows * (HEIGHT + GAP) - GAP), Values = {} }
    for y, names in ipairs(rows) do
        for x, name in ipairs(names) do
            local tile = Create("Frame", {
                Name = name,
                BackgroundColor3 = "@Control",
                BorderSizePixel = 0,
                Position = UDim2.new((x - 1) / #names, (x - 1) * GAP / #names, 0, (y - 1) * (HEIGHT + GAP)),
                Size = UDim2.new(1 / #names, -GAP * (#names - 1) / #names, 0, HEIGHT),
                Parent = widget.Frame,
            }, { Create.corner("Corner") })
            Theme.layout(tile, function(_, _, modern)
                tile.BackgroundTransparency = modern and 0.5 or 0
            end)
            Create.text({
                Name = "Name",
                Text = name,
                TextSize = SMALL,
                TextColor3 = "@Hint",
                Position = UDim2.fromOffset(9, 6),
                Size = UDim2.new(1, -14, 0, 12),
                Parent = tile,
            })
            widget.Values[name] = Create.text({
                Name = "Value",
                Text = "-",
                Font = Theme.Fonts.Bold,
                TextSize = 15,
                TextTruncate = Enum.TextTruncate.AtEnd,
                Position = UDim2.fromOffset(9, 19),
                Size = UDim2.new(1, -14, 0, 16),
                Parent = tile,
            })
        end
    end

    function widget:Set(name, text)
        setText(widget.Values[name], text)
    end
    return widget
end

function Widgets.meter(section, name)
    local widget = { Frame = block(section, "Meter", 25) }
    Create.text({
        Name = "Name",
        Text = name,
        TextSize = 12,
        TextColor3 = "@Hint",
        Size = UDim2.new(0.5, 0, 0, 14),
        Parent = widget.Frame,
    })
    local value = Create.text({
        Name = "Value",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Right,
        Position = UDim2.fromScale(0.3, 0),
        Size = UDim2.new(0.7, 0, 0, 14),
        Parent = widget.Frame,
    })
    local track = Create("Frame", {
        Name = "Track",
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(0, 19),
        Size = UDim2.new(1, 0, 0, 6),
        Parent = widget.Frame,
    }, { Create.corner(3) })
    Theme.style(track, function(_, _, colors)
        track.BackgroundColor3 = Theme.mix(colors.Section, colors.Accent, 0.25)
    end)
    local fill = Create("Frame", { Name = "Fill", BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = track }, { Create.corner(3) })
    Style.accent(fill)
    local shown

    function widget:Set(alpha, text)
        alpha = math.floor(math.clamp(alpha, 0, 1) * 200 + 0.5) / 200
        if alpha ~= shown then
            shown = alpha
            fill.Size = UDim2.fromScale(alpha, 1)
            fill.Visible = alpha > 0
        end
        setText(value, text)
    end
    widget:Set(0, "")
    return widget
end

--[[
    A small column chart: one series, so no legend; the title says what it is. The newest column is
    in the accent colour, the others in a dimmer step of it. The best value stands on the right of
    the title; pointing at a column (or tapping it) shows that column's value there instead.
]]
function Widgets.columns(section, options)
    local TITLE, PLOT, AXIS = 16, 40, 13
    local count = options.Count
    local widget = { Frame = block(section, "Columns", TITLE + PLOT + AXIS) }
    local function small(properties)
        properties.TextSize = SMALL
        properties.TextColor3 = properties.TextColor3 or "@Hint"
        properties.Parent = widget.Frame
        return Create.text(properties)
    end
    small({ Name = "Title", Text = options.Text, Size = UDim2.new(0.6, 0, 0, 12) })
    local caption = small({
        Name = "Caption",
        Text = "",
        TextXAlignment = Enum.TextXAlignment.Right,
        Position = UDim2.fromScale(0.4, 0),
        Size = UDim2.new(0.6, 0, 0, 12),
    })
    small({ Name = "From", Text = options.From, Position = UDim2.fromOffset(0, TITLE + PLOT + 2), Size = UDim2.new(0.5, 0, 0, 11) })
    small({
        Name = "To",
        Text = "now",
        TextXAlignment = Enum.TextXAlignment.Right,
        Position = UDim2.new(0.5, 0, 0, TITLE + PLOT + 2),
        Size = UDim2.new(0.5, 0, 0, 11),
    })
    local plot = Create("Frame", {
        Name = "Plot",
        BackgroundTransparency = 1,
        ClipsDescendants = true, -- cuts the rounded lower ends off at the baseline
        Position = UDim2.fromOffset(0, TITLE),
        Size = UDim2.new(1, 0, 0, PLOT),
        Parent = widget.Frame,
    })
    Create("Frame", {
        Name = "Baseline",
        BorderSizePixel = 0,
        BackgroundColor3 = "@SidebarDivider",
        Position = UDim2.new(0, 0, 0, TITLE + PLOT),
        Size = UDim2.new(1, 0, 0, 1),
        Parent = widget.Frame,
    })
    local values, format = {}, tostring
    local best = ""
    local pointed = nil -- the column the caption is about

    local function showCaption()
        local value = pointed and values[pointed]
        setText(caption, value and options.Describe(count - pointed, format(value)) or best)
    end

    local bars = {}
    for index = 1, count do
        local slot = Create("TextButton", {
            Name = "Slot",
            BackgroundTransparency = 1,
            Text = "",
            AutoButtonColor = false,
            Position = UDim2.fromScale((index - 1) / count, 0),
            Size = UDim2.fromScale(1 / count, 1),
            Parent = plot,
        })
        local bar = Create("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.new(0, 1, 1, 3),
            Visible = false,
            Parent = slot,
        }, { Create.corner(3) })
        Theme.style(bar, function(_, _, colors)
            bar.BackgroundColor3 = index == count and colors.Accent or Theme.mix(colors.Section, colors.Accent, pointed == index and 0.8 or 0.5)
        end)
        bars[index] = bar
        local function point(on)
            pointed = on and index or (pointed ~= index and pointed or nil)
            Theme.restyle(bar)
            showCaption()
        end
        slot.MouseEnter:Connect(function()
            point(true)
        end)
        slot.MouseLeave:Connect(function()
            point(false)
        end)
    end

    -- list: oldest first; formatValue(number) -> text
    function widget:Set(list, formatValue)
        format = formatValue or format
        local top = 0
        for _, value in ipairs(list) do
            top = math.max(top, value)
        end
        for index, bar in ipairs(bars) do
            local value = list[#list - count + index]
            values[index] = value
            local height = (value and top > 0) and math.floor(value / top * PLOT + 0.5) or 0
            if height == 0 and value and value > 0 then
                height = 1
            end
            bar.Visible = height > 0
            bar.Size = UDim2.new(1, -2, 0, height + 3)
        end
        best = top > 0 and ("best " .. format(top)) or options.Empty or ""
        showCaption()
    end
    return widget
end

-- `count` lines with a name on the left and a value on the right (`room` px wide, 96 when not given).
function Widgets.lines(section, count, room)
    room = room or 96
    local HEIGHT = 19
    local widget = { Frame = block(section, "Lines", HEIGHT) }
    local rows = {}
    for index = 1, count do
        local position = UDim2.fromOffset(0, (index - 1) * HEIGHT)
        rows[index] = {
            Name = Create.text({
                Name = "Name",
                Text = "",
                TextColor3 = "@SubText",
                TextTruncate = Enum.TextTruncate.AtEnd,
                Position = position,
                Size = UDim2.new(1, -room - 4, 0, HEIGHT),
                Parent = widget.Frame,
            }),
            Value = Create.text({
                Name = "Value",
                Text = "",
                Font = Theme.Fonts.Bold,
                TextXAlignment = Enum.TextXAlignment.Right,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 0, 0, position.Y.Offset),
                Size = UDim2.fromOffset(room, HEIGHT),
                Parent = widget.Frame,
            }),
        }
        Theme.layout(rows[index].Name, function(label, sizes)
            label.TextSize = sizes.SmallTextSize
            rows[index].Value.TextSize = sizes.SmallTextSize
        end)
    end
    local shown

    -- list: { { name, value, palette key of the value's colour or nil }, ... }
    function widget:Set(list)
        local used = math.clamp(#list, 1, count)
        if used ~= shown then
            shown = used
            widget.Frame.Size = UDim2.new(1, -Theme.Sizes.SliderInset, 0, used * HEIGHT)
        end
        for index, row in ipairs(rows) do
            local line = list[index]
            setText(row.Name, line and line[1] or "")
            setText(row.Value, line and line[2] or "")
            local color = line and line[3] or "Text"
            if row.Color ~= color then
                row.Color = color
                Theme.bind(row.Value, "TextColor3", color)
            end
        end
    end
    Theme.layout(widget.Frame, function(frame, sizes)
        frame.Size = UDim2.new(1, -sizes.SliderInset, 0, (shown or 1) * HEIGHT)
    end)
    return widget
end

return Widgets
