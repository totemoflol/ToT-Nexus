--[[
    UI/Controls/Modal.lua
    Button that opens a picker over the window for long multi-select lists
    (Atlas AddModal / AddBeeModal: field blacklists, items, bee types ...).
    A press beside the picker or Close shuts it.

        section:AddModal({
            Text = "Items to use",
            Flag = "items.list",        -- value is a set { [option] = true }
            Options = { "Gumdrops", "Glitter" },   -- or a function
            Tooltip = "...",
        })

    Returns { Set(value), Get(), Open(), Frame }.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Binding = require("UI/Binding")
local Field = require("UI/Controls/Field")
local OptionList = require("UI/OptionList")
local Util = require("Core/Util")

return function(section, options)
    local control = { Section = section }
    local window = section.Window
    local value = {}
    local field
    local list -- the open picker's list

    local frame = Create("Frame", {
        Name = "Modal",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local counter -- "3 of 24" in the open picker
    local total = 0

    local function show()
        local modern, count = Theme.isModern(), Util.countSet(value)
        field:SetValue(modern and Util.summarizeSet(value, 2) or count > 0 and tostring(count) or "")
        if list then
            list:Mark()
            counter.Text = ("%d of %d"):format(count, total)
        end
    end

    local function apply(newValue)
        value = type(newValue) == "table" and Util.deepCopy(newValue) or {}
        show()
    end

    local function commit()
        show()
        Binding.write(control, options, Util.deepCopy(value))
    end

    local function resolveOptions()
        local source = options.Options
        if type(source) == "function" then
            local ok, result = pcall(source)
            source = ok and result or {}
        end
        return type(source) == "table" and source or {}
    end

    --[[
        [Atlas] modal (handler 236 AddModal): a 250 px wide frame, 75 % of the window high, colour
        (27, 27, 29); a "Search" row with the title, a list with a 6 px scroll bar and a "Close"
        button. The Modern one is wider and has two columns.
    ]]
    local function build(overlay)
        local sizes, modern = Theme.Sizes, Theme.isModern()
        local allOptions = resolveOptions()
        total = #allOptions
        local margin = modern and 14 or 5
        local row = modern and 26 or 20
        local columns = (modern and total > 8) and 2 or 1
        local panel = Create("Frame", {
            Name = "Picker",
            Active = true, -- a press on it must not reach the dimmed window behind (which closes it)
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = modern and UDim2.new(0, columns == 2 and 460 or 300, 0.84, 0) or UDim2.fromScale(0, 0.75) + UDim2.fromOffset(250, 0),
            BackgroundColor3 = "@Section",
            BorderSizePixel = 0,
            Parent = overlay,
        }, { Create.corner(sizes.CardCorner) })
        Style.edge(panel, 0.88)

        Create.text({
            Name = "Title",
            Text = tostring(options.Text or "Select"),
            Font = Theme.Fonts.Bold,
            TextSize = modern and 15 or sizes.LabelTextSize,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(modern and margin or 14, modern and 10 or 5),
            Size = UDim2.new(1, -100, 0, 20),
            Parent = panel,
        })
        counter = Create.text({
            Name = "Counter",
            TextSize = sizes.SmallTextSize,
            TextColor3 = "@Hint",
            TextXAlignment = Enum.TextXAlignment.Right,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -margin, 0, modern and 10 or 5),
            Size = UDim2.fromOffset(80, 20),
            Parent = panel,
        })
        local top = modern and 38 or 30
        local search = Create("TextBox", {
            Name = "Search",
            Position = UDim2.fromOffset(margin, top),
            Size = UDim2.new(1, -2 * margin, 0, row),
            Font = Theme.Fonts.Regular,
            PlaceholderText = "Search...",
            PlaceholderColor3 = "@Hint",
            Text = "",
            TextColor3 = "@Text",
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = false,
            Parent = panel,
        }, { Create.corner(sizes.Corner), Create.padding(0, 6, 0, 10) })
        Style.surface(search, "Control", 0.93)

        list = OptionList.new({
            Name = "List",
            Position = UDim2.fromOffset(margin, top + row + 7),
            Size = UDim2.new(1, -2 * margin, 1, -(top + 2 * row + 14 + margin)),
            ScrollBarThickness = modern and 4 or 6, -- [Atlas] modal Box: ScrollBarThickness 6
            Parent = panel,
        }, {
            Columns = columns,
            IsSelected = function(option)
                return value[option] == true
            end,
            Pick = function(option)
                value[option] = (not value[option]) or nil
                commit()
            end,
        })
        search:GetPropertyChangedSignal("Text"):Connect(function()
            list:Show(allOptions, search.Text)
        end)
        list:Show(allOptions)
        show()

        -- [Atlas] modal buttons: GothamBold 13, white, 20 px high, corner 4.
        local function footer(index, text, kind, callback)
            local button = Create("TextButton", {
                Name = text,
                AnchorPoint = Vector2.new(0, 1),
                Position = UDim2.new((index - 1) / 3, margin - (index - 1) * (2 * margin - 6) / 3, 1, -margin),
                Size = UDim2.new(1 / 3, -(2 * margin + 12) / 3, 0, row),
                Text = "",
                AutoButtonColor = false,
                Parent = panel,
            }, { Create.corner(sizes.Corner) })
            local label = Create.text({
                Name = "Label",
                Text = text,
                Font = Theme.Fonts.Bold,
                TextSize = 13,
                TextXAlignment = Enum.TextXAlignment.Center,
                Size = UDim2.fromScale(1, 1),
                ZIndex = 2,
                Parent = button,
            })
            Style.button(button, label, kind)
            button.MouseButton1Click:Connect(callback)
        end
        footer(1, "Select all", nil, function()
            for _, row_ in ipairs(list.Rows) do -- what the search shows
                value[row_.Option] = true
            end
            commit()
        end)
        footer(2, "Clear", nil, function()
            if search.Text == "" then
                value = {}
            else
                for _, row_ in ipairs(list.Rows) do
                    value[row_.Option] = nil
                end
            end
            commit()
        end)
        footer(3, "Close", "primary", function()
            window:CloseOverlay()
        end)
        return panel
    end

    function control:Open()
        window:OpenOverlay(build, function()
            list, counter = nil, nil
        end)
    end

    value = Binding.attach(control, options, apply)
    value = type(value) == "table" and Util.deepCopy(value) or {}

    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        local width = Field.width(options, modern)
        frame.Size = UDim2.new(width.Scale, width.Offset, 0, sizes.ControlHeight)
        field = Field.build(section, frame, options, { Classic = "count" })
        show()
        field.Button.MouseButton1Click:Connect(function()
            control:Open()
        end)
    end)

    section:_register(frame, options.Text, options.Tooltip)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, Util.deepCopy(value))
    end

    function control:Get()
        return Util.deepCopy(value)
    end

    return control
end
