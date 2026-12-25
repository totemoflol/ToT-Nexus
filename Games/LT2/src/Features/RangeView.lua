--[[
    Features/RangeView.lua
    Shows the Ball Opener's domain: a flat circle on the ground round the character, the size of `opener.range`, that moves with
    it (on whatever the character stands on: the ground, a truck). A see-through fill, a bright edge, three arcs turning along the
    edge and a ring running out from the middle now and then. Gifts count by their distance across the ground and at most
    Gifts.HEIGHT above or below (Game/Gifts.lua), so what is inside the circle is what is opened.

    Every targeted gift and box (inside the domain, of the kind chosen in Gifts) gets an outline and a marker above it: green = can
    be opened now, white = waiting for the game to make it openable, yellow = a box to open; a marker grows for a moment when it
    is pressed, and is faint while the item is outside the game's own reach (9 studs from the head; those go last). Everything is made on this client only and reused; at most MAX_MARKS gifts are marked.

        RangeView.setEnabled(on)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Opener = require("Features/Opener")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MAX_MARKS = 200
local REFRESH = 0.1 -- s between updates of the outlines and markers
local PULSE = 1.6 -- s for the ring that runs out from the middle
local TURN = 40 -- degrees a second the arcs turn
local HOT = 0.35 -- s a marker stays big after a press
local COLORS = {
    ready = Color3.fromRGB(80, 230, 120),
    waiting = Color3.fromRGB(235, 235, 245),
    box = Color3.fromRGB(255, 210, 70),
    fill = Color3.fromRGB(70, 150, 255),
    edge = Color3.fromRGB(120, 200, 255),
}

local RangeView = {}
local guis, follow = nil, nil
local circle = nil -- { fill, edge, pulse, arcs = {} }
local outlines, marks = {}, {}
local floorParams = RaycastParams.new()
floorParams.FilterType = Enum.RaycastFilterType.Exclude

local function ring(name, radius, inner, height, color, transparency)
    local adornment = Instance.new("CylinderHandleAdornment")
    adornment.Name = name
    adornment.Adornee = workspace.Terrain -- world space: the terrain's CFrame is the origin
    adornment.AlwaysOnTop = false
    adornment.ZIndex = 1
    adornment.Radius = radius
    adornment.Height = height
    adornment.Color3 = color
    adornment.Transparency = transparency
    if inner then
        local ok = pcall(function()
            adornment.InnerRadius = inner
        end)
        if not ok then
            adornment:Destroy()
            return nil -- an engine without rings: only the fill is drawn
        end
    end
    adornment.Parent = guis
    return adornment
end

local function make()
    guis = Instance.new("Folder")
    guis.Name = "ToTLumberRange"
    guis.Parent = Env.guiParent()
    circle = { arcs = {} }
    circle.fill = ring("Fill", 1, nil, 0.12, COLORS.fill, 0.8)
    circle.edge = ring("Edge", 1, 0.6, 0.25, COLORS.edge, 0.1)
    circle.pulse = ring("Pulse", 1, 0.5, 0.18, COLORS.edge, 0.5)
    for number = 1, 3 do
        local arc = ring("Arc" .. number, 1, 0.5, 0.3, COLORS.edge, 0.25)
        if arc then
            pcall(function()
                arc.Angle = 50
            end)
            circle.arcs[number] = arc
        end
    end
end

-- Where the circle lies: what the character stands on, straight below it.
local lastFloor = nil
local function floorBelow(root, character)
    floorParams.FilterDescendantsInstances = { character }
    local hit = workspace:Raycast(root.Position, Vector3.new(0, -14, 0), floorParams)
    if hit then
        lastFloor = hit.Position.Y
        return lastFloor
    end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local fallback = root.Position.Y - root.Size.Y / 2 - (humanoid and humanoid.HipHeight or 2)
    return lastFloor and math.min(lastFloor, fallback) or fallback -- in the air: stays below
end

local function place(adornment, center, radius, inner, angle)
    if not adornment then
        return
    end
    if adornment.Radius ~= radius then
        adornment.Radius = radius
    end
    if inner and adornment.InnerRadius ~= inner then
        adornment.InnerRadius = inner
    end
    -- a handle cylinder stands along its Z axis: turned to lie flat, then about the vertical by `angle`
    adornment.CFrame = CFrame.new(center) * CFrame.Angles(0, math.rad(angle or 0), 0) * CFrame.Angles(math.rad(90), 0, 0)
end

local function draw()
    local character = Players.LocalPlayer.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root or not circle then
        return
    end
    local range = Config.get("opener.range")
    local shown = not (Config.get("opener.everywhere") and Config.get("opener.enabled")) -- no circle while the range does not count
    if circle.shown ~= shown then
        circle.shown = shown
        for _, adornment in ipairs({ circle.fill, circle.edge or circle.fill, circle.pulse or circle.fill }) do
            adornment.Visible = shown
        end
        for _, arc in pairs(circle.arcs) do
            arc.Visible = shown
        end
    end
    local center = Vector3.new(root.Position.X, floorBelow(root, character) + 0.08, root.Position.Z)
    local now = os.clock()
    place(circle.fill, center, range)
    place(circle.edge, center, range, math.max(range - 0.3, 0))
    for number, arc in pairs(circle.arcs) do
        place(arc, center + Vector3.new(0, 0.02, 0), math.max(range - 0.45, 0.4), math.max(range - 0.9, 0), now * TURN + number * 120)
    end
    if circle.pulse then
        local phase = (now % PULSE) / PULSE
        local radius = math.max(range * phase, 0.4)
        place(circle.pulse, center + Vector3.new(0, 0.01, 0), radius, math.max(radius - 0.5, 0))
        circle.pulse.Transparency = 0.35 + 0.65 * phase
    end
end

local function outline(number)
    local box = outlines[number]
    if not box then
        box = Instance.new("SelectionBox")
        box.LineThickness = 0.05
        box.SurfaceTransparency = 0.88
        box.Parent = guis
        outlines[number] = box
    end
    return box
end

local function mark(number)
    local entry = marks[number]
    if not entry then
        local gui = Instance.new("BillboardGui")
        gui.Name = "Target"
        gui.AlwaysOnTop = true
        gui.LightInfluence = 0
        gui.Size = UDim2.fromOffset(22, 22)
        gui.Parent = guis
        local diamond = Instance.new("Frame")
        diamond.AnchorPoint = Vector2.new(0.5, 0.5)
        diamond.Position = UDim2.fromScale(0.5, 0.5)
        diamond.Size = UDim2.fromOffset(9, 9)
        diamond.Rotation = 45
        diamond.BorderSizePixel = 0
        diamond.Parent = gui
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 2)
        corner.Parent = diamond
        local stroke = Instance.new("UIStroke")
        stroke.Color = Color3.fromRGB(15, 15, 20)
        stroke.Thickness = 1.5
        stroke.Transparency = 0.2
        stroke.Parent = diamond
        entry = { gui = gui, diamond = diamond, hot = false }
        marks[number] = entry
    end
    return entry
end

local function refresh()
    Opener.preview()
    local now = os.clock()
    local count = 0
    local function show(item, color)
        if count >= MAX_MARKS then
            return
        end
        count += 1
        local box = outline(count)
        if box.Adornee ~= item.part then
            box.Adornee = item.part
        end
        box.Color3 = color
        box.SurfaceColor3 = color
        box.Visible = true
        local entry = mark(count)
        if entry.gui.Adornee ~= item.part then
            entry.gui.Adornee = item.part
            entry.gui.StudsOffsetWorldSpace = Vector3.new(0, item.part.Size.Y / 2 + 1.4, 0)
        end
        entry.diamond.BackgroundColor3 = color
        local faint = item.reach == false and 0.55 or 0
        if entry.diamond.BackgroundTransparency ~= faint then
            entry.diamond.BackgroundTransparency = faint
        end
        local hot = now - (Opener.pressedAt[item.model] or -1) < HOT
        if hot ~= entry.hot then
            entry.hot = hot
            entry.diamond.Size = hot and UDim2.fromOffset(14, 14) or UDim2.fromOffset(9, 9)
        end
        entry.gui.Enabled = true
    end
    for _, item in ipairs(Opener.inRange.boxes) do
        show(item, COLORS.box)
    end
    for _, item in ipairs(Opener.inRange.gifts) do
        show(item, item.ready and COLORS.ready or COLORS.waiting)
    end
    for rest = count + 1, #outlines do
        outlines[rest].Adornee = nil
        outlines[rest].Visible = false
    end
    for rest = count + 1, #marks do
        marks[rest].gui.Adornee = nil
        marks[rest].gui.Enabled = false
    end
end

function RangeView.setEnabled(on)
    TaskManager:Cancel("range.marks")
    if follow then
        follow:Disconnect()
        follow = nil
    end
    if guis then
        guis:Destroy()
    end
    guis, circle, lastFloor = nil, nil, nil
    table.clear(outlines)
    table.clear(marks)
    if not on then
        return
    end
    make()
    follow = RunService.RenderStepped:Connect(function()
        pcall(draw)
    end)
    TaskManager:Loop("range.marks", REFRESH, refresh)
end

return RangeView
