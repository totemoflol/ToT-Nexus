--[[
    UI/Create.lua
    Instance construction helpers used by the UI modules.

        Create("TextLabel", { Text = "Hi", TextColor3 = "@Text", Parent = frame }, { Create.corner(4) })

    A colour written as "@Key" is a key of the theme's palette (UI/Theme.lua) and keeps following
    it when the theme changes.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Services = require("Core/Services")
local Theme = require("UI/Theme")

local Create = {}

local function construct(className, properties, children)
    local instance = Instance.new(className)
    local parent
    for property, value in pairs(properties or {}) do
        if property == "Parent" then
            parent = value
        elseif type(value) == "string" and property ~= "Text" and string.byte(value) == 64 then -- "@Key"
            Theme.bind(instance, property, string.sub(value, 2))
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

-- A fixed radius, or a size key of the theme ("Corner", "CardCorner", "WindowCorner") that
-- follows the style.
function Create.corner(radius)
    if type(radius) == "number" then
        return construct("UICorner", { CornerRadius = UDim.new(0, radius) })
    end
    return Theme.layout(Instance.new("UICorner"), function(corner, sizes)
        corner.CornerRadius = UDim.new(0, sizes[radius or "Corner"])
    end)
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

-- The list used for stacked controls: its gap follows the style.
function Create.controlList()
    return Theme.layout(Create.list(), function(list, sizes)
        list.Padding = UDim.new(0, sizes.ControlGap)
    end)
end

-- Standard text label with theme defaults.
function Create.text(properties, children)
    local defaults = {
        BackgroundTransparency = 1,
        Font = Theme.Fonts.Regular,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = "@Text",
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
    }
    for key, value in pairs(properties or {}) do
        defaults[key] = value
    end
    return construct("TextLabel", defaults, children)
end

-- Width in px of one line of text (before UI scale; scaled text can be a little wider, so do not
-- shorten a text in a label of exactly this width). Texts with numbers in them keep changing,
-- hence the limit on how many widths are remembered.
local MAX_WIDTHS = 400
local widths, remembered = {}, 0
function Create.textWidth(text, size, font)
    text = tostring(text)
    local key = text .. "\0" .. size .. font.Name
    local width = widths[key]
    if not width then
        local ok, bounds = pcall(function()
            return Services.TextService:GetTextSize(text, size, font, Vector2.new(10000, 100))
        end)
        width = ok and math.ceil(bounds.X) + 1 or math.ceil(#text * size * 0.6)
        if remembered >= MAX_WIDTHS then
            table.clear(widths)
            remembered = 0
        end
        widths[key] = width
        remembered += 1
    end
    return width
end

--[[
    The arrow of a folder, a list or the window. Turn the returned frame to point it elsewhere.
      Classic  [Atlas shot] a solid 12 x 12 triangle pointing down, one 1 px row per line so it
               looks the same on every device (no font needed)
      Modern   a thin chevron pointing down
    options.Kind = "chevron" draws a chevron in Classic too (Atlas's lists: 14 x 8).
]]
local function drawChevron(frame, spread, long, color, transparency)
    for _, side in ipairs({ -1, 1 }) do
        construct("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            BackgroundColor3 = color,
            BackgroundTransparency = transparency,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, side * spread, 0.5, 0),
            Size = UDim2.fromOffset(long, 2),
            Rotation = side * -45,
            ZIndex = frame.ZIndex,
            Parent = frame,
        }, { Create.corner(1) })
    end
end

local function drawTriangle(frame, size, color)
    for row = 0, size - 1 do
        construct("Frame", {
            Name = "Row",
            BorderSizePixel = 0,
            BackgroundColor3 = color,
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, row),
            Size = UDim2.fromOffset(size - row, row < size - 1 and 2 or 1), -- overlapping: no gaps at odd scales
            ZIndex = frame.ZIndex,
            Parent = frame,
        })
    end
end

function Create.arrow(properties, options)
    options = options or {}
    local frame = construct("Frame", properties)
    frame.BackgroundTransparency = 1
    return Theme.layout(frame, function(_, _, modern)
        frame:ClearAllChildren()
        local transparency = options.Transparency or 0
        if modern then
            frame.Size = UDim2.fromOffset(12, 8)
            drawChevron(frame, 2, 7, options.Color or "@Hint", transparency)
        elseif options.Kind == "chevron" then
            frame.Size = UDim2.fromOffset(14, 8)
            drawChevron(frame, 3, 9, options.Color or "@Text", transparency)
        else
            frame.Size = UDim2.fromOffset(12, 12)
            drawTriangle(frame, 12, options.Color or "@Text")
        end
    end)
end

-- Monotonic layout order so controls appear in creation order.
local order = 0
function Create.nextOrder()
    order += 1
    return order
end

return Create
