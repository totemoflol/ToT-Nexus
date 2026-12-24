--[[
    UI/HiveEditor.lua
    Planning on the real hive: the camera stands in front of it, every cell is a button right where the
    cell is, and a panel on the right lists the bees by rarity. Tap a cell, tap a bee. It changes the
    same plan as the Hive tab (Features/Hive/HivePlans), so both always show the same.

        HiveEditor.open(window)     -- false when the player has no hive
        HiveEditor.close()

    The buttons lie on the screen, not in the world: the camera looks straight at the hive, so a flat
    frame of the right size covers it exactly. A see-through sheet behind them keeps every other tap
    from the game (its own hive menu, walking). The flying bees are off the screen meanwhile: they come
    home and hover right before the cells. "Hide Old Faces" (hive.hidefaces) does the same to the faces of
    the bees that are there, so only the planned ones have one. It stays that way for the next time.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local BeePicker = require("UI/BeePicker")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Env = require("Core/Env")
local Hive = require("Game/Hive")
local HiveOverlay = require("UI/HiveOverlay")
local HiveCells = require("Game/HiveCells")
local HivePlan = require("Game/HivePlan")
local HivePlans = require("Features/Hive/HivePlans")
local HiveSpace = require("Game/HiveSpace")
local OffScreen = require("Game/OffScreen")
local Services = require("Core/Services")
local Style = require("UI/Style")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")
local World = require("Features/Hive/HiveEditor")

local HiveEditor = {}

local ORDER = 52 -- above the window's three layers
local MARGIN = 10 -- px around the panel
local PANEL_SHARE, PANEL_MIN, PANEL_MAX = 0.36, 236, 330 -- of the screen's width; px
local ROOM = 1.08 -- free space round the hive
local REFRESH = 1 -- s
local MESSAGE = 4 -- s
local ROW, GAP, PAD = 28, 6, 12
local FACES = 112 -- px, the width of Hide Old Faces beside the title

local session = nil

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

-- A message under the title for a moment (the window's own messages could lie behind the panel).
local function say(text)
    session.Message, session.MessageUntil = text, os.clock() + MESSAGE
    session.Refresh()
end

-- Panel -------------------------------------------------------------------------------------------

local function select(key)
    session.Selected = key
    session.Overlay:Select(key)
    session.Refresh()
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
    line("Title", 9, 18, { Text = "Hive Editor", Font = Theme.Fonts.Bold, TextSize = 15 }).Size = UDim2.new(1, -2 * PAD - FACES - GAP, 0, 18)
    local _, facesLabel = button(panel, "Faces", "", nil, UDim2.new(1, -PAD - FACES, 0, 6), UDim2.fromOffset(FACES, 24), function()
        local hide = not Config.get("hive.hidefaces")
        Config.set("hive.hidefaces", hide)
        say(hide and "Only the new bees have a face now" or "Your bees have their faces back")
    end)
    session.FacesLabel = facesLabel
    session.Status = line("Status", 31, 26, { Text = "", TextSize = 11, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })

    -- name and Save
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

    -- the chosen cell and its bees
    top += ROW + GAP + 2
    local footer = 2 * ROW + 2 * GAP + PAD
    session.CellTitle = line("Cell", top, 16, { Text = "", Font = Theme.Fonts.Bold, TextSize = 12 })
    session.Hint = line("Hint", top + 20, 96, {
        Text = "Tap a cell on your hive, then tap the bee you want there.\n\nGreen edge: you have it.\nRed or yellow edge: planned, still missing.\nGrey: slot not unlocked yet.",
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
            -- the marked bee again: take it out of the plan
            HivePlans.put(key, session.List.Selected ~= beeType and beeType or nil)
        end
    end)

    -- buttons
    local third, half = UDim2.new(1 / 3, -(2 * PAD + 2 * GAP) / 3, 0, ROW), UDim2.new(0.5, -PAD - GAP / 2, 0, ROW)
    local function at(share, index, up)
        return UDim2.new(share.X.Scale * index, PAD + (share.X.Offset + GAP) * index, 1, -PAD - ROW * up - GAP * (up - 1))
    end
    button(panel, "Undo", "Undo", nil, at(third, 0, 2), third, function()
        if not HivePlans.undo() then
            say("Nothing to undo")
        end
    end)
    button(panel, "Copy", "Copy Mine", nil, at(third, 1, 2), third, function()
        HivePlans.set((HivePlan.snapshot(HivePlans.hiveCells())))
        say("The bees you have now are the plan. Undo brings the old one back")
    end)
    button(panel, "Clear", "Clear", "danger", at(third, 2, 2), third, function()
        HivePlans.set({})
        say("The plan is empty. Undo brings it back")
    end)
    local _, buildLabel = button(panel, "Build", "Build", "primary", at(half, 0, 1), half, function()
        say(HivePlans.build(not HivePlans.building()))
    end)
    session.BuildLabel = buildLabel
    button(panel, "Done", "Done", nil, at(half, 1, 1), half, function()
        HiveEditor.close()
    end)
end

local function refresh()
    local views, result = HivePlans.view()
    session.Overlay:Update(views)
    local message = session.Message and os.clock() < session.MessageUntil and session.Message or nil
    session.Status.TextColor3 = Theme.Colors[message and "Accent" or "Hint"]
    session.Status.Text = message
        or result.wantedTotal > 0
            and ("%d of %d planned bees ready"):format(result.matchedTotal, result.wantedTotal)
        or "No bees planned yet"
    session.BuildLabel.Text = HivePlans.building() and "Stop Building" or "Build"
    local hide = Config.get("hive.hidefaces") == true
    session.FacesLabel.Text = hide and "Show Old Faces" or "Hide Old Faces"
    if hide and not session.ShowFaces then
        session.ShowFaces = HiveCells.hideFaces(session.Hive)
    elseif not hide and session.ShowFaces then
        session.ShowFaces()
        session.ShowFaces = nil
    end
    local key = session.Selected
    local view = key and views[key]
    session.Hint.Visible = view == nil
    session.List.Frame.Visible = view ~= nil
    if view then
        local cell = view.cell
        local now = (not cell or cell.locked) and "locked"
            or HivePlan.isEmptyType(cell.type) and "empty"
            or BeePicker.displayName(cell.type) .. (cell.gifted and " (gifted)" or "")
        session.CellTitle.Text = ("Cell %s, now: %s"):format(key, now)
        session.List:Select(view.planned)
    else
        session.CellTitle.Text = ""
    end
end

-- Camera and places ----------------------------------------------------------------------------------

-- Places the camera, the cells and the panel for the size the screen has now.
local function arrange()
    local wall, screen = session.Wall, session.Gui.AbsoluteSize
    local camera = workspace.CurrentCamera
    if screen.X < 1 or screen.Y < 1 then
        return
    end
    local panel = math.clamp(screen.X * PANEL_SHARE, PANEL_MIN, PANEL_MAX)
    local free = screen.X - panel - MARGIN
    local pixels = math.min(screen.Y / (wall.height * ROOM), free / (wall.width * ROOM)) -- per stud
    local distance = screen.Y / (2 * math.tan(math.rad(camera.FieldOfView) / 2) * pixels)
    local aside = wall.right * ((screen.X - free) / 2 / pixels) -- the hive stands in the middle of what the panel leaves free
    local eye = wall.center + wall.normal * distance + aside
    session.View = CFrame.lookAt(eye, eye - wall.normal)
    session.Panel.Size = UDim2.fromOffset(panel, screen.Y - 2 * MARGIN)

    if session.Pixels ~= pixels then
        session.Pixels = pixels
        if session.Canvas then
            session.Canvas:Destroy()
        end
        session.Canvas = Create("Frame", {
            Name = "Hive",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(wall.width * pixels, wall.height * pixels),
            Parent = session.Gui,
        })
        session.Overlay = HiveOverlay.new(session.Canvas, wall, { CellHeight = wall.cellHeight * pixels, OnPress = select, Cells = session.Cells })
        session.Overlay.Selected = session.Selected
    end
    session.Canvas.Position = UDim2.fromOffset(free / 2, screen.Y / 2)
end

function HiveEditor.isOpen()
    return session ~= nil
end

function HiveEditor.close()
    local old = session
    if not old then
        return
    end
    session = nil
    TaskManager:Cancel("hiveeditor")
    for _, connection in ipairs(old.Connections) do
        connection:Disconnect()
    end
    World.hold(false)
    old.Gui:Destroy()
    if old.Cells then
        old.Cells:Destroy()
    end
    if old.ShowBees then
        old.ShowBees()
    end
    if old.ShowFaces then
        old.ShowFaces()
    end
    workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
    old.Window:SetVisible(true)
end

-- Opens it. Returns false and the reason when that is not possible.
function HiveEditor.open(window)
    if session then
        return true
    end
    local wall = HiveSpace.read()
    if not wall then
        return false, "Claim a hive first"
    end
    local gui = Create("ScreenGui", {
        Name = "AtlasXHiveEditor",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        IgnoreGuiInset = true,
        DisplayOrder = ORDER,
    })
    Env.protectGui(gui)
    gui.Parent = Env.guiParent()
    Create("TextButton", { -- the sheet that keeps taps from the game
        Name = "Sheet",
        Active = true,
        AutoButtonColor = false,
        BackgroundTransparency = 1,
        Text = "",
        Size = UDim2.fromScale(1, 1),
        ZIndex = 0,
        Parent = gui,
    })
    session = {
        Window = window,
        Gui = gui,
        Wall = wall,
        Hive = Hive.owned(),
        Cells = HiveCells.new(wall),
        Refresh = refresh,
        Connections = {},
    }
    local bees = workspace:FindFirstChild("Bees")
    session.ShowBees = bees and OffScreen.hide(bees)
    window:SetVisible(false)
    window.Toggle.Button.Visible = false -- it would lie on the hive
    buildPanel(gui)
    arrange()
    refresh()
    World.hold(true)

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
    -- every frame: the game takes the camera back when the character respawns
    table.insert(session.Connections, Services.RunService.RenderStepped:Connect(function()
        local camera = workspace.CurrentCamera
        if camera.CameraType ~= Enum.CameraType.Scriptable then
            camera.CameraType = Enum.CameraType.Scriptable
        end
        if session == mine then
            camera.CFrame = mine.View
        end
    end))
    TaskManager:Loop("hiveeditor", REFRESH, function()
        if session ~= mine then
            return false
        end
        if window.Visible or not HiveSpace.read() then -- opened with its key, or the hive is gone
            HiveEditor.close()
            return false
        end
        refresh()
        return nil
    end)
    if not HiveEditor.Watched then
        HiveEditor.Watched = true
        window.Maid:Give(HiveEditor.close) -- unload: the camera goes back
    end
    return true
end

return HiveEditor
