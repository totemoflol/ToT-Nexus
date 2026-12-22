--[[
    UI/Notify.lua
    Messages in the bottom-right corner of the screen, Atlas `Notify(title, text)`.
      Classic  like Atlas's message box (handler 233): a dark box at 0.3 transparency, 250 px wide,
               GothamBold 14 title and 13 px text
      Modern   a card with an accent bar that slides in from the edge

    Each goes away after 4 s (or `duration`), or when it is clicked with a mouse; on a touch screen
    they let touches through, because the jump button is in that corner. The same message shown
    again is counted ("x3") instead of stacked.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Create = require("UI/Create")
local Services = require("Core/Services")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Notify = {}

local MAX_VISIBLE = 4
local WIDTH = 260
local SLIDE = WIDTH + 24 -- px a card travels from beyond the screen's edge

local container
local enabled = true
local toasts = {} -- { Key, Frame, Card, Title, Count, EndsAt }, oldest first

function Notify.attach(screenGui)
    toasts = {}
    container = Create("Frame", {
        Name = "Notifications",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -10, 1, -10),
        Size = UDim2.new(0, WIDTH, 1, -20),
        Parent = screenGui,
    }, {
        Create("UIListLayout", {
            FillDirection = Enum.FillDirection.Vertical,
            Padding = UDim.new(0, 8),
            VerticalAlignment = Enum.VerticalAlignment.Bottom,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
    })
end

function Notify.setEnabled(value)
    enabled = value
end

local function remove(toast, atOnce)
    local index = table.find(toasts, toast)
    if not index then
        return
    end
    table.remove(toasts, index)
    if atOnce then
        toast.Frame:Destroy()
        return
    end
    Animate.tween(toast.Card, { Position = UDim2.fromOffset(SLIDE, 0) }, 0.25)
    task.delay(0.25, function()
        toast.Frame:Destroy()
    end)
end

-- Waits for the end of `toast`, which moves when the same message comes again.
local function expire(toast)
    task.spawn(function()
        while table.find(toasts, toast) do
            local left = toast.EndsAt - os.clock()
            if left <= 0 then
                remove(toast)
                return
            end
            task.wait(left)
        end
    end)
end

local function build(title, text)
    local modern = Theme.isModern()
    -- The outer frame takes the room in the stack; the card inside slides.
    local frame = Create("Frame", {
        Name = "Toast",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = container,
    })
    local touch = Services.UserInputService.TouchEnabled
    local card = Create(touch and "Frame" or "TextButton", {
        Name = "Card",
        BackgroundColor3 = modern and "@Section" or "@Tooltip",
        BackgroundTransparency = modern and 0.03 or 0.3,
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(modern and SLIDE or 0, 0),
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = frame,
    }, { Create.corner(modern and 10 or Theme.Sizes.Corner) })
    if not touch then
        card.Text = ""
        card.AutoButtonColor = false
    end
    Style.edge(card, 0.88)
    if modern then
        Style.accent(Create("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(6, 10),
            Size = UDim2.new(0, 3, 1, -20),
            Parent = card,
        }, { Create.corner(2) }), "Accent", nil, 90)
    end
    local content = Create("Frame", {
        Name = "Content",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = card,
    }, { Create.padding(10, 12, 11, 17), Create.list(3) })
    local titleLabel = Create.text({
        Name = "Title",
        Text = title,
        Font = Theme.Fonts.Bold,
        TextSize = modern and 13 or 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.new(1, 0, 0, 16),
        LayoutOrder = 1,
        Parent = content,
    })
    if text ~= "" then
        Create.text({
            Name = "Body",
            Text = text,
            TextColor3 = modern and "@SubText" or "@Text",
            TextSize = modern and 12 or 13,
            TextWrapped = true,
            Size = UDim2.new(1, 0, 0, 14),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
            Parent = content,
        })
    end
    return frame, card, titleLabel
end

function Notify.show(title, text, duration)
    if not container or not container.Parent or not enabled then
        return
    end
    title, text = tostring(title), tostring(text or "")
    local endsAt = os.clock() + (duration or 4)
    local key = title .. "\n" .. text
    for _, toast in ipairs(toasts) do
        if toast.Key == key then
            toast.Count += 1
            toast.EndsAt = math.max(toast.EndsAt, endsAt)
            toast.Title.Text = ("%s  x%d"):format(title, toast.Count)
            return
        end
    end
    if #toasts >= MAX_VISIBLE then
        remove(toasts[1], true)
    end
    local toast = { Key = key, Count = 1, EndsAt = endsAt }
    toast.Frame, toast.Card, toast.Title = build(title, text)
    table.insert(toasts, toast)
    if toast.Card:IsA("TextButton") then
        toast.Card.MouseButton1Click:Connect(function()
            remove(toast)
        end)
    end
    Animate.tween(toast.Card, { Position = UDim2.new() }, 0.3)
    expire(toast)
end

return Notify
