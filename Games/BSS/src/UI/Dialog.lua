--[[
    UI/Dialog.lua
    A question in a panel over the window: a title, a text, an optional list in groups that
    scrolls, and a row of buttons. A press beside it closes it, like Cancel.

        Dialog.open(window, {
            Title = "Convert this config?",
            Text = "It becomes a new config here.",
            Groups = { { Title = "Not in ToT Hub", Items = { "Puppy balls", "Aphids" } } },
            Buttons = {
                { Text = "Convert And Use", Kind = "primary", Callback = fn },
                { Text = "Cancel" },            -- every button closes the panel first
            },
            Closed = fn,                        -- however it was closed
        })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Dialog = {}

local WIDTH, MARGIN = 440, 14
local BUTTON, GAP = 26, 6
local LINE = 18 -- px for one item
local MOST = 0.88 -- share of the window it may take

local function textButton(parent, spec, order, width, onClick)
    local button = Create("TextButton", {
        Name = "Button",
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = order,
        Size = width,
        Parent = parent,
    }, { Create.corner("Corner") })
    local label = Create.text({
        Name = "Label",
        Text = spec.Text,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 2,
        Parent = button,
    })
    Style.button(button, label, spec.Kind)
    button.MouseButton1Click:Connect(onClick)
    return button
end

function Dialog.open(window, options)
    local groups = options.Groups or {}
    window:OpenOverlay(function(overlay)
        local lines = 0
        for _, group in ipairs(groups) do
            lines += #group.Items + 1.6 -- its title and the space under it
        end
        local textHeight = options.TextHeight or 34
        local top = 38 + textHeight + 8
        local bottom = MARGIN + BUTTON + 10
        local wanted = top + lines * LINE + bottom
        local panel = Create("Frame", {
            Name = "Dialog",
            Active = true, -- a press on it must not close it
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(0, WIDTH, MOST, 0),
            BackgroundColor3 = "@Section",
            BorderSizePixel = 0,
            Parent = overlay,
        }, {
            Create.corner("CardCorner"),
            Create("UISizeConstraint", { MaxSize = Vector2.new(WIDTH, wanted) }), -- no taller than what is in it
        })
        Style.edge(panel, 0.88)
        Create.text({
            Name = "Title",
            Text = options.Title,
            Font = Theme.Fonts.Bold,
            TextSize = 15,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.fromOffset(MARGIN, 10),
            Size = UDim2.new(1, -2 * MARGIN, 0, 20),
            Parent = panel,
        })
        Create.text({
            Name = "Text",
            Text = options.Text or "",
            TextSize = 12,
            TextColor3 = "@SubText",
            TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Top,
            Position = UDim2.fromOffset(MARGIN, 36),
            Size = UDim2.new(1, -2 * MARGIN, 0, textHeight),
            Parent = panel,
        })
        if #groups > 0 then
            local list = Create("ScrollingFrame", {
                Name = "List",
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                CanvasSize = UDim2.fromOffset(0, lines * LINE),
                ScrollingDirection = Enum.ScrollingDirection.Y,
                ScrollBarThickness = 3,
                ScrollBarImageColor3 = "@Text",
                ScrollBarImageTransparency = 0.7,
                Position = UDim2.fromOffset(MARGIN, top),
                Size = UDim2.new(1, -2 * MARGIN + 6, 1, -top - bottom),
                Parent = panel,
            })
            local y = 0
            local function line(name, text, properties)
                properties.Name, properties.Text, properties.Parent = name, text, list
                properties.TextTruncate = Enum.TextTruncate.AtEnd
                properties.Position = UDim2.fromOffset(name == "Item" and 10 or 0, y)
                properties.Size = UDim2.new(1, name == "Item" and -20 or -10, 0, LINE)
                Create.text(properties)
                y += LINE
            end
            for _, group in ipairs(groups) do
                line("Group", group.Title, { Font = Theme.Fonts.Bold, TextSize = 12 })
                for _, item in ipairs(group.Items) do
                    line("Item", item, { TextSize = 12, TextColor3 = "@SubText" })
                end
                y += LINE * 0.6
            end
        end
        local row = Create("Frame", {
            Name = "Buttons",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.new(0, MARGIN, 1, -MARGIN),
            Size = UDim2.new(1, -2 * MARGIN, 0, BUTTON),
            Parent = panel,
        }, { Create.list(GAP, Enum.FillDirection.Horizontal) })
        local count = #options.Buttons
        for order, spec in ipairs(options.Buttons) do
            textButton(row, spec, order, UDim2.new(1 / count, -GAP * (count - 1) / count, 1, 0), function()
                window:CloseOverlay()
                if spec.Callback then
                    task.spawn(spec.Callback)
                end
            end)
        end
        return panel
    end, options.Closed)
end

return Dialog
