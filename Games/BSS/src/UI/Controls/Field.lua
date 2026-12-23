--[[
    UI/Controls/Field.lua
    The closed box of a dropdown, a picker or a key setting.
      Classic  [Atlas shot] a grey (52, 53, 57) bar, 211 px wide (263 for long names; Width / Wide
               change it), "Name: Value" in grey GothamBold 14, a white chevron on the right
      Modern   as wide as the card; the name dim on the left, the value on the right

        local field = Field.build(section, frame, options, { Classic = "pair" })
        field.Button, field.Arrow, field:SetValue("Rose Field")
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Info = require("UI/Controls/Info")

local Field = {}

-- Width of a box control as a UDim.
function Field.width(options, modern)
    if modern or options.Wide then
        return UDim.new(1, -Theme.Sizes.SliderInset)
    end
    return UDim.new(0, options.Width or Theme.Sizes.ControlWidth)
end

--[[
    spec.Classic says how the Classic style shows the value: "pair" ("Name: Value"), "count" (small
    and dim on the right) or "name" (only the name, as Atlas's multi-select lists).
    spec.Arrow = false leaves the chevron out.
]]
function Field.build(section, parent, options, spec)
    local field = {}
    local sizes, modern = Theme.Sizes, Theme.isModern()
    local name = tostring(options.Text or "")
    local font = modern and Theme.Fonts.Regular or Theme.Fonts.Bold
    local button = Create("TextButton", {
        Name = "Header",
        Size = UDim2.new(1, 0, 0, sizes.ControlHeight),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 1,
        Parent = parent,
    }, { Create.corner(sizes.Corner) })
    Style.surface(button, "Control", 0.93)
    field.Button = button

    -- px taken on the right by the chevron and, in the Classic style, the "?"
    local chevron = spec.Arrow == false and 10 or 28
    local right = modern and chevron or chevron + (Info.has(options) and Info.SIZE + 4 or 0)
    local left = modern and 10 or 9
    local pair = not modern and spec.Classic == "pair"
    local length = Create.textWidth(name, sizes.TextSize, font)
    local measured = modern or spec.Classic == "count" -- the name gets its own width, the value the rest
    local label = Create.text({
        Name = "Label",
        Text = name,
        Font = font,
        TextSize = sizes.TextSize,
        TextColor3 = modern and "@Hint" or "@SubText",
        TextTruncate = measured and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(left, 0),
        Size = measured and UDim2.new(0, length, 1, 0) or UDim2.new(1, -left - right, 1, 0),
        Parent = button,
    })
    local value
    if measured then
        value = Create.text({
            Name = "Value",
            Text = "",
            Font = font,
            TextSize = modern and sizes.TextSize or sizes.SmallTextSize,
            TextColor3 = modern and "@Text" or "@SubText",
            TextTransparency = modern and 0 or 0.4,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -right, 0, 0),
            Size = UDim2.new(1, -left - length - 10 - right, 1, 0),
            Parent = button,
        })
    end
    if spec.Arrow ~= false then
        field.Arrow = Create.arrow({
            Name = "Arrow",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, modern and -9 or -6, 0.5, 0), -- [Atlas shot] 14 x 8, centred 13 px from the right
            Parent = button,
        }, { Kind = "chevron" })
    end
    Info.attach(section, button, options, { Position = UDim2.new(1, 2 - chevron, 0.5, 0) })
    if modern then
        Style.hoverFill(button, "Control", "ControlHover")
    end

    function field:SetValue(text)
        if value then
            value.Text = text
        elseif pair then
            label.Text = name .. ": " .. text -- [Atlas shot] "Field: Dandelion Field"
        end
    end

    return field
end

return Field
