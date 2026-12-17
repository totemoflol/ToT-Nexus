--[[
    UI/Controls/Dropdown.lua
    Single or multi-select list that expands in place (Atlas AddDropdown).

        section:AddDropdown({
            Text = "Field",
            Flag = "autofarm.field1",
            Options = { "Sunflower Field", "Rose Field" },  -- or a function returning a list
            Multi = false,          -- true: value is a set { [option] = true }
            Action = false,         -- true: a list of actions (no value kept, only the name shown)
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
local Style = require("UI/Style")
local Binding = require("UI/Binding")
local Info = require("UI/Controls/Info")
local Animate = require("UI/Animate")
local Util = require("Core/Util")

local ITEM_HEIGHT = 20 -- [Atlas] DropdownButton: UDim2.new(1, 0, 0, 20)
local MAX_LIST_HEIGHT = 170
local SEARCH_THRESHOLD = 8

return function(section, options)
    local control = { Section = section }
    local multi = options.Multi == true
    local maid = section.Window.Maid

    -- [Atlas shot] a grey (52, 53, 57) bar, 211 px wide (263 for long
    -- names; Width / Wide change it), reading "Name: Value" in grey
    -- GothamBold 14 with a white chevron on the right. A multi-select list
    -- shows only its name, as in Atlas.
    local width = options.Wide and UDim.new(1, -Theme.Sizes.SliderInset) or UDim.new(0, options.Width or Theme.Sizes.ControlWidth)
    local frame = Create("Frame", {
        Name = "Dropdown",
        BackgroundTransparency = 1,
        Size = UDim2.new(width.Scale, width.Offset, 0, Theme.Sizes.ControlHeight),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    }, { Create.list(Theme.Sizes.ControlGap) })
    control.Frame = frame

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
    })
    Style.edge(header, 0.88)
    -- the name and value sit side by side in their own frame, so the list
    -- layout does not move the chevron
    local textRow = Create("Frame", {
        Name = "Content",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(9, 0),
        Size = UDim2.new(1, -37 - (Info.has(options) and Info.SIZE + 6 or 0), 1, 0),
        ClipsDescendants = true,
        Parent = header,
    }, { Create.list(0, Enum.FillDirection.Horizontal) })
    Create.text({
        Name = "Label",
        Text = tostring(options.Text or ""),
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        LayoutOrder = 1,
        Parent = textRow,
    })
    local valueLabel = Create.text({
        Name = "Value",
        Font = Theme.Fonts.Bold,
        TextSize = Theme.Sizes.TextSize,
        TextColor3 = Theme.Colors.SubText,
        Size = UDim2.new(0, 0, 1, 0),
        AutomaticSize = Enum.AutomaticSize.X,
        Visible = not multi and not options.Action,
        LayoutOrder = 2,
        Parent = textRow,
    })
    -- chevron: two short white bars meeting at the bottom
    local arrow = Create("Frame", {
        Name = "Arrow",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -6, 0.5, 0), -- [Atlas shot] 14 x 8, centred 13 px from the right
        Size = UDim2.fromOffset(14, 8),
        Rotation = 0, -- 180 while the list is open
        Parent = header,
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
            Parent = arrow,
        }, { Create.corner(1) })
    end

    -- description: a "?" inside the header, left of the chevron (pressing it does not open the list)
    Info.attach(section, header, options, { Position = UDim2.new(1, -26, 0.5, 0) })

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
    Style.edge(search, 0.88)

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
        if not multi then
            return ": " .. (value ~= nil and tostring(value) or "None") -- [Atlas shot] "Field: Dandelion Field"
        end
        local selected = Util.setToList(value)
        if #selected == 0 then
            return "None"
        elseif #selected <= 2 then
            return table.concat(selected, ", ")
        end
        return #selected .. " selected"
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
                        if options.Action then
                            value = nil -- an action list keeps no choice
                        end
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
        buildList()
        Animate.reveal(panel, true) -- [QoL] grows open
        Animate.tween(arrow, { Rotation = 180 })
    end

    function control:Close()
        open = false
        Animate.reveal(panel, false) -- [QoL] folds shut
        Animate.tween(arrow, { Rotation = 0 })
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

    section:_register(frame, options.Text)

    function control:Set(newValue)
        apply(newValue)
        commit()
    end

    function control:Get()
        return multi and Util.deepCopy(value) or value
    end

    return control
end
