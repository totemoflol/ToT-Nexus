--[[
    UI/Sidebar.lua
    Search box and tab buttons.
      Classic  [Atlas shot] a (30, 30, 30) strip, 95 px wide: Search on top, a divider, then one
               24 px button per tab, 4 px apart
      Modern   a floating card with the search box on top and the tabs under it

    window.Sidebar is the page the tab buttons are put on, window.SearchBox the search text box.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Sidebar = {}

local MARGIN = 8 -- px around the card (Modern)

local function buildSearch(window, panel)
    local frame = Create("Frame", { Name = "SearchBox", BorderSizePixel = 0, Parent = panel }, { Create.corner("Corner") })
    -- magnifier: a ring and a short handle
    Create("Frame", {
        Name = "Icon",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 6, 0.5, -1),
        Size = UDim2.fromOffset(9, 9),
        Parent = frame,
    }, {
        Create.corner(5),
        Create("UIStroke", { Color = "@TabText", Thickness = 1.5 }),
        Create("Frame", {
            Name = "Handle",
            BorderSizePixel = 0,
            BackgroundColor3 = "@TabText",
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(10, 10),
            Size = UDim2.fromOffset(5, 2),
            Rotation = 45,
        }),
    })
    local box = Create("TextBox", {
        Name = "Search",
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Position = UDim2.fromOffset(22, 0),
        Size = UDim2.new(1, -40, 1, 0),
        PlaceholderText = "Search",
        PlaceholderColor3 = "@TabText",
        Text = "",
        TextColor3 = "@Text",
        TextXAlignment = Enum.TextXAlignment.Left,
        ClearTextOnFocus = false,
        Parent = frame,
    })
    local clear = Create("TextButton", {
        Name = "Clear",
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 20, 1, 0),
        Text = "x",
        Font = Theme.Fonts.Bold,
        TextColor3 = "@Hint",
        TextSize = 13,
        AutoButtonColor = false,
        Visible = false,
        ZIndex = 2,
        Parent = frame,
    })
    box:GetPropertyChangedSignal("Text"):Connect(function()
        clear.Visible = box.Text ~= ""
        window:Filter(box.Text)
    end)
    clear.MouseButton1Click:Connect(function()
        box.Text = ""
    end)
    Theme.layout(frame, function(_, sizes, modern)
        box.Font = modern and Theme.Fonts.Regular or Theme.Fonts.Bold
        box.TextSize = sizes.TabTextSize
        frame.Position = modern and UDim2.fromOffset(6, 6) or UDim2.fromOffset(5, sizes.TopBarHeight - sizes.TitleBarHeight)
        frame.Size = UDim2.new(1, modern and -12 or -10, 0, sizes.SidebarButtonHeight)
    end)
    Theme.style(frame, function(_, style, colors)
        local modern = style == "Modern"
        frame.BackgroundColor3 = modern and colors.Control or colors.TabSelected
        frame.BackgroundTransparency = modern and 0.35 or 0.96
        Style.paintEdge(frame, style, colors.Text, 0.93)
    end)
    window.SearchBox = box
end

function Sidebar.build(window)
    local panel = Create("Frame", {
        Name = "Sidebar",
        BackgroundColor3 = "@Sidebar",
        BorderSizePixel = 0,
        Parent = window.Main,
    })
    local corner = Create.corner(0)
    corner.Parent = panel
    -- Classic: only the lower left corner is round, like the window's
    local fills = {}
    for index = 1, 2 do
        fills[index] = Create("Frame", { Name = "Fill", BorderSizePixel = 0, BackgroundColor3 = "@Sidebar", ZIndex = 0, Parent = panel })
    end
    Theme.glass(panel, "Sidebar")
    Style.edge(panel, 0.93)
    buildSearch(window, panel)
    local divider = Create("Frame", {
        Name = "Divider",
        BorderSizePixel = 0,
        BackgroundColor3 = "@SidebarDivider",
        Parent = panel,
    })
    local list = Create.list(0)
    window.Sidebar = Create("ScrollingFrame", {
        Name = "Tabs",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 0,
        Parent = panel,
    }, { list })
    Theme.layout(panel, function(_, sizes, modern)
        corner.CornerRadius = UDim.new(0, modern and sizes.CardCorner or sizes.WindowCorner)
        local round = sizes.WindowCorner
        fills[1].Size = UDim2.new(1, 0, 0, round)
        fills[2].Position = UDim2.new(1, -round, 0, round)
        fills[2].Size = UDim2.new(0, round, 1, -round)
        for _, fill in ipairs(fills) do
            fill.Visible = not modern
        end
        local pad, top
        if modern then
            panel.Position = UDim2.fromOffset(MARGIN, sizes.TitleBarHeight)
            panel.Size = UDim2.new(0, sizes.SidebarWidth - 2 * MARGIN, 1, -sizes.TitleBarHeight - MARGIN)
            pad, top = 6, 6 + sizes.SidebarButtonHeight + 6
        else
            panel.Position = UDim2.fromOffset(0, sizes.TitleBarHeight)
            panel.Size = UDim2.new(0, sizes.SidebarWidth, 1, -sizes.TitleBarHeight)
            pad = 5
            local below = sizes.TopBarHeight - sizes.TitleBarHeight + sizes.SidebarButtonHeight + sizes.SidebarButtonGap
            divider.Position = UDim2.fromOffset(pad, below)
            divider.Size = UDim2.new(1, -2 * pad, 0, 2)
            top = below + 2 + sizes.SidebarButtonGap
        end
        divider.Visible = not modern
        list.Padding = UDim.new(0, sizes.SidebarButtonGap)
        window.Sidebar.Position = UDim2.fromOffset(pad, top)
        window.Sidebar.Size = UDim2.new(1, -2 * pad, 1, -top - pad)
    end)
    return panel
end

return Sidebar
