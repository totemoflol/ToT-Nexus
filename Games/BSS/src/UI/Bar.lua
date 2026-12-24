--[[
    UI/Bar.lua
    A thin bar with a text on the left and a count on the right. The fill shows how far it is; what
    is done turns green (Hive tab > Comps, Quests tab > Quest Progress).

        local bar = Bar.new(parent, layoutOrder, countWidth)   -- countWidth: px for the count, default 60
        bar:Set("Ladybugs", "5 / 10", 0.5, false)              -- text, count, share 0-1, done

    Set only touches what changed.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Theme = require("UI/Theme")

local Bar = {}
Bar.__index = Bar

local DONE_FILL = Color3.fromRGB(46, 125, 50) -- Classic
local SIDE = 9 -- px left and right of the texts

function Bar.new(parent, order, countWidth)
    local bar = setmetatable({ Done = false, Share = 0 }, Bar)
    countWidth = countWidth or 60
    local frame = Create("Frame", {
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
        Parent = frame,
    }, { Create.corner("Corner") })
    bar.Frame, bar.Fill = frame, fill
    bar.Name = Create.text({ Name = "Label", TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 2, Parent = frame })
    bar.Count = Create.text({
        Name = "Count",
        Font = Theme.Fonts.Bold,
        TextXAlignment = Enum.TextXAlignment.Right,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -SIDE, 0, 0),
        Size = UDim2.new(0, countWidth, 1, 0),
        ZIndex = 2,
        Parent = frame,
    })
    Theme.layout(frame, function(_, sizes, modern)
        frame.Size = UDim2.new(1, 0, 0, modern and 20 or sizes.ControlHeight)
        bar.Name.Font = modern and Theme.Fonts.Regular or Theme.Fonts.Bold
        bar.Name.TextSize = modern and 12 or sizes.TextSize
        bar.Count.TextSize = modern and 12 or sizes.TextSize
        bar.Name.Position = UDim2.fromOffset(SIDE, 0)
        bar.Name.Size = UDim2.new(1, -(countWidth + 2 * SIDE), 1, 0)
    end)
    Theme.style(frame, function(_, style, colors)
        local modern = style == "Modern"
        frame.BackgroundTransparency = modern and 0.55 or 0
        fill.BackgroundTransparency = modern and 0.6 or 0
        fill.BackgroundColor3 = bar.Done and (modern and colors.Good or DONE_FILL) or (modern and colors.Accent or colors.SliderFill)
        bar.Name.TextColor3 = bar.Done and colors.Good or colors.SubText
        bar.Count.TextColor3 = bar.Done and colors.Good or colors.SubText
    end)
    return bar
end

function Bar:Set(text, count, share, done)
    if self.Name.Text ~= text then
        self.Name.Text = text
    end
    if self.Count.Text ~= count then
        self.Count.Text = count
    end
    if self.Share ~= share then
        self.Share = share
        self.Fill.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
    end
    if self.Done ~= done then
        self.Done = done
        Theme.restyle(self.Frame)
    end
end

function Bar:Destroy()
    self.Frame:Destroy()
end

return Bar
