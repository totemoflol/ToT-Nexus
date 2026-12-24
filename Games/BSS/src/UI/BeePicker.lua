--[[
    UI/BeePicker.lua
    Picks one bee for a hive cell: every bee type by rarity, each with its honeycomb cell in small, in a
    panel over the window.

        BeePicker.open(window, {
            Title = "Cell 3,4",
            Note = "Now: Precise Bee",
            Selected = "TadpoleBee",                -- the planned bee, marked
            Pick = function(beeType) end,           -- nil = "No change"
        })
        BeePicker.displayName("PreciseBee")         -- "Precise Bee"
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local BeeLook = require("Game/BeeLook")
local Create = require("UI/Create")
local Data = require("Game/Data")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local BeePicker = {}

local COLUMNS = 4
local ROW, GAP = 24, 4
local ICON = 18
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

local function beeButton(parent, text, order, kind, onClick)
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
    Style.button(button, label, kind)
    button.MouseButton1Click:Connect(onClick)
    return button
end

-- The bee's honeycomb cell, small, at the left end of its button.
local function addCell(button, beeType)
    local look = BeeLook.of(beeType)
    if not look then
        return
    end
    Create("ImageLabel", {
        Name = "Cell",
        Image = look.Symbol,
        ImageColor3 = look.Tint,
        BackgroundColor3 = look.Plate,
        BorderSizePixel = 0,
        ScaleType = Enum.ScaleType.Fit,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 4, 0.5, 0),
        Size = UDim2.fromOffset(ICON, ICON),
        ZIndex = 2,
        Parent = button,
    }, { Create.corner(5), Create("UIStroke", { Color = BeeLook.Rim, Thickness = 1 }) })
    local label = button.Label
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Position = UDim2.fromOffset(ICON + 9, 0)
    label.Size = UDim2.new(1, -ICON - 11, 1, 0)
end

--[[
    Every bee type by rarity, as buttons that fill `frame` (its Size and Position are the caller's):
        local list = BeePicker.list({ Size = ..., Parent = ... }, 3, function(beeType) end)
        list:Select("PreciseBee")      -- marks it (nil: none)
]]
function BeePicker.list(properties, columns, choose)
    local list = { Buttons = {} }
    local frame = Create("ScrollingFrame", {
        Name = "List",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = "@Text",
        ScrollBarImageTransparency = 0.7,
        Position = properties.Position,
        Size = properties.Size,
        Parent = properties.Parent,
    }, { Create.list(5), Create.padding(0, 8, 4, 0) })
    list.Frame = frame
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
            Parent = frame,
        })
        local lines = math.ceil(#bees / columns)
        local grid = Create("Frame", {
            Name = rarity,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, lines * (ROW + GAP) - GAP),
            LayoutOrder = index * 2 + 1,
            Parent = frame,
        }, {
            Create("UIGridLayout", {
                CellPadding = UDim2.fromOffset(GAP, GAP),
                CellSize = UDim2.new(1 / columns, -GAP * (columns - 1) / columns - 0.5, 0, ROW),
                SortOrder = Enum.SortOrder.LayoutOrder,
            }),
        })
        for order, beeType in ipairs(bees) do
            local name = string.gsub(BeePicker.displayName(beeType), " Bee$", "")
            list.Buttons[beeType] = beeButton(grid, name, order, function()
                return list.Selected == beeType and "primary" or nil
            end, function()
                choose(beeType)
            end)
            addCell(list.Buttons[beeType], beeType)
        end
    end

    function list:Select(beeType)
        local before = self.Selected
        self.Selected = beeType
        for _, changed in pairs({ before, beeType }) do
            if self.Buttons[changed] then
                Theme.restyle(self.Buttons[changed])
            end
        end
    end
    return list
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
        BeePicker.list({ Position = UDim2.fromOffset(14, 38), Size = UDim2.new(1, -22, 1, -38 - 48), Parent = panel }, COLUMNS, choose)
            :Select(options.Selected)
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
        beeButton(footer, options.Selected and "Remove from the plan" or "Leave it as it is", 1, nil, function()
            choose(nil)
        end)
        beeButton(footer, "Close", 2, nil, function()
            window:CloseOverlay()
        end)
        return panel
    end)
end

return BeePicker
