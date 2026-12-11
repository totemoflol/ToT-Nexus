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
local Util = require("Core/Util")

return function(section, options)
    local control = { Section = section }
    local window = section.Window
    local maid = window.Maid

    local button = Create("TextButton", {
        Name = "Modal",
        BackgroundColor3 = Theme.Colors.Control,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.corner(4), Create.stroke(Theme.Colors.Stroke, 1, 0.4) })
    control.Frame = button

    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(8, 0),
        Size = UDim2.new(0.6, -8, 1, 0),
        Parent = button,
    })
    local countLabel = Create.text({
        Name = "Count",
        TextColor3 = Theme.Colors.SubText,
        TextXAlignment = Enum.TextXAlignment.Right,
        Position = UDim2.new(0.6, 0, 0, 0),
        Size = UDim2.new(0.4, -8, 1, 0),
        Parent = button,
    })

    local value = {}

    local function updateCount()
        local count = Util.countSet(value)
        countLabel.Text = count == 0 and "None  >" or (count .. " selected  >")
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

        local panel = Create("Frame", {
            Name = "Picker",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(0.7, 0, 0.85, 0),
            BackgroundColor3 = Theme.Colors.Section,
            ZIndex = 21,
            Parent = overlay,
        }, { Create.corner(6), Create.stroke(Theme.Colors.Stroke) })

        Create.text({
            Name = "Title",
            Text = tostring(options.Text or "Select"),
            Font = Theme.Fonts.Bold,
            Position = UDim2.fromOffset(10, 4),
            Size = UDim2.new(1, -20, 0, 22),
            ZIndex = 22,
            Parent = panel,
        })
        local search = Create("TextBox", {
            Name = "Search",
            BackgroundColor3 = Theme.Colors.Control,
            Position = UDim2.fromOffset(10, 30),
            Size = UDim2.new(1, -20, 0, 22),
            Font = Theme.Fonts.Regular,
            PlaceholderText = "Search...",
            PlaceholderColor3 = Theme.Colors.SubText,
            Text = "",
            TextColor3 = Theme.Colors.Text,
            TextSize = Theme.Sizes.SmallTextSize + 1,
            ClearTextOnFocus = false,
            ZIndex = 22,
            Parent = panel,
        }, { Create.corner(4), Create.padding(0, 6, 0, 6) })
        local list = Create("ScrollingFrame", {
            Name = "List",
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(10, 58),
            Size = UDim2.new(1, -20, 1, -94),
            CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollBarThickness = 3,
            ZIndex = 22,
            Parent = panel,
        }, { Create.list(2) })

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
                    local item = Create("TextButton", {
                        Name = "Option",
                        BackgroundColor3 = selected and Theme.Colors.ControlHover or Theme.Colors.Control,
                        Size = UDim2.new(1, -4, 0, 22),
                        Font = selected and Theme.Fonts.Medium or Theme.Fonts.Regular,
                        Text = (selected and "[x]  " or "[  ]  ") .. text,
                        TextColor3 = selected and Theme.Colors.Text or Theme.Colors.SubText,
                        TextSize = Theme.Sizes.SmallTextSize + 1,
                        TextXAlignment = Enum.TextXAlignment.Left,
                        AutoButtonColor = false,
                        LayoutOrder = index,
                        ZIndex = 23,
                        Parent = list,
                    }, { Create.corner(3), Create.padding(0, 6, 0, 6) })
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

        local function footerButton(text, position, callback)
            local footer = Create("TextButton", {
                Name = text,
                BackgroundColor3 = Theme.Colors.Control,
                AnchorPoint = Vector2.new(0, 1),
                Position = position,
                Size = UDim2.new(1 / 3, -10, 0, 24),
                Font = Theme.Fonts.Medium,
                Text = text,
                TextColor3 = Theme.Colors.Text,
                TextSize = Theme.Sizes.SmallTextSize + 1,
                AutoButtonColor = false,
                ZIndex = 22,
                Parent = panel,
            }, { Create.corner(4) })
            footer.MouseButton1Click:Connect(callback)
        end
        footerButton("Select all", UDim2.new(0, 10, 1, -8), function()
            for _, option in ipairs(allOptions) do
                value[option] = true
            end
            updateCount()
            Binding.write(control, options, Util.deepCopy(value))
            rebuild()
        end)
        footerButton("Clear", UDim2.new(1 / 3, 5, 1, -8), function()
            value = {}
            updateCount()
            Binding.write(control, options, {})
            rebuild()
        end)
        footerButton("Done", UDim2.new(2 / 3, 0, 1, -8), function()
            overlay.Visible = false
            panel:Destroy()
        end)
    end

    maid:Give(button.MouseButton1Click:Connect(openPicker))
    section:_register(button, options.Text, options.Tooltip)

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
