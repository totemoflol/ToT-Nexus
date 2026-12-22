--[[
    UI/BeePicker.lua
    Picks one bee for a hive cell: every bee type by rarity, in a panel over the window.

        BeePicker.open(window, {
            Title = "Cell 3,4",
            Note = "Now: Precise Bee",
            Selected = "TadpoleBee",                -- the planned bee, marked
            Pick = function(beeType) end,           -- nil = "No change"
        })
        BeePicker.displayName("PreciseBee")         -- "Precise Bee"
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Data = require("Game/Data")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local BeePicker = {}

local COLUMNS = 4
local ROW, GAP = 24, 4
local RARITY_COLORS = {
    Common = Color3.fromRGB(214, 180, 134),
    Rare = Color3.fromRGB(203, 213, 225),
    Epic = Color3.fromRGB(250, 204, 77),
    Legendary = Color3.fromRGB(94, 222, 232),
    Mythic = Color3.fromRGB(192, 132, 252),
}

function BeePicker.displayName(beeType)
    local name = string.gsub(tostring(beeType), "Bee$", "")
    name = string.gsub(name, "(%l)(%u)", "%1 %2")
    return name .. " Bee"
end

local function beeButton(parent, text, order, selected, onClick)
    local button = Create("TextButton", {
        Name = "Choice",
        Text = "",
        AutoButtonColor = false,
        LayoutOrder = order,
        Parent = parent,
    }, { Create.corner("Corner") })
    local label = Create.text({
        Name = "Label",
        Text = text,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(3, 0),
        Size = UDim2.new(1, -6, 1, 0),
        ZIndex = 2,
        Parent = button,
    })
    Style.button(button, label, selected and "primary" or nil)
    button.MouseButton1Click:Connect(onClick)
end

function BeePicker.open(window, options)
    local function choose(beeType)
        window:CloseOverlay()
        options.Pick(beeType)
    end
    window:OpenOverlay(function(overlay)
        local panel = Create("Frame", {
            Name = "BeePicker",
            Active = true, -- a press on it must not close it
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(0, 460, 0.88, 0),
            BackgroundColor3 = "@Section",
            BorderSizePixel = 0,
            Parent = overlay,
        }, { Create.corner("CardCorner") })
        Style.edge(panel, 0.88)
        Create.text({
            Name = "Title",
            Text = options.Title,
            Font = Theme.Fonts.Bold,
            TextSize = 15,
            Position = UDim2.fromOffset(14, 10),
            Size = UDim2.new(0.5, -14, 0, 20),
            Parent = panel,
        })
        Create.text({
            Name = "Note",
            Text = options.Note or "",
            TextSize = 12,
            TextColor3 = "@Hint",
            TextXAlignment = Enum.TextXAlignment.Right,
            TextTruncate = Enum.TextTruncate.AtEnd,
            Position = UDim2.new(0.5, 0, 0, 10),
            Size = UDim2.new(0.5, -14, 0, 20),
            Parent = panel,
        })
        local list = Create("ScrollingFrame", {
            Name = "List",
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Position = UDim2.fromOffset(14, 38),
            Size = UDim2.new(1, -22, 1, -38 - 48),
            CanvasSize = UDim2.new(),
            AutomaticCanvasSize = Enum.AutomaticSize.Y,
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = "@Text",
            ScrollBarImageTransparency = 0.7,
            Parent = panel,
        }, { Create.list(5), Create.padding(0, 8, 4, 0) })
        for index, rarity in ipairs(Data.RarityOrder) do
            local bees = Data.BeesByRarity[rarity]
            Create.text({
                Name = "Rarity",
                Text = rarity,
                Font = Theme.Fonts.Bold,
                TextSize = 11,
                TextColor3 = RARITY_COLORS[rarity] or "@SubText",
                Size = UDim2.new(1, 0, 0, 14),
                LayoutOrder = index * 2,
                Parent = list,
            })
            local lines = math.ceil(#bees / COLUMNS)
            local grid = Create("Frame", {
                Name = rarity,
                BackgroundTransparency = 1,
                Size = UDim2.new(1, 0, 0, lines * (ROW + GAP) - GAP),
                LayoutOrder = index * 2 + 1,
                Parent = list,
            }, {
                Create("UIGridLayout", {
                    CellPadding = UDim2.fromOffset(GAP, GAP),
                    CellSize = UDim2.new(1 / COLUMNS, -GAP * (COLUMNS - 1) / COLUMNS - 0.5, 0, ROW),
                    SortOrder = Enum.SortOrder.LayoutOrder,
                }),
            })
            for order, beeType in ipairs(bees) do
                local name = string.gsub(BeePicker.displayName(beeType), " Bee$", "")
                beeButton(grid, name, order, beeType == options.Selected, function()
                    choose(beeType)
                end)
            end
        end
        local footer = Create("Frame", {
            Name = "Footer",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.new(0, 14, 1, -12),
            Size = UDim2.new(1, -28, 0, 26),
            Parent = panel,
        }, {
            Create("UIGridLayout", {
                CellPadding = UDim2.fromOffset(6, 0),
                CellSize = UDim2.new(0.5, -3, 1, 0),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }),
        })
        beeButton(footer, options.Selected and "Remove from the plan" or "Leave it as it is", 1, false, function()
            choose(nil)
        end)
        beeButton(footer, "Close", 2, false, function()
            window:CloseOverlay()
        end)
        return panel
    end)
end

return BeePicker
