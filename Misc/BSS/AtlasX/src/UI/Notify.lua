--[[
    UI/Notify.lua
    Toast notifications (bottom-right), Atlas `Notify(title, text)`.
    Drawn like Atlas's message box (handler 233): a dark box at 0.3
    transparency, 250 px wide, an 8 px margin from the corner, a
    GothamBold 14 white title and a GothamSemibold 13 white text; each
    disappears after 4 s.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Theme = require("UI/Theme")
local Create = require("UI/Create")

local Notify = {}

local MAX_VISIBLE = 5
local container
local enabled = true

function Notify.attach(screenGui)
    container = Create("Frame", {
        Name = "Notifications",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -8, 1, -8),
        Size = UDim2.new(0, 250, 1, -16),
        Parent = screenGui,
    }, {
        Create("UIListLayout", {
            Padding = UDim.new(0, 6),
            VerticalAlignment = Enum.VerticalAlignment.Bottom,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
            SortOrder = Enum.SortOrder.LayoutOrder,
        }),
    })
end

function Notify.setEnabled(value)
    enabled = value
end

function Notify.show(title, text, duration)
    if not container or not container.Parent or not enabled then
        return
    end

    -- Drop the oldest toast when too many are visible.
    local toasts = {}
    for _, child in ipairs(container:GetChildren()) do
        if child:IsA("Frame") then
            table.insert(toasts, child)
        end
    end
    if #toasts >= MAX_VISIBLE then
        table.sort(toasts, function(a, b)
            return a.LayoutOrder < b.LayoutOrder
        end)
        toasts[1]:Destroy()
    end

    local toast = Create("Frame", {
        Name = "Toast",
        BackgroundColor3 = Theme.Colors.Tooltip,
        BackgroundTransparency = 0.3,
        Size = UDim2.new(1, 0, 0, 60),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = container,
    }, {
        Create.corner(Theme.Sizes.Corner),
    })

    local content = Create("Frame", {
        Name = "Content",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = toast,
    }, {
        Create.padding(10, 10, 10, 17), -- [Atlas] 7 px padding + text at x = 10
        Create.list(0),
    })

    Create.text({
        Name = "Title",
        Text = tostring(title),
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        TextColor3 = Theme.Colors.Text,
        Size = UDim2.new(1, 0, 0, 20),
        LayoutOrder = 1,
        Parent = content,
    })
    Create.text({
        Name = "Body",
        Text = tostring(text or ""),
        Font = Theme.Fonts.Regular,
        TextColor3 = Theme.Colors.Text,
        TextSize = 13,
        TextWrapped = true,
        Size = UDim2.new(1, 0, 0, 20),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        Parent = content,
    })

    task.delay(duration or 4, function()
        if toast.Parent then
            local tween = Services.TweenService:Create(toast, TweenInfo.new(0.25), { BackgroundTransparency = 1 })
            tween:Play()
            task.wait(0.25)
            toast:Destroy()
        end
    end)
end

return Notify
