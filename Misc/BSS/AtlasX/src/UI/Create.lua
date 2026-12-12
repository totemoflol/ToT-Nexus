--[[
    UI/Create.lua
    Instance construction helpers used by the UI modules.

        Create("TextLabel", { Text = "Hi", Parent = frame }, { Create.corner(4) })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")

local Create = {}

local function construct(className, properties, children)
    local instance = Instance.new(className)
    local parent
    for property, value in pairs(properties or {}) do
        if property == "Parent" then
            parent = value
        else
            instance[property] = value
        end
    end
    for _, child in ipairs(children or {}) do
        child.Parent = instance
    end
    if parent then
        instance.Parent = parent
    end
    return instance
end

setmetatable(Create, {
    __call = function(_, className, properties, children)
        return construct(className, properties, children)
    end,
})

function Create.corner(radius)
    return construct("UICorner", { CornerRadius = UDim.new(0, radius or Theme.Sizes.Corner) })
end

function Create.stroke(color, thickness, transparency)
    return construct("UIStroke", {
        Color = color or Theme.Colors.Stroke,
        Thickness = thickness or 1,
        Transparency = transparency or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    })
end

function Create.padding(top, right, bottom, left)
    return construct("UIPadding", {
        PaddingTop = UDim.new(0, top or 0),
        PaddingRight = UDim.new(0, right or top or 0),
        PaddingBottom = UDim.new(0, bottom or top or 0),
        PaddingLeft = UDim.new(0, left or right or top or 0),
    })
end

function Create.list(padding, direction, alignment)
    return construct("UIListLayout", {
        Padding = UDim.new(0, padding or 4),
        FillDirection = direction or Enum.FillDirection.Vertical,
        HorizontalAlignment = alignment or Enum.HorizontalAlignment.Left,
        SortOrder = Enum.SortOrder.LayoutOrder,
    })
end

-- Standard text label with theme defaults.
function Create.text(properties)
    local defaults = {
        BackgroundTransparency = 1,
        Font = Theme.Fonts.Regular,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
    }
    for key, value in pairs(properties or {}) do
        defaults[key] = value
    end
    return construct("TextLabel", defaults)
end

-- A solid triangle pointing down, `size` x `size` px, drawn as one 1 px row
-- per line so it looks the same on every device (no font needed). Rotate the
-- returned frame to point it elsewhere (90 = left). [Atlas shot] folder and
-- window arrows are 12 x 12 white triangles.
function Create.triangle(properties, size, color)
    size = size or 12
    local frame = construct("Frame", properties)
    frame.BackgroundTransparency = 1
    frame.Size = UDim2.fromOffset(size, size)
    for row = 0, size - 1 do
        construct("Frame", {
            Name = "Row",
            BorderSizePixel = 0,
            BackgroundColor3 = color or Theme.Colors.Text,
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, row),
            Size = UDim2.fromOffset(size - row, 1),
            Parent = frame,
        })
    end
    return frame
end

-- Monotonic layout order so controls appear in creation order.
local order = 0
function Create.nextOrder()
    order += 1
    return order
end

return Create
