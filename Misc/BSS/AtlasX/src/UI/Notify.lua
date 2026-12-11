--[[
    UI/Notify.lua
    Toast notifications (bottom-right), Atlas `Notify(title, text)`.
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
        Position = UDim2.new(1, -12, 1, -12),
        Size = UDim2.new(0, 260, 1, -24),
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
        BackgroundColor3 = Theme.Colors.Section,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = container,
    }, {
        Create.corner(6),
        Create.stroke(Theme.Colors.Stroke),
    })

    Create("Frame", {
        Name = "Accent",
        BackgroundColor3 = Theme.Colors.Accent,
        BorderSizePixel = 0,
        Size = UDim2.new(0, 3, 1, 0),
        Parent = toast,
    })

    local content = Create("Frame", {
        Name = "Content",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, 3, 0, 0),
        Size = UDim2.new(1, -3, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Parent = toast,
    }, {
        Create.padding(8, 10, 8, 10),
        Create.list(2),
    })

    Create.text({
        Name = "Title",
        Text = tostring(title),
        Font = Theme.Fonts.Bold,
        Size = UDim2.new(1, 0, 0, 16),
        LayoutOrder = 1,
        Parent = content,
    })
    Create.text({
        Name = "Body",
        Text = tostring(text or ""),
        TextColor3 = Theme.Colors.SubText,
        TextSize = Theme.Sizes.SmallTextSize + 1,
        TextWrapped = true,
        Size = UDim2.new(1, 0, 0, 0),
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
