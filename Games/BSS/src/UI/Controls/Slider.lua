--[[
    UI/Controls/Slider.lua
    Numeric slider (Atlas AddSlider). Classic: one grey 20 px bar with the name and the value
    inside and a lighter fill. Modern: name and value above a thin track with a knob.

    Drag anywhere on it with the mouse or a finger (a finger that moves up or down scrolls the
    page instead); press the number to type a value.

        section:AddSlider({
            Text = "Convert at", Flag = "convert.convertHoneyAt",
            Min = 10, Max = 100, Step = 5, Suffix = "%", -- Zero = "Off": shown for 0
        })

    The config is written when the drag ends (not on every pixel).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Services = require("Core/Services")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Style = require("UI/Style")
local Binding = require("UI/Binding")
local Info = require("UI/Controls/Info")

local KNOB = 12 -- Modern
local TRACK = 4

local function round(value, step)
    return math.floor(value / step + 0.5) * step
end

local function format(value, step)
    if step >= 1 then
        return tostring(math.floor(value + 0.5))
    end
    local decimals = math.max(0, math.ceil(-math.log10(step)))
    return string.format("%." .. decimals .. "f", value)
end

return function(section, options)
    local control = { Section = section }
    local minimum = options.Min or 0
    local maximum = options.Max or 100
    local step = options.Step or 1
    local suffix = options.Suffix or ""
    local value = minimum
    local track, fill, knob, valueLabel -- made by the layout below
    local inset = 0 -- px between the end of the track and the middle of the knob at that end

    local frame = Create("TextButton", {
        Name = "Slider",
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local function render(animate)
        local alpha = maximum > minimum and math.clamp((value - minimum) / (maximum - minimum), 0, 1) or 0
        local length = UDim2.new(alpha, inset * (1 - 2 * alpha), 1, 0)
        if animate then
            Animate.tween(fill, { Size = length }, 0.12)
        else
            fill.Size = length
        end
        if knob then
            local place = UDim2.new(length.X.Scale, length.X.Offset, 0.5, 0)
            if animate then
                Animate.tween(knob, { Position = place }, 0.12)
            else
                knob.Position = place
            end
        end
        valueLabel.Text = value == 0 and options.Zero or format(value, step) .. suffix
    end

    local function set(newValue)
        value = math.clamp(round(tonumber(newValue) or minimum, step), minimum, maximum)
    end

    local function apply(newValue)
        set(newValue)
        render(true)
    end

    set(Binding.attach(control, options, apply))

    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        local hasInfo = Info.has(options)
        local labelHeight, right
        if modern then
            labelHeight, right, inset = 18, 0, KNOB / 2
            frame.Size = UDim2.new(1, 0, 0, 34)
            track = Create("Frame", {
                Name = "Track",
                BorderSizePixel = 0,
                BackgroundColor3 = "@Control",
                Position = UDim2.fromOffset(0, 24),
                Size = UDim2.new(1, 0, 0, TRACK),
                Parent = frame,
            }, { Create.corner(TRACK / 2) })
            fill = Create("Frame", { Name = "Indicator", BorderSizePixel = 0, Parent = track }, { Create.corner(TRACK / 2) })
            Style.accent(fill)
            knob = Create("Frame", {
                Name = "Knob",
                BorderSizePixel = 0,
                BackgroundColor3 = "@Text",
                AnchorPoint = Vector2.new(0.5, 0.5),
                Size = UDim2.fromOffset(KNOB, KNOB),
                ZIndex = 2,
                Parent = track,
            }, { Create.corner(KNOB / 2) })
            Info.attach(section, frame, options)
        else
            -- [Atlas shot] a (52, 53, 57) bar with a (66, 67, 71) fill; [Atlas] "   " .. name at
            -- (0, 0, 0.5, -10). With a description the bar is a little shorter: "?" is beside it.
            labelHeight, right, inset, knob = sizes.ControlHeight, 15 + (hasInfo and Info.SIZE + 6 or 0), 0, nil
            frame.Size = UDim2.new(1, -sizes.SliderInset, 0, sizes.ControlHeight)
            track = Create("Frame", {
                Name = "Bar",
                BorderSizePixel = 0,
                BackgroundColor3 = "@Control",
                ClipsDescendants = true,
                Size = UDim2.new(1, hasInfo and -(Info.SIZE + 6) or 0, 1, 0),
                Parent = frame,
            }, { Create.corner(sizes.Corner) })
            fill = Create("Frame", {
                Name = "Indicator",
                BorderSizePixel = 0,
                BackgroundColor3 = "@SliderFill",
                Parent = track,
            }, { Create.corner(sizes.Corner) })
            Info.attach(section, frame, options, { Position = UDim2.new(1, -2, 0.5, 0) })
        end
        Create.text({
            Name = "Label",
            Text = (modern and "" or Theme.TextIndent) .. tostring(options.Text or ""),
            Font = modern and Theme.Fonts.Regular or Theme.Fonts.Bold,
            TextSize = sizes.TextSize,
            TextColor3 = "@SubText",
            TextTruncate = Enum.TextTruncate.AtEnd,
            Size = UDim2.new(1, -right - 62, 0, labelHeight),
            ZIndex = 2,
            Parent = frame,
        })
        valueLabel = Create.text({
            Name = "Value",
            Font = Theme.Fonts.Bold,
            TextSize = sizes.TextSize,
            TextColor3 = modern and "@Text" or "@SubText",
            TextXAlignment = Enum.TextXAlignment.Right,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -right, 0, 0),
            Size = UDim2.fromOffset(60, labelHeight),
            ZIndex = 2,
            Parent = frame,
        })
        render()
    end)

    local function commit()
        Binding.write(control, options, value)
    end

    -- A text box in place of the number, until Enter or a press elsewhere.
    local function typeValue()
        local label = valueLabel
        local box = Create("TextBox", {
            Name = "Typed",
            BackgroundColor3 = "@Control",
            AnchorPoint = label.AnchorPoint,
            Position = label.Position,
            Size = label.Size,
            Font = label.Font,
            TextSize = label.TextSize,
            TextColor3 = "@Text",
            TextXAlignment = Enum.TextXAlignment.Center,
            Text = format(value, step),
            ClearTextOnFocus = false,
            ZIndex = 4,
            Parent = frame,
        }, { Create.corner(5) })
        label.Visible = false
        box.FocusLost:Connect(function()
            local number = tonumber((string.gsub(box.Text, "[^%d%.%-]", "")))
            label.Visible = true
            task.defer(box.Destroy, box)
            if number then
                apply(number)
                commit()
            end
        end)
        task.wait() -- the press that opened it must be over, or it would close the box again
        if box.Parent then
            box:CaptureFocus()
        end
    end

    local function follow(position)
        local width = track.AbsoluteSize.X - 2 * inset * section.Window:PixelScale()
        local x = position.X - track.AbsolutePosition.X - inset * section.Window:PixelScale()
        set(minimum + (maximum - minimum) * math.clamp(x / math.max(width, 1), 0, 1))
        render()
    end

    local onNumber -- the press started on the number
    Drag.attach(frame, {
        Sideways = true,
        Begin = function(position)
            onNumber = position.X >= valueLabel.AbsolutePosition.X
                and position.X <= valueLabel.AbsolutePosition.X + valueLabel.AbsoluteSize.X
                and position.Y <= valueLabel.AbsolutePosition.Y + valueLabel.AbsoluteSize.Y
            if not onNumber and Services.UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch then
                follow(position)
            end
        end,
        Move = function(_, position)
            follow(position)
        end,
        End = function(moved, position)
            if onNumber and not moved then
                typeValue()
                return
            end
            follow(position)
            commit()
        end,
    })

    section:_register(frame, options.Text, options.Tooltip)

    function control:Set(newValue)
        apply(newValue)
        commit()
    end

    function control:Get()
        return value
    end

    return control
end
