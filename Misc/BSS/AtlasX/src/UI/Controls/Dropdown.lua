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

local ITEM_HEIGHT = 20 -- [Atlas] DropdownButton: UDim2.new(1, 0, 0, 20)
local MAX_LIST_HEIGHT = 170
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
    }, { Create.list(Theme.Sizes.ControlGap) })
    control.Frame = frame

    -- [Atlas] header text "   " .. name .. "  " .. value (GothamBold).
    local header = Create("TextButton", {
        Name = "Header",
        BackgroundColor3 = Theme.Colors.Control,
        ClipsDescendants = true,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = 1,
        Parent = frame,
    }, {
        Create.corner(Theme.Sizes.Corner),
        Create.padding(0, 22, 0, 10),
        Create.list(8, Enum.FillDirection.Horizontal),
    })
    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        LayoutOrder = 1,
        Parent = header,
    })
    local valueLabel = Create.text({
        Name = "Value",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        LayoutOrder = 2,
        Parent = header,
    })
    local arrow = Create.text({
        Name = "Arrow",
        Text = ">",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextXAlignment = Enum.TextXAlignment.Center,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 16, 0.5, 0),
        Size = UDim2.fromOffset(14, 14),
        Rotation = 180,
        Parent = header,
    })

    local panel = Create("Frame", {
        Name = "Panel",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Visible = false,
        LayoutOrder = 2,
        Parent = frame,
    }, { Create.list(Theme.Sizes.ControlGap) })

    local search = Create("TextBox", {
        Name = "Search",
        BackgroundColor3 = Theme.Colors.Control,
        Size = UDim2.new(1, 0, 0, Theme.Sizes.ControlHeight),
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
    }, { Create.corner(Theme.Sizes.Corner), Create.padding(0, 6, 0, 10) })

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
    }, { Create.list(Theme.Sizes.ControlGap) })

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
                -- [Atlas] "   " .. (selected and "✓ " or "") .. name, GothamBold 14, grey 200
                local item = Create("TextButton", {
                    Name = "Option",
                    BackgroundColor3 = Theme.Colors.Control,
                    Size = UDim2.new(1, -4, 0, ITEM_HEIGHT),
                    Font = Theme.Fonts.Bold,
                    Text = Theme.Sizes.TextIndent .. (selected and (Theme.CheckMark .. " ") or "") .. text,
                    TextColor3 = selected and Theme.Colors.Text or Theme.Colors.SubText,
                    TextSize = Theme.Sizes.LabelTextSize,
                    TextXAlignment = Enum.TextXAlignment.Left,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    AutoButtonColor = false,
                    LayoutOrder = shown,
                    Parent = list,
                }, { Create.corner(Theme.Sizes.Corner) })
                item:SetAttribute("Option", text)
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
        list.Size = UDim2.new(1, 0, 0, math.min(shown * (ITEM_HEIGHT + Theme.Sizes.ControlGap), MAX_LIST_HEIGHT))
    end

    function control:Open()
        currentOptions = resolveOptions()
        search.Visible = #currentOptions > SEARCH_THRESHOLD
        search.Text = ""
        open = true
        panel.Visible = true
        arrow.Rotation = 90
        buildList()
    end

    function control:Close()
        open = false
        panel.Visible = false
        arrow.Rotation = 180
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
