--[[
    UI/Controls/Feature.lua
    One row for a whole feature: its name, a short note, its switch and a button with an arrow. The switch
    turns it on; the button or a press on the name opens a mini window (UI/Panel) with everything else about
    it, its description on top. Switch and button can be pressed a little beside them too, up to the next row
    and the edge of the card: fingers are bigger than arrows.

        card:AddFeature({
            Text = "Make Honey",
            Flag = "convert.convertHoney",       -- its switch, like a Switch (also Member / Compute); leave it
                                                 -- out for a row that only opens the mini window
            Tooltip = "...",                     -- the first line of the mini window
            Detail = function() return "at 100%", "Good" end,  -- a note (and palette key), asked for every
                                                 -- second; not shown while the switch is off
            Settings = function(page) page:AddSlider({ ... }) end,
            Title = "...", Width = 420, Wide = true,           -- see UI/Panel
        })

    Returns { Set(value), Get(), SetDetail(text, color), Open(), Panel, Frame }.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binding = require("UI/Binding")
local Create = require("UI/Create")
local Panel = require("UI/Panel")
local Style = require("UI/Style")
local Theme = require("UI/Theme")
local Toggle = require("UI/Toggle")

local SWITCH = Toggle.WIDTH + 14 -- px that turn it on and off
local NOTE_SIZE = 11
local HEIGHT = 30 -- of the row (Modern)
local BUTTON = Vector2.new(38, 28) -- what is seen of the button

return function(section, options)
    local control = { Section = section }
    local window = section.Window
    local hasSwitch = options.Flag ~= nil or options.Compute ~= nil
    local value = false
    local toggle, label, detail, button
    local detailText, detailColor = "", nil
    local over = false

    local frame = Create("TextButton", {
        Name = "Feature",
        BackgroundTransparency = 1,
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local panel = Panel.new(window, {
        Title = options.Title or options.Text,
        Note = options.Tooltip,
        Switch = hasSwitch and control or nil,
        Width = options.Width,
        Wide = options.Wide,
        Build = options.Settings,
        From = section,
    })
    control.Panel = panel

    local function apply(newValue)
        newValue = newValue == true
        if newValue ~= value then
            value = newValue
            section:_switched(value and 1 or -1)
        end
        if toggle then
            toggle:Set(value, true)
        end
        panel:SetSwitch(value)
        if options.Detail then
            section:RefreshDetails()
        end
    end
    if hasSwitch then
        value = Binding.attach(control, options, apply) == true
        if value then
            section:_switched(1)
        end
    end

    local function paint()
        label.TextColor3 = Theme.Colors[over and "Text" or "SubText"]
        button.BackgroundTransparency = over and 0.8 or 0.9
    end
    -- the note gets the room the name leaves
    local function place()
        local right = hasSwitch and Toggle.WIDTH + 8 or 0
        local width = detailText ~= "" and Create.textWidth(detailText, NOTE_SIZE, Theme.Fonts.Regular) + 6 or 0
        detail.Position = UDim2.new(1, -right, 0, 0)
        detail.Size = UDim2.new(0, width, 1, 0)
        label.Size = UDim2.new(1, -right - (width > 0 and width + 4 or 0), 1, 0)
    end

    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        section:_openColumn()
        frame.Size = UDim2.new(1, 0, 0, modern and HEIGHT or sizes.ControlHeight)
        local gap = sizes.ControlGap -- half of it above and half below belongs to this row
        label = Create.text({
            Name = "Label",
            Text = tostring(options.Text or ""),
            TextSize = sizes.TextSize,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Parent = frame,
        })
        detail = Create.text({
            Name = "Detail",
            Text = detailText,
            TextSize = NOTE_SIZE,
            TextXAlignment = Enum.TextXAlignment.Right,
            AnchorPoint = Vector2.new(1, 0),
            Parent = frame,
        })
        Theme.bind(detail, "TextColor3", detailColor or "Hint")
        if hasSwitch then
            toggle = Toggle.new(frame, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
            toggle:Set(value)
            local power = Create("TextButton", {
                Name = "Power",
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(1, 0),
                Position = UDim2.new(1, 4, 0, -gap / 2),
                Size = UDim2.new(0, SWITCH, 1, gap),
                Text = "",
                AutoButtonColor = false,
                ZIndex = 3,
                Parent = frame,
            })
            power.MouseButton1Click:Connect(function()
                control:Set(not value)
            end)
        end
        -- where the "?" of the other rows is
        local open = Create("TextButton", {
            Name = "Open",
            BackgroundTransparency = 1,
            Position = UDim2.new(1, 4, 0, -gap / 2),
            Size = UDim2.new(0, section.OPEN_WIDTH, 1, gap),
            Text = "",
            AutoButtonColor = false,
            ZIndex = 3,
            Parent = frame,
        })
        button = Create("Frame", {
            Name = "Button",
            BackgroundColor3 = "@Text",
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = modern and UDim2.fromOffset(BUTTON.X, BUTTON.Y) or UDim2.new(0, BUTTON.X, 1, -gap),
            ZIndex = 3,
            Parent = open,
        }, { Create.corner("Corner") })
        Create.arrow({
            Name = "Arrow",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Rotation = -90,
            ZIndex = 3,
            Parent = button,
        }, { Color = "@Text" })
        open.MouseButton1Click:Connect(function()
            control:Open()
        end)
        place()
        paint()
    end)
    Theme.style(frame, paint)
    Style.hover(frame, function(on)
        over = on
        paint()
    end)
    frame.MouseButton1Click:Connect(function()
        control:Open()
    end)

    section:_register(frame, options.Text, options.Tooltip)

    function control:Open()
        panel:Open()
    end

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, value)
    end

    function control:Get()
        return value
    end

    function control:SetDetail(text, color)
        text = tostring(text or "")
        if text ~= detailText then
            detailText = text
            detail.Text = text
            place()
        end
        if color ~= detailColor then
            detailColor = color
            Theme.bind(detail, "TextColor3", color or "Hint")
        end
    end

    if options.Detail then
        section:_detail(function()
            if hasSwitch and not value then
                control:SetDetail("")
            else
                control:SetDetail(options.Detail())
            end
        end)
    end

    return control
end
