--[[
    UI/HiveDesigner.lua
    The hive drawn by ToT Hub instead of the one in the game (owner, 2026-12-26: "a fake hive with cool background, the hive
    has all slots, and the red highlighted ones are the ones that user hasnt unlocked ... if they put a bee on the ones they
    havent unlocked maybe turn it blue ... meaning its pending, so if the slot gets unlocked, the thing will automatically
    farm for that slot aswell"). Experimental: "Hive Designer" in Configuration/Beta (the normal build keeps UI/HiveEditor).

        HiveDesigner.open(window)     -- false and why when it cannot
        HiveDesigner.close()
        HiveDesigner.isOpen()

    All 50 slots as honeycomb cells, laid out like the game's hive (row 1 at the bottom, columns 2 and 4 half a cell higher),
    on the Honey scene of UI/Backdrop. A cell shows the bee planned for it, else the bee that is in it: at first it is the
    hive as it is. Its rim (HivePlan.look):
        red      the slot is not unlocked
        blue     a bee is planned on such a slot: Auto Build builds it as soon as the slot is unlocked (Buy Hive Slots and
                 Auto Progression buy slots)
        yellow   a planned bee that is not there yet
        green    planned and there
    Tap a cell, then a bee on the right; that bee again takes it out of the plan. Clear empties the drawing and the plan,
    Undo brings both back, My Hive makes the bees you have the plan. It changes the same plan as the Hive tab
    (Features/Hive/HivePlans). Nothing moves while it is open: the camera stays and farming goes on.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Backdrop = require("UI/Backdrop")
local Config = require("Configuration/ConfigManager")
local BeeLook = require("Game/BeeLook")
local BeePicker = require("UI/BeePicker")
local Create = require("UI/Create")
local Env = require("Core/Env")
local HivePlan = require("Game/HivePlan")
local HivePlans = require("Features/Hive/HivePlans")
local Style = require("UI/Style")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")

local HiveDesigner = {}

local ORDER = 52 -- above the window's three layers
local MARGIN = 10 -- px round the panel and the hive
local PANEL_SHARE, PANEL_MIN, PANEL_MAX = 0.34, 236, 330 -- of the screen's width; px
local REFRESH = 1 -- s
local MESSAGE = 4 -- s
local ROW, GAP, PAD = 28, 6, 12
local HEAD, FOOT = 30, 22 -- px over and under the hive
local SQRT3 = math.sqrt(3)
local NAMES_FROM = 22 -- px of a cell's side: smaller cells show no name

-- Colours of the drawing: a hive is honey and wax, whatever the window's theme.
local RIMS = {
    done = Color3.fromRGB(74, 222, 128),
    build = Color3.fromRGB(250, 204, 21),
    pending = Color3.fromRGB(59, 130, 246),
    locked = Color3.fromRGB(220, 38, 38),
    bee = Color3.fromRGB(120, 78, 20),
    empty = Color3.fromRGB(120, 78, 20),
}
local SELECTED = Color3.fromRGB(255, 255, 255)
local SOCKET = Color3.fromRGB(44, 30, 10) -- an empty cell
local SHUT = Color3.fromRGB(58, 20, 18) -- a slot that is not unlocked
local CASE = Color3.fromRGB(30, 20, 8) -- the hive's box
local WHITE, DARK = Color3.new(1, 1, 1), Color3.fromRGB(12, 10, 6)
local LEGEND = {
    { "done", "Ready" },
    { "build", "To build" },
    { "pending", "Waits for slot" },
    { "locked", "Not unlocked" },
}

local session = nil

-- A flat-top hexagon `side` px long from three turned rectangles (as UI/Logo and UI/Backdrop draw them).
local function hexagon(parent, name, side, zIndex)
    local holder = Create("Frame", {
        Name = name,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(side * 2, side * SQRT3),
        ZIndex = zIndex,
        Parent = parent,
    })
    local parts = {}
    for index, rotation in ipairs({ 0, 60, 120 }) do
        parts[index] = Create("Frame", {
            Name = "Part",
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(side, side * SQRT3),
            Rotation = rotation,
            ZIndex = zIndex,
            Parent = holder,
        })
    end
    return parts
end

local function paint(parts, color)
    for _, part in ipairs(parts) do
        part.BackgroundColor3 = color
    end
end

local function button(parent, name, text, kind, place, size, onClick)
    local frame = Create("TextButton", {
        Name = name,
        Text = "",
        AutoButtonColor = false,
        Position = place,
        Size = size,
        Parent = parent,
    }, { Create.corner(8) })
    local label = Create.text({
        Name = "Label",
        Text = text,
        Font = Theme.Fonts.Bold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 2,
        Parent = frame,
    })
    Style.button(frame, label, kind)
    frame.MouseButton1Click:Connect(onClick)
    return frame, label
end

local function say(text)
    session.Message, session.MessageUntil = text, os.clock() + MESSAGE
    session.Refresh()
end

-- The hive -----------------------------------------------------------------------------------------

-- Where a cell's middle is, in px from the hive's top left, for cells `side` px long.
local function middleOf(x, y, side)
    local height = side * SQRT3
    return side + (x - 1) * 1.5 * side, (HivePlan.ROWS - y) * height + height / 2 + (x % 2 == 1 and height / 2 or 0)
end

local function select(key)
    local before = session.Selected
    session.Selected = key
    for _, changed in pairs({ before, key }) do
        local entry = session.Cells[changed]
        if entry then
            entry.Drawn = nil
        end
    end
    session.Refresh()
end

-- Builds the hive for cells `side` px long.
local function buildHive(side)
    if session.Hive then
        session.Hive:Destroy()
    end
    local width, height = 2 * side + 1.5 * side * (HivePlan.COLUMNS - 1), side * SQRT3 * (HivePlan.ROWS + 0.5)
    local hive = Create("Frame", {
        Name = "Hive",
        BackgroundColor3 = CASE,
        BackgroundTransparency = 0.25,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.fromOffset(width + 2 * MARGIN, height + 2 * MARGIN),
        ZIndex = 2,
        Parent = session.Gui,
    }, {
        Create.corner(14),
        Create("UIStroke", { Color = BeeLook.Rim, Thickness = 2, Transparency = 0.35 }),
    })
    session.Hive, session.Cells = hive, {}
    local rim, names = math.max(2, math.floor(side * 0.12)), side >= NAMES_FROM
    for y = 1, HivePlan.ROWS do
        for x = 1, HivePlan.COLUMNS do
            local key = HivePlan.key(x, y)
            local mx, my = middleOf(x, y, side)
            -- only the inner 1.5 x the side takes presses: the columns stand that far apart
            local cell = Create("TextButton", {
                Name = "Cell_" .. key,
                Text = "",
                AutoButtonColor = false,
                BackgroundTransparency = 1,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromOffset(MARGIN + mx, MARGIN + my),
                Size = UDim2.fromOffset(1.5 * side, side * SQRT3),
                ZIndex = 3,
                Parent = hive,
            })
            local entry = {
                Button = cell,
                Rim = hexagon(cell, "Rim", side - 1, 3),
                Plate = hexagon(cell, "Plate", side - 1 - rim, 4),
                Sign = Create("ImageLabel", {
                    Name = "Sign",
                    BackgroundTransparency = 1,
                    ScaleType = Enum.ScaleType.Fit,
                    AnchorPoint = Vector2.new(0.5, 0.5),
                    Position = UDim2.fromScale(0.5, names and 0.42 or 0.5),
                    Size = UDim2.fromOffset(side * 1.05, side * 1.05),
                    ZIndex = 5,
                    Visible = false,
                    Parent = cell,
                }),
                Name = Create("TextLabel", {
                    Name = "Bee",
                    BackgroundTransparency = 1,
                    Font = Theme.Fonts.Bold,
                    TextSize = math.clamp(math.floor(side * 0.3), 8, 14),
                    TextColor3 = WHITE,
                    TextStrokeColor3 = DARK,
                    TextStrokeTransparency = 0.2,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    Text = "",
                    AnchorPoint = Vector2.new(0.5, 1),
                    Position = UDim2.new(0.5, 0, 1, -math.floor(side * 0.12)),
                    Size = UDim2.new(1, 0, 0, math.clamp(math.floor(side * 0.3), 8, 14) + 2),
                    ZIndex = 6,
                    Visible = names,
                    Parent = cell,
                }),
            }
            session.Cells[key] = entry
            cell.MouseButton1Click:Connect(function()
                if session then
                    select(key)
                end
            end)
        end
    end
    session.Head = Create.text({
        Name = "Head",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 15,
        TextColor3 = WHITE,
        TextStrokeColor3 = DARK,
        TextStrokeTransparency = 0.4,
        TextXAlignment = Enum.TextXAlignment.Center,
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 0, -6),
        Size = UDim2.new(1, 120, 0, 20),
        ZIndex = 3,
        Parent = hive,
    })
    session.Foot = Create.text({
        Name = "Foot",
        Text = "",
        TextSize = 12,
        TextColor3 = WHITE,
        TextStrokeColor3 = DARK,
        TextStrokeTransparency = 0.4,
        TextXAlignment = Enum.TextXAlignment.Center,
        Position = UDim2.new(0.5, 0, 1, 6),
        AnchorPoint = Vector2.new(0.5, 0),
        Size = UDim2.new(1, 160, 0, 16),
        ZIndex = 3,
        Parent = hive,
    })
end

-- What a cell shows: its look (HivePlan.look) and the bee drawn in it.
local function cellLook(view)
    local look = HivePlan.look(view.state, view.bee, not view.cell or view.cell.locked == true)
    if session.Blank and look == "bee" then
        return "empty", nil
    end
    return look, (look ~= "locked" and look ~= "empty") and view.bee or nil
end

local function drawCell(key, view)
    local entry = session.Cells[key]
    if not entry or not view then
        return
    end
    local look, bee = cellLook(view)
    local selected = session.Selected == key
    local gifted = bee and view.cell and view.cell.gifted and view.cell.type == bee
    local drawn = table.concat({ look, tostring(bee), selected and "s" or "", gifted and "g" or "" }, "|")
    if entry.Drawn == drawn then
        return
    end
    entry.Drawn = drawn
    local face = bee and BeeLook.of(bee)
    paint(entry.Rim, selected and SELECTED or RIMS[look])
    paint(entry.Plate, face and face.Plate or (look == "locked" and SHUT) or (bee and Theme.mix(SOCKET, WHITE, 0.25)) or SOCKET)
    entry.Sign.Visible = face ~= nil
    if face then
        entry.Sign.Image, entry.Sign.ImageColor3 = face.Symbol, face.Tint
        entry.Sign.ImageTransparency = look == "pending" and 0.3 or 0
    end
    entry.Name.Text = bee and (HivePlan.shortName(bee, 8) .. (gifted and "*" or "")) or ""
    entry.Name.TextTransparency = look == "pending" and 0.25 or 0
end

-- The panel --------------------------------------------------------------------------------------------

local function swatch(parent, color, text, place)
    local row = Create("Frame", { Name = "Key", BackgroundTransparency = 1, Position = place, Size = UDim2.new(0.5, -GAP, 0, 16), Parent = parent })
    Create("Frame", {
        Name = "Swatch",
        BorderSizePixel = 0,
        BackgroundColor3 = color,
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 0, 0.5, 0),
        Size = UDim2.fromOffset(10, 10),
        Parent = row,
    }, { Create.corner(3) })
    Create.text({ Name = "Text", Text = text, TextSize = 11, TextColor3 = "@SubText", Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -16, 1, 0), Parent = row })
end

local function buildPanel(gui)
    local panel = Create("Frame", {
        Name = "Panel",
        Active = true,
        BackgroundColor3 = "@Section",
        BackgroundTransparency = 0.04,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -MARGIN, 0, MARGIN),
        ZIndex = 2,
        Parent = gui,
    }, { Create.corner(12) })
    Style.edge(panel, 0.86)
    session.Panel = panel
    local function line(name, y, height, properties)
        properties.Name = name
        properties.Position = UDim2.fromOffset(PAD, y)
        properties.Size = UDim2.new(1, -2 * PAD, 0, height)
        properties.TextTruncate = properties.TextWrapped and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd
        properties.Parent = panel
        return Create.text(properties)
    end
    line("Title", 9, 18, { Text = "Hive Designer", Font = Theme.Fonts.Bold, TextSize = 15 })
    session.Status = line("Status", 31, 26, { Text = "", TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })

    local top = 60
    local box = Create("Frame", {
        Name = "SaveAs",
        BackgroundColor3 = "@Control",
        BorderSizePixel = 0,
        Position = UDim2.fromOffset(PAD, top),
        Size = UDim2.new(1, -2 * PAD - 64 - GAP, 0, ROW),
        Parent = panel,
    }, { Create.corner(8) })
    session.Name = Create("TextBox", {
        Name = "Input",
        BackgroundTransparency = 1,
        ClearTextOnFocus = false,
        ClipsDescendants = true,
        Font = Theme.Fonts.Regular,
        PlaceholderText = "Name this hive",
        PlaceholderColor3 = "@Disabled",
        Text = HivePlans.loaded() or "",
        TextColor3 = "@Text",
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Size = UDim2.fromScale(1, 1),
        Parent = box,
    }, { Create.padding(0, 8, 0, 9) })
    button(panel, "Save", "Save", nil, UDim2.new(1, -PAD - 64, 0, top), UDim2.fromOffset(64, ROW), function()
        local _, message = HivePlans.saveAs(session.Name.Text)
        say(message)
    end)

    top += ROW + GAP + 2
    local legend = 2 * 16 + GAP
    local footer = 2 * ROW + 2 * GAP + PAD + legend + GAP
    session.CellTitle = line("Cell", top, 16, { Text = "", Font = Theme.Fonts.Bold, TextSize = 12 })
    session.Hint = line("Hint", top + 20, 120, {
        Text = "Tap a cell, then the bee you want there. The same bee again takes it out.\n\nA bee on a red slot turns blue: Auto Build puts it there as soon as the slot is unlocked.\n\nFarming goes on while this is open.",
        TextSize = 12,
        TextColor3 = "@Hint",
        TextWrapped = true,
        TextYAlignment = Enum.TextYAlignment.Top,
    })
    session.List = BeePicker.list({
        Position = UDim2.fromOffset(PAD, top + 20),
        Size = UDim2.new(1, -PAD - 4, 1, -(top + 20) - footer - GAP),
        Parent = panel,
    }, 2, function(beeType)
        local key = session.Selected
        if key then
            session.Blank = false
            HivePlans.put(key, session.List.Selected ~= beeType and beeType or nil)
        end
    end)

    local keys = Create("Frame", {
        Name = "Legend",
        BackgroundTransparency = 1,
        Position = UDim2.new(0, PAD, 1, -footer + GAP),
        Size = UDim2.new(1, -2 * PAD, 0, legend),
        Parent = panel,
    })
    for index, entry in ipairs(LEGEND) do
        local column, row = (index - 1) % 2, math.floor((index - 1) / 2)
        swatch(keys, RIMS[entry[1]], entry[2], UDim2.new(0.5 * column, column * GAP, 0, row * (16 + GAP)))
    end

    local third, half = UDim2.new(1 / 3, -(2 * PAD + 2 * GAP) / 3, 0, ROW), UDim2.new(0.5, -PAD - GAP / 2, 0, ROW)
    local function at(share, index, up)
        return UDim2.new(share.X.Scale * index, PAD + (share.X.Offset + GAP) * index, 1, -PAD - ROW * up - GAP * (up - 1))
    end
    button(panel, "Undo", "Undo", nil, at(third, 0, 2), third, function()
        local blank = session.Blank
        session.Blank = false -- before: the plan's listeners draw at once
        if not HivePlans.undo() then
            session.Blank = blank
            say("Nothing to undo")
        end
    end)
    button(panel, "Mine", "My Hive", nil, at(third, 1, 2), third, function()
        session.Blank = false
        HivePlans.set((HivePlan.snapshot(HivePlans.hiveCells())))
        say("The bees you have now are the plan. Undo brings the old one back")
    end)
    button(panel, "Clear", "Clear", "danger", at(third, 2, 2), third, function()
        session.Blank = true
        HivePlans.set({})
        say("Empty. Put the bees you want in, or Undo")
    end)
    local _, buildLabel = button(panel, "Build", "Build", "primary", at(half, 0, 1), half, function()
        say(HivePlans.build(not HivePlans.building()))
    end)
    session.BuildLabel = buildLabel
    button(panel, "Done", "Done", nil, at(half, 1, 1), half, function()
        HiveDesigner.close()
    end)
end

local function refresh()
    local views, result = HivePlans.view()
    local planned, waiting, locked = 0, 0, 0
    for key, view in pairs(views) do
        drawCell(key, view)
        local look = cellLook(view)
        planned += view.planned and 1 or 0
        waiting += look == "pending" and 1 or 0
        locked += (look == "locked" or look == "pending") and 1 or 0
    end
    local total = HivePlan.COLUMNS * HivePlan.ROWS
    session.Head.Text = session.Blank and "Your hive, empty" or "Your hive"
    session.Foot.Text = #HivePlans.hiveCells() == 0 and "No hive claimed yet: every slot counts as locked"
        or ("%d of %d slots unlocked%s"):format(total - locked, total, waiting > 0 and (", %d bees wait for their slot"):format(waiting) or "")
    local message = session.Message and os.clock() < session.MessageUntil and session.Message or nil
    session.Status.TextColor3 = Theme.Colors[message and "Accent" or "Hint"]
    session.Status.Text = message
        or planned > 0 and ("%d of %d planned bees ready%s"):format(result.matchedTotal, result.wantedTotal, waiting > 0 and (", %d waiting"):format(waiting) or "")
        or "Nothing planned: this is your hive as it is"
    session.BuildLabel.Text = HivePlans.building() and "Stop Building" or "Build"
    local key = session.Selected
    local view = key and views[key]
    session.Hint.Visible = view == nil
    session.List.Frame.Visible = view ~= nil
    if view then
        local cell, look = view.cell, cellLook(view)
        local now = (not cell or cell.locked) and "not unlocked"
            or HivePlan.isEmptyType(cell.type) and "empty"
            or BeePicker.displayName(cell.type) .. (cell.gifted and " (gifted)" or "")
        session.CellTitle.Text = look == "pending" and ("Cell %s: waits for the slot"):format(key) or ("Cell %s, now: %s"):format(key, now)
        session.List:Select(view.planned)
    else
        session.CellTitle.Text = ""
    end
end

-- Places the panel and the hive for the size the screen has now.
local function arrange()
    local screen = session.Gui.AbsoluteSize
    if screen.X < 1 or screen.Y < 1 then
        return
    end
    local panel = math.clamp(screen.X * PANEL_SHARE, PANEL_MIN, PANEL_MAX)
    session.Panel.Size = UDim2.fromOffset(panel, screen.Y - 2 * MARGIN)
    local free = screen.X - panel - MARGIN -- left of the panel
    local width, height = free - 4 * MARGIN, screen.Y - 4 * MARGIN - HEAD - FOOT
    local side = math.max(8, math.floor(math.min(width / (2 + 1.5 * (HivePlan.COLUMNS - 1)), height / (SQRT3 * (HivePlan.ROWS + 0.5)))))
    if session.Side ~= side then
        session.Side = side
        buildHive(side)
    end
    session.Hive.Position = UDim2.fromOffset(free / 2, (screen.Y + HEAD - FOOT) / 2)
end

function HiveDesigner.isOpen()
    return session ~= nil
end

function HiveDesigner.close()
    local old = session
    if not old then
        return
    end
    session = nil
    TaskManager:Cancel("hivedesigner")
    for _, connection in ipairs(old.Connections) do
        connection:Disconnect()
    end
    if old.Backdrop then
        old.Backdrop:Destroy()
    end
    old.Gui:Destroy()
    old.Window:SetVisible(true)
end

function HiveDesigner.open(window)
    if session then
        return true
    end
    local gui = Create("ScreenGui", {
        Name = "AtlasXHiveDesigner",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        IgnoreGuiInset = true,
        DisplayOrder = ORDER,
    })
    Env.protectGui(gui)
    gui.Parent = Env.guiParent()
    local scene = Create("TextButton", { -- the background, which also keeps every tap from the game
        Name = "Scene",
        Active = true,
        AutoButtonColor = false,
        Text = "",
        BackgroundColor3 = Color3.fromRGB(19, 12, 5),
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 0,
        Parent = gui,
    })
    session = {
        Window = window,
        Gui = gui,
        Refresh = refresh,
        Connections = {},
        Blank = false,
    }
    scene.MouseButton1Click:Connect(function()
        if session and session.Selected then
            select(nil)
        end
    end)
    local honey = Theme.Themes.Honey and Theme.Themes.Honey.Backdrop
    if honey then
        local backdrop = Backdrop.new(scene, gui)
        local corner = backdrop.Root:FindFirstChildOfClass("UICorner")
        if corner then
            corner:Destroy() -- it fills the screen
        end
        backdrop:SetAnimated(Config.get("ui.animatedbg") ~= false)
        backdrop:Set(honey)
        session.Backdrop = backdrop
    end
    window:SetVisible(false)
    window.Toggle.Button.Visible = false -- it would lie on the hive
    buildPanel(gui)
    arrange()
    refresh()

    local mine = session
    table.insert(session.Connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        if session == mine then
            arrange()
            refresh()
        end
    end))
    table.insert(session.Connections, HivePlans.onChanged(function()
        if session == mine then
            refresh()
        end
    end))
    TaskManager:Loop("hivedesigner", REFRESH, function()
        if session ~= mine then
            return false
        end
        if window.Visible then -- opened with its key
            HiveDesigner.close()
            return false
        end
        refresh()
        return nil
    end)
    if not HiveDesigner.Watched then
        HiveDesigner.Watched = true
        window.Maid:Give(HiveDesigner.close)
    end
    return true
end

return HiveDesigner
