--[[
    UI/Controls/Dropdown.lua
    Single or multi-select list that expands in place (Atlas AddDropdown).

        section:AddDropdown({
            Text = "Field",
            Flag = "autofarm.field1",
            Options = { "Sunflower Field", "Rose Field" },  -- or a function returning a list
            Multi = false,          -- true: value is a set { [option] = true }
            Tooltip = "...",
            Callback = function(value) end,
        })

    Returns { Set(value), Get(), SetOptions(list), Refresh(), Frame }.
    When Options is a function it is called again every time the list opens,
    so dynamic lists (configs, patterns) stay current.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Binding = require("UI/Binding")
local Util = require("Core/Util")

local ITEM_HEIGHT = 22
local MAX_LIST_HEIGHT = 154
local SEARCH_THRESHOLD = 8

return function(section, options)
    local control = { Section = section }
    local multi = options.Multi == true
    local maid = section.Window.Maid

    local frame = Create("Frame", {
        Name = "Dropdown",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.list(3) })
    control.Frame = frame

    local header = Create("TextButton", {
        Name = "Header",
        BackgroundColor3 = Theme.Colors.Control,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 1,
        Parent = frame,
    }, { Create.corner(4), Create.stroke(Theme.Colors.Stroke, 1, 0.4) })
    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(8, 0),
        Size = UDim2.new(0.45, -8, 1, 0),
        Parent = header,
    })
    local valueLabel = Create.text({
        Name = "Value",
        TextColor3 = Theme.Colors.SubText,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.new(0.45, 0, 0, 0),
        Size = UDim2.new(0.55, -24, 1, 0),
        Parent = header,
    })
    local arrow = Create.text({
        Name = "Arrow",
        Text = "v",
        TextColor3 = Theme.Colors.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -4, 0, 0),
        Size = UDim2.fromOffset(16, Theme.Sizes.ControlHeight),
        Parent = header,
    })

    local panel = Create("Frame", {
        Name = "Panel",
        BackgroundColor3 = Theme.Colors.SectionHeader,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Visible = false,
        LayoutOrder = 2,
        Parent = frame,
    }, { Create.corner(4), Create.list(3), Create.padding(4, 4, 4, 4) })

    local search = Create("TextBox", {
        Name = "Search",
        BackgroundColor3 = Theme.Colors.Control,
        Size = UDim2.new(1, 0, 0, 20),
        Font = Theme.Fonts.Regular,
        PlaceholderText = "Search...",
        PlaceholderColor3 = Theme.Colors.SubText,
        Text = "",
        TextColor3 = Theme.Colors.Text,
        TextSize = Theme.Sizes.SmallTextSize + 1,
        ClearTextOnFocus = false,
        Visible = false,
        LayoutOrder = 1,
        Parent = panel,
    }, { Create.corner(4), Create.padding(0, 6, 0, 6) })

    local list = Create("ScrollingFrame", {
        Name = "List",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 0),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Theme.Colors.Stroke,
        LayoutOrder = 2,
        Parent = panel,
    }, { Create.list(2) })

    local value = multi and {} or nil
    local currentOptions = {}
    local open = false

    local function resolveOptions()
        local source = options.Options
        if type(source) == "function" then
            local ok, result = pcall(source)
            source = ok and result or {}
        end
        return type(source) == "table" and source or {}
    end

    local function summary()
        if multi then
            local selected = Util.setToList(value)
            if #selected == 0 then
                return "None"
            elseif #selected <= 2 then
                return table.concat(selected, ", ")
            end
            return #selected .. " selected"
        end
        return value ~= nil and tostring(value) or "None"
    end

    local function isSelected(option)
        if multi then
            return value[option] == true
        end
        return value == option
    end

    local buildList

    local function commit()
        valueLabel.Text = summary()
        Binding.write(control, options, multi and Util.deepCopy(value) or value)
    end

    function buildList()
        for _, child in ipairs(list:GetChildren()) do
            if child:IsA("TextButton") then
                child:Destroy()
            end
        end
        local query = string.lower(search.Text)
        local shown = 0
        for _, option in ipairs(currentOptions) do
            local text = tostring(option)
            if query == "" or string.find(string.lower(text), query, 1, true) then
                shown += 1
                local selected = isSelected(option)
                local item = Create("TextButton", {
                    Name = "Option",
                    BackgroundColor3 = selected and Theme.Colors.ControlHover or Theme.Colors.Control,
                    Size = UDim2.new(1, -4, 0, ITEM_HEIGHT),
                    Font = selected and Theme.Fonts.Medium or Theme.Fonts.Regular,
                    Text = (multi and (selected and "[x]  " or "[  ]  ") or "") .. text,
                    TextColor3 = selected and Theme.Colors.Text or Theme.Colors.SubText,
                    TextSize = Theme.Sizes.SmallTextSize + 1,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    AutoButtonColor = false,
                    LayoutOrder = shown,
                    Parent = list,
                }, { Create.corner(3), Create.padding(0, 6, 0, 6) })
                item.MouseButton1Click:Connect(function()
                    if multi then
                        value[option] = (not value[option]) or nil
                        commit()
                        buildList()
                    else
                        value = option
                        commit()
                        control:Close()
                    end
                end)
            end
        end
        list.Size = UDim2.new(1, 0, 0, math.min(shown * (ITEM_HEIGHT + 2), MAX_LIST_HEIGHT))
    end

    function control:Open()
        currentOptions = resolveOptions()
        search.Visible = #currentOptions > SEARCH_THRESHOLD
        search.Text = ""
        open = true
        panel.Visible = true
        arrow.Text = "^"
        buildList()
    end

    function control:Close()
        open = false
        panel.Visible = false
        arrow.Text = "v"
    end

    function control:Refresh()
        currentOptions = resolveOptions()
        if open then
            buildList()
        end
    end

    function control:SetOptions(newOptions)
        options.Options = newOptions
        control:Refresh()
    end

    local function apply(newValue)
        if multi then
            value = type(newValue) == "table" and Util.deepCopy(newValue) or {}
        else
            value = newValue
        end
        valueLabel.Text = summary()
        if open then
            buildList()
        end
    end

    apply(Binding.attach(control, options, apply))

    maid:Give(header.MouseButton1Click:Connect(function()
        if open then
            control:Close()
        else
            control:Open()
        end
    end))
    maid:Give(search:GetPropertyChangedSignal("Text"):Connect(function()
        if open then
            buildList()
        end
    end))

    section:_register(frame, options.Text, options.Tooltip)

    function control:Set(newValue)
        apply(newValue)
        commit()
    end

    function control:Get()
        return multi and Util.deepCopy(value) or value
    end

    return control
end
