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

    Returns { Set(value), Get(), Open(), Close(), SetOptions(list), Refresh(), Frame }.
    When Options is a function it is called again every time the list opens,
    so dynamic lists (configs, patterns) stay current. The list itself is made
    when it is opened for the first time.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")
local Style = require("UI/Style")
local Binding = require("UI/Binding")
local Field = require("UI/Controls/Field")
local OptionList = require("UI/OptionList")
local Animate = require("UI/Animate")
local Util = require("Core/Util")

local MAX_LIST_HEIGHT = 170
local SEARCH_THRESHOLD = 8 -- more options than this get a search box

return function(section, options)
    local control = { Section = section }
    local multi = options.Multi == true
    local value = multi and {} or nil
    local open = false
    local field, panel, search, list -- made by the layout / on first open
    local currentOptions = {}

    local frame = Create("Frame", {
        Name = "Dropdown",
        BackgroundTransparency = 1,
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local function resolveOptions()
        local source = options.Options
        if type(source) == "function" then
            local ok, result = pcall(source)
            source = ok and result or {}
        end
        return type(source) == "table" and source or {}
    end

    local function summary()
        if options.Action then
            return ""
        elseif not multi then
            return value ~= nil and tostring(value) or "None"
        end
        return Util.summarizeSet(value, 2)
    end

    local function isSelected(option)
        if multi then
            return value[option] == true
        end
        return value == option
    end

    local function commit()
        field:SetValue(summary())
        Binding.write(control, options, multi and Util.deepCopy(value) or value)
    end

    local function pick(option)
        if multi then
            value[option] = (not value[option]) or nil
            commit()
            list:Mark()
        else
            value = option
            commit()
            if options.Action then
                value = nil -- an action list keeps no choice
            end
            control:Close()
        end
    end

    local function showList()
        list:Show(currentOptions, search and search.Visible and search.Text or "")
        list.Frame.Size = UDim2.new(1, 0, 0, math.min(list.Height, MAX_LIST_HEIGHT))
    end

    local function buildPanel()
        local sizes, modern = Theme.Sizes, Theme.isModern()
        panel = Create("Frame", {
            Name = "Panel",
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            Visible = false,
            LayoutOrder = 2,
            Parent = frame,
        }, { Create.list(modern and 4 or sizes.ControlGap) })
        list = OptionList.new({ Name = "List", LayoutOrder = 2, Parent = panel }, { IsSelected = isSelected, Pick = pick })
        search = Create("TextBox", {
            Name = "Search",
            Size = UDim2.new(1, 0, 0, sizes.ControlHeight),
            Font = Theme.Fonts.Regular,
            PlaceholderText = "Search...",
            PlaceholderColor3 = "@Hint",
            Text = "",
            TextColor3 = "@Text",
            TextSize = 13,
            TextXAlignment = Enum.TextXAlignment.Left,
            ClearTextOnFocus = false,
            Visible = false,
            LayoutOrder = 1,
            Parent = panel,
        }, { Create.corner(sizes.Corner), Create.padding(0, 6, 0, 10) })
        Style.surface(search, "Control", 0.93)
        search:GetPropertyChangedSignal("Text"):Connect(function()
            if open then
                showList()
            end
        end)
    end

    function control:Open()
        if not panel then
            buildPanel()
        end
        currentOptions = resolveOptions()
        search.Text = ""
        search.Visible = #currentOptions > SEARCH_THRESHOLD
        open = true
        showList()
        Animate.reveal(panel, true) -- [QoL] grows open
        Animate.tween(field.Arrow, { Rotation = 180 })
    end

    function control:Close()
        if not open then
            return
        end
        open = false
        Animate.reveal(panel, false) -- [QoL] folds shut
        Animate.tween(field.Arrow, { Rotation = 0 })
    end

    function control:Refresh()
        if open then
            currentOptions = resolveOptions()
            showList()
        end
    end

    function control:SetOptions(newOptions)
        options.Options = newOptions
        control:Refresh()
    end

    local function set(newValue)
        if multi then
            value = type(newValue) == "table" and Util.deepCopy(newValue) or {}
        else
            value = newValue
        end
    end

    local function apply(newValue)
        set(newValue)
        field:SetValue(summary())
        if open then
            list:Mark()
        end
    end

    set(Binding.attach(control, options, apply))

    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        panel, search, list, open = nil, nil, nil, false
        local width = Field.width(options, modern)
        frame.Size = UDim2.new(width.Scale, width.Offset, 0, sizes.ControlHeight)
        Create.list(modern and 4 or sizes.ControlGap).Parent = frame
        local classic = (multi or options.Action) and "name" or "pair"
        field = Field.build(section, frame, options, { Classic = classic })
        field:SetValue(summary())
        field.Button.MouseButton1Click:Connect(function()
            if open then
                control:Close()
            else
                control:Open()
            end
        end)
    end)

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
