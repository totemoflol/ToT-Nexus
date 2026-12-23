--[[
    Games/ACO/Main.lua
    ToT Hub for AFK Clone Obby (place 122834286334543).

        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/ACO/Main.lua"))()

    The panel. Course.lua finds and walks the courses, Brain.lua decides what to run and to buy.
    Running it again replaces the old one. getgenv().ToTCloneObby.Stop() ends it.
    Settings are kept in ToTHub/clone-obby.json in the executor's folder.
]]

local context = ...
local globals = (type(getgenv) == "function" and getgenv()) or _G
local BASE = globals.ToTCloneObbyBase or "https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/ACO/"
local PLACE = 122834286334543
local FILE = "ToTHub/clone-obby.json"

local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")

if game.PlaceId ~= PLACE then
    error("This script is for AFK Clone Obby")
end
if type(globals.ToTCloneObby) == "table" then
    pcall(globals.ToTCloneObby.Stop)
end

local function fetch(name)
    if type(context) == "table" and context.status then
        context.status("Loading " .. name, 20)
    end
    local source = game:HttpGet(BASE .. name .. ".lua")
    local chunk, problem = loadstring(source, "=ToT " .. name)
    return assert(chunk, problem)()
end
local Course, Brain = fetch("Course"), fetch("Brain")

local OPTIONS = {
    { "run", "Auto Run", "Finds the way through every course and runs it, in the room that pays most" },
    { "upgrade", "Auto Upgrade", "Buys the upgrade that pays itself back soonest" },
    { "unlock", "Unlock Rooms", "Buys the next room when it is worth it (needs Auto Upgrade)" },
    { "gear", "Wear Best Gear", "Puts on the rarest piece of each kind" },
    { "chests", "Open Chests", "Pays coins for the chest you carry when it costs under 10% of what you have" },
    { "terrain", "Buy Terrain", "Also buys Change Terrain. It rebuilds the course" },
    { "claims", "Claim Rewards", "Daily and offline rewards" },
    { "afk", "Anti AFK", "Stops the kick for standing still" },
}
local settings = { run = false, upgrade = false, unlock = true, gear = true, chests = false, terrain = false, claims = true, afk = true }
pcall(function()
    if isfile(FILE) then
        for name, on in pairs(HttpService:JSONDecode(readfile(FILE))) do
            if type(settings[name]) == "boolean" and type(on) == "boolean" then
                settings[name] = on
            end
        end
    end
end)
local function save()
    pcall(function()
        if not isfolder("ToTHub") then
            makefolder("ToTHub")
        end
        writefile(FILE, HttpService:JSONEncode(settings))
    end)
end

local brain = Brain(Course, settings)
local info = brain.info

-- Panel ------------------------------------------------------------------------------------------

local YELLOW, DARK = Color3.fromRGB(255, 200, 60), Color3.fromRGB(22, 22, 26)
local CARD, LINE = Color3.fromRGB(34, 34, 40), Color3.fromRGB(58, 59, 68)
local TEXT, SOFT = Color3.fromRGB(240, 240, 244), Color3.fromRGB(165, 166, 176)
local WIDTH = 300

local function make(class, properties, children)
    local object = Instance.new(class)
    local parent = properties.Parent
    properties.Parent = nil
    for name, value in pairs(properties) do
        object[name] = value
    end
    for _, child in ipairs(children or {}) do
        child.Parent = object
    end
    object.Parent = parent
    return object
end
local function corner(radius)
    return make("UICorner", { CornerRadius = UDim.new(0, radius) })
end
local function text(properties)
    local defaults = {
        BackgroundTransparency = 1, Font = Enum.Font.GothamMedium, TextColor3 = TEXT, TextSize = 13,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
    }
    for name, value in pairs(properties) do
        defaults[name] = value
    end
    return make("TextLabel", defaults)
end

local connections = {}
local gui = make("ScreenGui", { Name = "ToTCloneObby", ResetOnSpawn = false, DisplayOrder = 100, IgnoreGuiInset = false })
local camera = workspace.CurrentCamera
local panel = make("Frame", {
    Name = "Panel", Active = true, BackgroundColor3 = DARK, BackgroundTransparency = 0.04, BorderSizePixel = 0,
    Position = UDim2.new(0, 14, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(WIDTH, 0),
    AutomaticSize = Enum.AutomaticSize.Y, Parent = gui,
}, {
    corner(12),
    make("UIStroke", { Color = LINE, Thickness = 1 }),
    make("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }),
    make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local scale = make("UIScale", { Parent = panel })
local function fit()
    scale.Scale = math.clamp((camera.ViewportSize.Y - 60) / 470, 0.55, 1)
end
fit()
table.insert(connections, camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit))

local head = make("Frame", { Name = "Head", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1, Parent = panel })
text({ Text = "ToT Hub", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = YELLOW, Size = UDim2.new(0, 70, 1, 0), Parent = head })
text({ Text = "Clone Obby", TextColor3 = SOFT, Position = UDim2.fromOffset(70, 0), Size = UDim2.new(1, -130, 1, 0), Parent = head })
local function small(name, label, right, press)
    local object = make("TextButton", {
        Name = name, BackgroundColor3 = CARD, BorderSizePixel = 0, Font = Enum.Font.GothamBold, Text = label, TextColor3 = SOFT,
        TextSize = 13, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, right, 0, 0), Size = UDim2.fromOffset(26, 24), Parent = head,
    }, { corner(7) })
    object.Activated:Connect(press)
end

local tiles = make("Frame", { Name = "Tiles", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 2, Parent = panel }, {
    make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local function tile(name, place)
    local card = make("Frame", { Name = name, BackgroundColor3 = CARD, BorderSizePixel = 0, Size = UDim2.new(1 / 3, -4, 1, 0), LayoutOrder = place, Parent = tiles }, { corner(8) })
    text({ Text = name, TextColor3 = SOFT, TextSize = 11, Position = UDim2.fromOffset(9, 5), Size = UDim2.new(1, -12, 0, 13), Parent = card })
    return text({ Name = "Value", Text = "-", Font = Enum.Font.GothamBold, TextSize = 16, Position = UDim2.fromOffset(9, 20), Size = UDim2.new(1, -12, 0, 20), Parent = card })
end
local incomeTile, earnedTile, runsTile = tile("Coins / s", 1), tile("Earned", 2), tile("Runs", 3)

local state = make("Frame", { Name = "State", BackgroundColor3 = CARD, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 58), LayoutOrder = 3, Parent = panel }, { corner(8) })
local statusLabel = text({ Name = "Status", Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(9, 6), Size = UDim2.new(1, -18, 0, 16), Parent = state })
local goalLabel = text({ Name = "Goal", TextColor3 = SOFT, TextSize = 12, Position = UDim2.fromOffset(9, 23), Size = UDim2.new(1, -18, 0, 14), Parent = state })
local lastLabel = text({ Name = "Last", TextColor3 = SOFT, TextSize = 12, Position = UDim2.fromOffset(9, 39), Size = UDim2.new(1, -18, 0, 14), Parent = state })

local list = make("Frame", { Name = "Options", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4, Parent = panel }, {
    make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
})
local hint = text({
    Name = "Hint", Text = "Tap a name to read what it does", TextColor3 = SOFT, TextSize = 11, TextWrapped = true, TextTruncate = Enum.TextTruncate.None,
    TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 5, Parent = panel,
})
local switches = {}
local function paint(name)
    local parts, on = switches[name], settings[name]
    parts.track.BackgroundColor3 = on and YELLOW or LINE
    parts.knob.Position = on and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0)
    parts.knob.BackgroundColor3 = on and DARK or SOFT
end
for place, option in ipairs(OPTIONS) do
    local name, label, about = option[1], option[2], option[3]
    local row = make("TextButton", {
        Name = name, AutoButtonColor = false, BackgroundColor3 = CARD, BorderSizePixel = 0, Text = "", Size = UDim2.new(1, 0, 0, 30), LayoutOrder = place, Parent = list,
    }, { corner(8) })
    text({ Text = label, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -60, 1, 0), Parent = row })
    local track = make("Frame", { Name = "Track", BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(36, 20), Parent = row }, { corner(10) })
    local knob = make("Frame", { Name = "Knob", BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(16, 16), Parent = track }, { corner(8) })
    switches[name] = { track = track, knob = knob }
    row.Activated:Connect(function(input)
        hint.Text = about
        -- the left part only explains, the right part switches
        if input and input.Position.X > 0 and input.Position.X < row.AbsolutePosition.X + row.AbsoluteSize.X * 0.55 and input.UserInputType ~= Enum.UserInputType.Gamepad1 then
            return
        end
        settings[name] = not settings[name]
        paint(name)
        save()
    end)
    paint(name)
end

local bubble = make("TextButton", {
    Name = "Bubble", Visible = false, BackgroundColor3 = YELLOW, BorderSizePixel = 0, Font = Enum.Font.GothamBlack, Text = "ToT", TextColor3 = DARK, TextSize = 15,
    Position = UDim2.new(0, 14, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Size = UDim2.fromOffset(46, 46), Parent = gui,
}, { corner(23) })
local function show(open)
    panel.Visible, bubble.Visible = open, not open
end

-- dragging: the panel by its empty parts, the bubble by itself (a short tap opens the panel)
local function drag(object)
    local held, from, placed, moved
    object.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
            held, from, placed, moved = input, input.Position, object.Position, false
        end
    end)
    table.insert(connections, UserInputService.InputChanged:Connect(function(input)
        if held and (input == held or (held.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)) then
            local by = input.Position - from
            moved = moved or by.Magnitude > 6
            if moved then
                object.Position = placed + UDim2.fromOffset(by.X, by.Y)
            end
        end
    end))
    table.insert(connections, UserInputService.InputEnded:Connect(function(input)
        if input == held then
            held = nil
        end
    end))
    return function()
        return moved
    end
end
drag(panel)
local bubbleMoved = drag(bubble)
bubble.Activated:Connect(function()
    if not bubbleMoved() then
        show(true)
    end
end)

local handle = { settings = settings, brain = brain, Course = Course }
local open = true
function handle.Stop()
    open = false
    brain.stop()
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    gui:Destroy()
    if globals.ToTCloneObby == handle then
        globals.ToTCloneObby = nil
    end
end
function handle.Set(name, on)
    settings[name] = on
    paint(name)
    save()
end
small("Close", "X", 0, handle.Stop)
small("Hide", "-", -32, function()
    show(false)
end)

local function short(value)
    local ok, result = pcall(brain.format, math.floor(value))
    return ok and tostring(result) or tostring(math.floor(value))
end
task.spawn(function()
    while open do
        if panel.Visible then
            incomeTile.Text = short(info.perSecond)
            earnedTile.Text = short(info.earned)
            runsTile.Text = info.runs .. (info.lap and (" (%.0fs)"):format(info.lap) or "")
            statusLabel.Text = info.status
            local goal = info.goal
            if goal and settings.upgrade then
                local missing = goal.price - brain.coins()
                goalLabel.Text = ("Next: %s, %s for %s"):format(goal.name, brain.title(goal.room), short(goal.price))
                if missing > 0 and info.perSecond > 0 then
                    local seconds = missing / info.perSecond
                    goalLabel.Text ..= seconds < 90 and (" (%d s)"):format(seconds) or (" (%d min)"):format(seconds / 60)
                end
            else
                goalLabel.Text = "Next: -"
            end
            lastLabel.Text = "Last: " .. (info.last or "-")
        end
        task.wait(0.25)
    end
end)

globals.ToTCloneObby = handle
gui.Parent = type(gethui) == "function" and gethui() or game:GetService("CoreGui")
return handle
