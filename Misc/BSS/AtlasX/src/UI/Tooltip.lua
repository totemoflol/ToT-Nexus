--[[
    UI/Tooltip.lua
    [Atlas] The description box (handler 233): a dark box in the bottom-right corner of the window
    with a control's name and its description. A new one replaces the old one; it goes away by
    itself after a while (4 s, longer for a long text), when it is pressed, or when the "?" that
    opened it is pressed again (window.TooltipSource). `note` is a dimmer last line.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Tooltip = {}

local MIN_SECONDS, LETTERS_PER_SECOND = 4, 16

function Tooltip.hide(window)
    local box = window.Tooltip
    window.Tooltip = nil
    window.TooltipSource = nil
    if box then
        box:Destroy()
    end
end

function Tooltip.show(window, title, text, source, note)
    if text == nil then
        title, text = "", title -- ShowTooltip(text)
    end
    if not text or text == "" then
        return
    end
    Tooltip.hide(window)
    text = tostring(text)
    local modern = Theme.isModern()
    local width = modern and 300 or 250
    local box = Create("TextButton", {
        Name = "Tooltip",
        BackgroundColor3 = "@Tooltip",
        BackgroundTransparency = modern and 0.06 or 0.3,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, modern and -14 or -8, 1, modern and -14 or -8),
        Size = UDim2.fromOffset(width, 0),
        AutomaticSize = Enum.AutomaticSize.Y, -- long descriptions wrap instead of overflowing
        Text = "",
        AutoButtonColor = false,
        ZIndex = 40,
        Parent = window.Main,
    }, {
        Create.corner(modern and 10 or Theme.Sizes.Corner),
        Create.padding(10, 12, 11, 12),
        Create.list(4),
    })
    Style.edge(box, 0.86)
    if title ~= "" then
        Create.text({
            Name = "Title",
            Text = tostring(title),
            Font = Theme.Fonts.Bold,
            TextSize = modern and 13 or 14,
            TextWrapped = true,
            Size = UDim2.new(1, 0, 0, 16),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 1,
            ZIndex = 41,
            Parent = box,
        })
    end
    Create.text({
        Name = "Description",
        Text = text,
        TextSize = modern and 12 or 13,
        TextColor3 = modern and "@SubText" or "@Text",
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        Size = UDim2.new(1, 0, 0, 16),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        ZIndex = 41,
        Parent = box,
    })
    if note then
        Create.text({
            Name = "Note",
            Text = note,
            TextSize = modern and 11 or 12,
            TextColor3 = "@Hint",
            Size = UDim2.new(1, 0, 0, 14),
            LayoutOrder = 3,
            ZIndex = 41,
            Parent = box,
        })
    end
    window.Tooltip = box
    window.TooltipSource = source
    if modern then
        local place = box.Position
        box.Position = place + UDim2.fromOffset(0, 8)
        Animate.tween(box, { Position = place }, 0.18)
    end
    local function close()
        if window.Tooltip == box then
            Tooltip.hide(window)
        end
    end
    box.MouseButton1Click:Connect(close)
    task.delay(math.max(MIN_SECONDS, #text / LETTERS_PER_SECOND), close)
end

return Tooltip
