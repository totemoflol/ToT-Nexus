--[[
    UI/Controls/Modal.lua
    Button that opens a full-window picker for long multi-select lists
    (Atlas AddModal / AddBeeModal: field blacklists, items, bee types ...).

        section:AddModal({
            Text = "Items to use",
            Flag = "items.list",        -- value is a set { [option] = true }
            Options = { "Gumdrops", "Glitter" },   -- or a function
            Tooltip = "...",
        })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Binding = require("UI/Binding")
local Info = require("UI/Controls/Info")
local Util = require("Core/Util")

return function(section, options)
    local control = { Section = section }
    local window = section.Window
    local maid = window.Maid

    -- [Atlas shot] looks like Atlas's multi-select dropdowns ("Allowed
    -- Fields", "Rares List"): a grey 211 px bar with the name in grey
    -- GothamBold 14, the count dimmed on the right and a white chevron.
    local width = options.Wide and UDim.new(1, -Theme.Sizes.SliderInset) or UDim.new(0, options.Width or Theme.Sizes.ControlWidth)
    local button = Create("TextButton", {
        Name = "Modal",
        BackgroundColor3 = Theme.Colors.Control,
        ClipsDescendants = true,
        Size = UDim2.new(width.Scale, width.Offset, 0, Theme.Sizes.ControlHeight),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.corner(Theme.Sizes.Corner) })
    control.Frame = button

    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(9, 0),
        Size = UDim2.new(0.62, -9, 1, 0),
        Parent = button,
    })
    local countLabel = Create.text({
        Name = "Count",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.SmallTextSize,
        TextColor3 = Theme.Colors.SubText,
        TextTransparency = 0.4,
        TextXAlignment = Enum.TextXAlignment.Right,
        Position = UDim2.new(0.6, 0, 0, 0),
        Size = UDim2.new(0.4, -30 - (Info.has(options) and Info.SIZE + 6 or 0), 1, 0),
        Parent = button,
    })
    Info.attach(section, button, options, { Position = UDim2.new(1, -26, 0.5, 0) })
    local chevron = Create("Frame", {
        Name = "Arrow",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -6, 0.5, 0),
        Size = UDim2.fromOffset(14, 8),
        Parent = button,
    })
    for _, bar in ipairs({ { 4, 45 }, { 10, -45 } }) do
        Create("Frame", {
            Name = "Bar",
            BorderSizePixel = 0,
            BackgroundColor3 = Theme.Colors.Text,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(bar[1], 4),
            Size = UDim2.fromOffset(9, 2),
            Rotation = bar[2],
            Parent = chevron,
        }, { Create.corner(1) })
    end

    local value = {}

    local function updateCount()
        local count = Util.countSet(value)
        countLabel.Text = count == 0 and "None" or (count .. " selected")
    end

    local function apply(newValue)
        value = type(newValue) == "table" and Util.deepCopy(newValue) or {}
        updateCount()
    end

    apply(Binding.attach(control, options, apply))

    local function resolveOptions()
        local source = options.Options
        if type(source) == "function" then
            local ok, result = pcall(source)
            source = ok and result or {}
        end
        return type(source) == "table" and source or {}
    end

    local function openPicker()
        local overlay = window.Overlay
        for _, child in ipairs(overlay:GetChildren()) do
            child:Destroy()
        end
        overlay.Visible = true

        -- [Atlas] modal (handler 236 AddModal): a 250 px wide frame, 75 % of
        -- the window high, at (0.5, -125, 0.125, 0), colour (27, 27, 29),
        -- corner 4; a "Search" row with the title, a "Box" list with a 6 px
        -- scroll bar and a "Close" button.
        local panel = Create("Frame", {
            Name = "Picker",
            Position = UDim2.new(0.5, -125, 0.125, 0),
            Size = UDim2.new(0, 250, 0.75, 0),
            BackgroundColor3 = Theme.Colors.Section,
            BorderSizePixel = 0,
            ZIndex = 21,
            Parent = overlay,
        }, { Create.corner(Theme.Sizes.Corner) })

        Create.text({
            Name = "Title",
            Text = Theme.Sizes.TextIndent .. tostring(options.Text or "Select"),
            Font = Theme.Fonts.Bold,
            TextSize = Theme.Sizes.LabelTextSize,
            Position = UDim2.fromOffset(5, 5),
            Size = UDim2.new(1, -10, 0, 20),
            ZIndex = 22,
            Parent = panel,
        })
        local search = Create("TextBox", {
            Name = "Search",
            BackgroundColor3 = Theme.Colors.Control,
            Position = UDim2.fromOffset(5, 30),
            Size = UDim2.new(1, -10, 0, 20),
            Font = Theme.Fonts.Regular,
            PlaceholderText = "Search...",
            PlaceholderColor3 = Theme.Colors.SubText,
            Text = "",
            TextColor3 = Theme.Colors.Text,
            TextSize = Theme.Sizes.SmallTextSize + 1,
            ClearTextOnFocus = false,
            ZIndex = 22,
            Parent = panel,
        }, { Create.corner(Theme.Sizes.Corner), Create.padding(0, 6, 0, 10) })
        local list = Create("ScrollingFrame", {
            Name = "List",
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(5, 55),
            Size = UDim2.new(1, -10, 1, -85),
            CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollBarThickness = 6, -- [Atlas] modal Box: ScrollBarThickness 6
            ZIndex = 22,
            Parent = panel,
        }, { Create.list(Theme.Sizes.ControlGap), Create.padding(0, 0, 5, 0) })

        local allOptions = resolveOptions()

        local function rebuild()
            for _, child in ipairs(list:GetChildren()) do
                if child:IsA("TextButton") then
                    child:Destroy()
                end
            end
            local query = string.lower(search.Text)
            for index, option in ipairs(allOptions) do
                local text = tostring(option)
                if query == "" or string.find(string.lower(text), query, 1, true) then
                    local selected = value[option] == true
                    -- [Atlas] "   " .. (selected and "✓ " or "") .. name
                    local item = Create("TextButton", {
                        Name = "Option",
                        BackgroundColor3 = Theme.Colors.Control,
                        Size = UDim2.new(1, -8, 0, 20),
                        Font = Theme.Fonts.Bold,
                        Text = Theme.Sizes.TextIndent .. (selected and (Theme.CheckMark .. " ") or "") .. text,
                        TextColor3 = selected and Theme.Colors.Text or Theme.Colors.SubText,
                        TextSize = Theme.Sizes.LabelTextSize,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        TextTruncate = Enum.TextTruncate.AtEnd,
                        AutoButtonColor = false,
                        LayoutOrder = index,
                        ZIndex = 23,
                        Parent = list,
                    }, { Create.corner(Theme.Sizes.Corner) })
                    item:SetAttribute("Option", text)
                    item.MouseButton1Click:Connect(function()
                        value[option] = (not value[option]) or nil
                        updateCount()
                        Binding.write(control, options, Util.deepCopy(value))
                        rebuild()
                    end)
                end
            end
        end

        search:GetPropertyChangedSignal("Text"):Connect(rebuild)
        rebuild()

        -- [Atlas] modal buttons: GothamBold 13, white, 20 px high, corner 4.
        local function footerButton(text, position, callback)
            local footer = Create("TextButton", {
                Name = text,
                BackgroundColor3 = Theme.Colors.Control,
                AnchorPoint = Vector2.new(0, 1),
                Position = position,
                Size = UDim2.new(1 / 3, -7, 0, 20),
                Font = Theme.Fonts.Bold,
                Text = text,
                TextColor3 = Theme.Colors.Text,
                TextSize = Theme.Sizes.TextSize,
                AutoButtonColor = false,
                ZIndex = 22,
                Parent = panel,
            }, { Create.corner(Theme.Sizes.Corner) })
            footer.MouseButton1Click:Connect(callback)
        end
        footerButton("Select all", UDim2.new(0, 5, 1, -5), function()
            for _, option in ipairs(allOptions) do
                value[option] = true
            end
            updateCount()
            Binding.write(control, options, Util.deepCopy(value))
            rebuild()
        end)
        footerButton("Clear", UDim2.new(1 / 3, 2, 1, -5), function()
            value = {}
            updateCount()
            Binding.write(control, options, {})
            rebuild()
        end)
        footerButton("Close", UDim2.new(2 / 3, 0, 1, -5), function()
            overlay.Visible = false
            panel:Destroy()
        end)
    end

    maid:Give(button.MouseButton1Click:Connect(openPicker))
    section:_register(button, options.Text)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, Util.deepCopy(value))
    end

    function control:Get()
        return Util.deepCopy(value)
    end

    control.Open = openPicker
    return control
end
