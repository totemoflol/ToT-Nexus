--[[
    Route Recorder (Atlas X helper, run it with the loadstring from the repo).

    Records a route you walk and jump BY HAND, piece by piece, then closes it into
    a route and exports it.

      REC / PAUSE   starts a new piece / ends the current one (pause, reposition,
                    retry a jump, then REC again)
      UNDO PIECE    throws away the last piece (a retake)
      CLOSE ROUTE   joins the pieces into one route and shows its statistics
      COPY LUA      copies the route as a `Game/RecordedRoutes.lua` entry (steps with
                    take-off / landing positions) to the clipboard and saves it
      COPY JSON     copies every sample and event (for analysis) and saves it
      NEW ROUTE     forgets everything

    Files are written to the executor workspace folder "AtlasX_Recordings".
    The recorder also keeps you from being kicked for idling (VirtualUser nudge).

    API: getgenv().AXRecorder  (.exportLua(), .exportJson(), .stop(), .pieces)

    Distances are in studs, so a route can be judged without regard to anyone's
    walk speed; walk speed and jump power are stored with the route.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local env = (getgenv and getgenv()) or _G
if env.AXRecorder and env.AXRecorder.stop then
    pcall(env.AXRecorder.stop)
end

local player = Players.LocalPlayer
local FOLDER = "AtlasX_Recordings"
local SAMPLE_INTERVAL = 0.1 -- seconds between samples
local MIN_MOVE = 0.6 -- studs: samples closer than this are skipped (a sample is still kept every second)
local SIMPLIFY = 1.2 -- studs: Douglas-Peucker tolerance when the route is closed
local GAP_WARNING = 8 -- studs between two pieces that is reported
local DUPLICATE_STEP = 0.6 -- studs: a step this close to the one before is dropped

local R = {
    pieces = {}, -- { samples = {...}, events = {...}, t0 = number }
    current = nil,
    recording = false,
    closed = nil, -- { steps, stats } after CLOSE ROUTE
    conns = {},
    routeName = "My route",
    stats = { walkSpeed = 0, jumpPower = 0, gravity = 0 },
}
env.AXRecorder = R

-- Helpers ------------------------------------------------------------------------
local function round(v, places)
    local m = 10 ^ (places or 1)
    return math.floor(v * m + 0.5) / m
end

local function root()
    local character = player.Character
    return character and character:FindFirstChild("HumanoidRootPart"), character and character:FindFirstChildOfClass("Humanoid")
end

local function notify(text)
    R.message = text
    if R.status then
        R.status.Text = text
    end
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function refreshFilter()
    local list = {}
    for _, p in ipairs(Players:GetPlayers()) do
        if p.Character then
            list[#list + 1] = p.Character
        end
    end
    for _, name in ipairs({ "Particles", "Collectibles", "GhostPlayerParts", "Gadgets" }) do
        local folder = workspace:FindFirstChild(name)
        if folder then
            list[#list + 1] = folder
        end
    end
    rayParams.FilterDescendantsInstances = list
end
refreshFilter()

local function stateName(state)
    return (tostring(state):gsub("Enum.HumanoidStateType.", ""))
end

local function addEvent(kind, detail, position)
    if not R.current then
        return
    end
    R.current.events[#R.current.events + 1] = {
        t = round(os.clock() - R.current.t0, 2),
        k = kind,
        d = detail,
        x = position and round(position.X), y = position and round(position.Y), z = position and round(position.Z),
    }
end

-- Recording ----------------------------------------------------------------------
local lastPosition, lastSampleTime = nil, 0
local accumulator, filterTime = 0, 0

function R.startPiece()
    if R.recording then
        return
    end
    local rootPart, humanoid = root()
    if humanoid then
        R.stats.walkSpeed = round(humanoid.WalkSpeed, 1)
        R.stats.jumpPower = humanoid.UseJumpPower and humanoid.JumpPower or round(math.sqrt(2 * workspace.Gravity * humanoid.JumpHeight), 1)
        R.stats.gravity = workspace.Gravity
    end
    R.closed = nil
    R.current = { samples = {}, events = {}, t0 = os.clock() }
    R.pieces[#R.pieces + 1] = R.current
    R.recording = true
    lastPosition, lastSampleTime = nil, 0
    if rootPart then
        addEvent("start", "", rootPart.Position)
    end
end

function R.pausePiece()
    if not R.recording then
        return
    end
    R.recording = false
    local rootPart = root()
    if rootPart then
        addEvent("end", "", rootPart.Position)
    end
    if R.current and #R.current.samples < 3 then
        table.remove(R.pieces) -- an empty piece is not kept
    end
    R.current = nil
end

local function hookCharacter(character)
    local humanoid = character:WaitForChild("Humanoid", 10)
    if not humanoid then
        return
    end
    R.conns[#R.conns + 1] = humanoid.StateChanged:Connect(function(old, new)
        if not R.recording then
            return
        end
        local s = stateName(new)
        if s == "Jumping" or s == "Freefall" or s == "Landed" or s == "Climbing" or s == "Swimming" or s == "Seated" or s == "Dead" then
            local rootPart = character:FindFirstChild("HumanoidRootPart")
            addEvent("state", stateName(old) .. ">" .. s, rootPart and rootPart.Position)
        end
    end)
end
if player.Character then
    task.spawn(hookCharacter, player.Character)
end
R.conns[#R.conns + 1] = player.CharacterAdded:Connect(function(character)
    refreshFilter()
    task.spawn(hookCharacter, character)
end)

R.conns[#R.conns + 1] = UIS.JumpRequest:Connect(function()
    if R.recording then
        local rootPart = root()
        addEvent("jumpkey", "", rootPart and rootPart.Position)
    end
end)

R.conns[#R.conns + 1] = UIS.InputBegan:Connect(function(input)
    if R.recording and input.KeyCode == Enum.KeyCode.E then
        local rootPart = root()
        if rootPart then
            local names = {}
            local toys = workspace:FindFirstChild("Toys")
            if toys then
                for _, toy in ipairs(toys:GetChildren()) do
                    local platform = toy:FindFirstChild("Platform")
                    if platform and platform:IsA("BasePart") and (platform.Position - rootPart.Position).Magnitude < 16 then
                        names[#names + 1] = toy.Name
                    end
                end
            end
            addEvent("E", table.concat(names, ","), rootPart.Position)
        end
    end
end)

R.conns[#R.conns + 1] = RunService.Heartbeat:Connect(function(dt)
    accumulator += dt
    if accumulator < SAMPLE_INTERVAL then
        return
    end
    accumulator = 0
    if not R.recording or not R.current then
        return
    end
    local rootPart, humanoid = root()
    if not rootPart or not humanoid then
        return
    end
    if os.clock() - filterTime > 5 then
        refreshFilter()
        filterTime = os.clock()
    end
    local position = rootPart.Position
    local moved = (not lastPosition) or (position - lastPosition).Magnitude > MIN_MOVE
    if moved or os.clock() - lastSampleTime > 1 then
        local hit = workspace:Raycast(position, Vector3.new(0, -9, 0), rayParams)
        local floor = hit and hit.Instance:GetFullName():gsub("^Workspace%.", ""):sub(1, 56) or "-"
        R.current.samples[#R.current.samples + 1] = {
            round(os.clock() - R.current.t0, 2), round(position.X), round(position.Y), round(position.Z),
            stateName(humanoid:GetState()), round(rootPart.AssemblyLinearVelocity.Magnitude), floor,
            hit and round(hit.Normal.Y, 2) or 0, player.Character:FindFirstChild("Glider") and 1 or 0,
        }
        lastPosition, lastSampleTime = position, os.clock()
    end
end)

-- Anti idle: Roblox disconnects after 20 minutes without input, scripted movement does not count.
do
    local ok, virtualUser = pcall(function() return game:GetService("VirtualUser") end)
    if ok then
        local function nudge()
            pcall(function()
                virtualUser:CaptureController()
                virtualUser:ClickButton2(Vector2.new())
            end)
        end
        R.conns[#R.conns + 1] = player.Idled:Connect(nudge)
        task.spawn(function()
            while R.alive ~= false do
                task.wait(240)
                if R.alive == false then
                    break
                end
                nudge()
            end
        end)
    end
end
R.alive = true

-- Closing a route -----------------------------------------------------------------
local function dist2(a, b)
    return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

local function douglasPeucker(points, tolerance)
    local n = #points
    if n < 3 then
        return points
    end
    local keep = { [1] = true, [n] = true }
    local function recurse(a, b)
        local ax, ay, az = points[a][1], points[a][2], points[a][3]
        local dx, dy, dz = points[b][1] - ax, points[b][2] - ay, points[b][3] - az
        local len2 = dx * dx + dy * dy + dz * dz
        local maxDistance, index = 0, nil
        for i = a + 1, b - 1 do
            local px, py, pz = points[i][1] - ax, points[i][2] - ay, points[i][3] - az
            local t = len2 > 0 and math.clamp((px * dx + py * dy + pz * dz) / len2, 0, 1) or 0
            local ex, ey, ez = px - dx * t, py - dy * t, pz - dz * t
            local d = math.sqrt(ex * ex + ey * ey + ez * ez)
            if d > maxDistance then
                maxDistance, index = d, i
            end
        end
        if index and maxDistance > tolerance then
            keep[index] = true
            recurse(a, index)
            recurse(index, b)
        end
    end
    recurse(1, n)
    local result = {}
    for i = 1, n do
        if keep[i] then
            result[#result + 1] = points[i]
        end
    end
    return result
end

-- One piece -> steps: walking runs (simplified) and jumps { take-off, landing }.
local function pieceSteps(piece)
    -- flight intervals: a jump key / Jumping state until the next Landed
    local flights = {}
    local events = piece.events
    local i = 1
    while i <= #events do
        local e = events[i]
        local isTakeoff = (e.k == "state" and e.d:find(">Jumping", 1, true)) or e.k == "jumpkey"
        if isTakeoff and e.x then
            local takeoff = e
            -- the last take-off position before landing: prefer the Jumping state's position
            local j = i + 1
            local landing
            while j <= #events do
                local f = events[j]
                if f.k == "state" and f.d:find(">Landed", 1, true) and f.x then
                    landing = f
                    break
                elseif f.k == "state" and (f.d:find(">Climbing", 1, true) or f.d:find(">Swimming", 1, true) or f.d:find(">Dead", 1, true)) then
                    break
                end
                j += 1
            end
            if landing and landing.t - takeoff.t < 3 then
                -- merge jump events that belong to the same flight (jumpkey + Jumping state)
                flights[#flights + 1] = { t0 = takeoff.t, t1 = landing.t, from = { takeoff.x, takeoff.y, takeoff.z }, to = { landing.x, landing.y, landing.z } }
                i = j
            end
        end
        i += 1
    end

    local steps = {}
    local run = {}
    local function flush()
        for _, point in ipairs(douglasPeucker(run, SIMPLIFY)) do
            steps[#steps + 1] = { point[1], point[2], point[3] }
        end
        run = {}
    end
    local flightIndex = 1
    local inFlightUntil = -1
    for _, s in ipairs(piece.samples) do
        local t = s[1]
        -- a jump starts before the first sample that is not older than it: a step at the take-off,
        -- then the walk goes on from the landing; samples in the air are dropped
        while flights[flightIndex] and flights[flightIndex].t0 <= t do
            local flight = flights[flightIndex]
            flush()
            steps[#steps + 1] = { flight.from[1], flight.from[2], flight.from[3], jump = true, landing = { flight.to[1], flight.to[2], flight.to[3] } }
            run = { { flight.to[1], flight.to[2], flight.to[3] } }
            inFlightUntil = flight.t1
            flightIndex += 1
        end
        if t > inFlightUntil then
            run[#run + 1] = { s[2], s[3], s[4] }
        end
    end
    flush()
    return steps, #flights
end

function R.closeRoute()
    if R.recording then
        R.pausePiece()
    end
    if #R.pieces == 0 then
        notify("nothing recorded yet")
        return nil
    end
    local steps, jumps, gaps = {}, 0, {}
    local length, seconds = 0, 0
    for index, piece in ipairs(R.pieces) do
        local pieceStepList, pieceJumps = pieceSteps(piece)
        jumps += pieceJumps
        local last = piece.samples[#piece.samples]
        seconds += last and last[1] or 0
        if #steps > 0 and #pieceStepList > 0 then
            local gap = dist2(steps[#steps].landing or steps[#steps], pieceStepList[1])
            if gap > GAP_WARNING then
                gaps[#gaps + 1] = string.format("piece %d starts %.0f studs from where piece %d ended", index, gap, index - 1)
            end
        end
        for _, step in ipairs(pieceStepList) do
            -- a step on top of the one before (standing still, a pause between pieces) adds nothing
            local previous = steps[#steps]
            local previousAt = previous and (previous.landing or previous)
            if step.jump or not previousAt or dist2(previousAt, step) > DUPLICATE_STEP then
                steps[#steps + 1] = step
            end
        end
    end
    for index = 2, #steps do
        length += dist2(steps[index - 1], steps[index]) -- a jump step is followed by its landing
    end
    local horizontal = 0
    for index = 2, #steps do
        local a, b = steps[index - 1], steps[index]
        horizontal += math.sqrt((a[1] - b[1]) ^ 2 + (a[3] - b[3]) ^ 2)
    end
    R.closed = {
        steps = steps,
        stats = {
            pieces = #R.pieces, steps = #steps, jumps = jumps, studs = round(length), horizontal = round(horizontal),
            seconds = round(seconds, 1), gaps = gaps,
        },
    }
    notify(string.format("route closed: %d steps, %d jumps, %.0f studs", #steps, jumps, length))
    return R.closed
end

-- Export ----------------------------------------------------------------------------
local function fileStamp()
    return os.date("%Y%m%d-%H%M%S")
end

local function safeName()
    return (R.routeName:gsub("[^%w%-_ ]", ""):gsub("%s+", "_"))
end

function R.exportLua()
    local closed = R.closed or R.closeRoute()
    if not closed then
        return nil
    end
    local lines = {}
    local stats = closed.stats
    lines[#lines + 1] = ("-- Route \"%s\", recorded %s by hand with Route Recorder."):format(R.routeName, os.date("%Y-%m-%d %H:%M"))
    lines[#lines + 1] = ("-- %d piece(s), %d steps, %d jumps, %.0f studs (%.0f horizontal), %.0f s. Walk speed %.1f, jump power %.1f, gravity %.1f.")
        :format(stats.pieces, stats.steps, stats.jumps, stats.studs, stats.horizontal, stats.seconds, R.stats.walkSpeed, R.stats.jumpPower, R.stats.gravity)
    for _, gap in ipairs(stats.gaps) do
        lines[#lines + 1] = "-- WARNING: " .. gap
    end
    lines[#lines + 1] = "-- Paste into Misc/BSS/AtlasX/src/Game/RecordedRoutes.lua, inside RecordedRoutes.list."
    lines[#lines + 1] = "{"
    lines[#lines + 1] = ("    name = %q,"):format(R.routeName)
    lines[#lines + 1] = "    minBees = 0, -- set the bees the route needs (a bee gate on the way)"
    lines[#lines + 1] = "    steps = {"
    for _, step in ipairs(closed.steps) do
        if step.jump then
            lines[#lines + 1] = ("        step(%.1f, %.1f, %.1f, { %.1f, %.1f, %.1f }),"):format(step[1], step[2], step[3], step.landing[1], step.landing[2], step.landing[3])
        else
            lines[#lines + 1] = ("        step(%.1f, %.1f, %.1f),"):format(step[1], step[2], step[3])
        end
    end
    lines[#lines + 1] = "    },"
    lines[#lines + 1] = "},"
    return table.concat(lines, "\n")
end

function R.exportJson()
    local pieces = {}
    for _, piece in ipairs(R.pieces) do
        pieces[#pieces + 1] = { samples = piece.samples, events = piece.events }
    end
    local closed = R.closed
    return HttpService:JSONEncode({
        name = R.routeName, recorded = os.date("%Y-%m-%d %H:%M:%S"), stats = R.stats,
        summary = closed and closed.stats or nil, pieces = pieces,
    })
end

local function save(fileName, text)
    local saved = false
    pcall(function()
        if makefolder and isfolder and not isfolder(FOLDER) then
            makefolder(FOLDER)
        end
        if writefile then
            writefile(FOLDER .. "/" .. fileName, text)
            saved = true
        end
    end)
    return saved
end

local function copy(text)
    local copier = setclipboard or toclipboard or (Clipboard and Clipboard.set)
    if copier then
        local ok = pcall(copier, text)
        return ok
    end
    return false
end

function R.copyLua()
    local text = R.exportLua()
    if not text then
        return
    end
    local file = safeName() .. "-" .. fileStamp() .. ".lua"
    local saved = save(file, text)
    local copied = copy(text)
    print(text)
    notify(("Lua %s%s"):format(copied and "copied" or "NOT copied (no clipboard)", saved and (", saved " .. FOLDER .. "/" .. file) or ", not saved"))
end

function R.copyJson()
    if not R.closed then
        R.closeRoute()
    end
    local text = R.exportJson()
    local file = safeName() .. "-" .. fileStamp() .. ".json"
    local saved = save(file, text)
    local copied = copy(text)
    notify(("JSON %s%s (%d KB)"):format(copied and "copied" or "NOT copied", saved and (", saved " .. FOLDER .. "/" .. file) or ", not saved", #text // 1024))
end

function R.undoPiece()
    if R.recording then
        R.pausePiece()
    end
    if #R.pieces > 0 then
        table.remove(R.pieces)
        R.closed = nil
        notify("last piece removed")
    else
        notify("no piece to remove")
    end
end

function R.newRoute()
    if R.recording then
        R.pausePiece()
    end
    R.pieces = {}
    R.closed = nil
    notify("cleared; press REC to start")
end

-- Window ----------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "AXRouteRecorder"
gui.ResetOnSpawn = false
gui.DisplayOrder = 999
gui.IgnoreGuiInset = true
local parented = false
pcall(function()
    if gethui then
        gui.Parent = gethui()
        parented = true
    end
end)
if not parented then
    pcall(function()
        gui.Parent = game:GetService("CoreGui")
        parented = true
    end)
end
if not parented then
    gui.Parent = player:WaitForChild("PlayerGui")
end

local frame = Instance.new("Frame")
frame.Size = UDim2.fromOffset(268, 214)
frame.Position = UDim2.new(0, 10, 0, 60)
frame.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
frame.BackgroundTransparency = 0.08
frame.BorderSizePixel = 0
frame.Active = true
frame.Parent = gui
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 8)
local stroke = Instance.new("UIStroke", frame)
stroke.Color = Color3.fromRGB(70, 90, 160)
stroke.Thickness = 1

local title = Instance.new("TextLabel")
title.Size = UDim2.new(1, -34, 0, 24)
title.Position = UDim2.fromOffset(8, 2)
title.BackgroundTransparency = 1
title.TextColor3 = Color3.fromRGB(235, 238, 255)
title.Font = Enum.Font.GothamBold
title.TextSize = 13
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "Route Recorder"
title.Parent = frame

local minimize = Instance.new("TextButton")
minimize.Size = UDim2.fromOffset(24, 20)
minimize.Position = UDim2.new(1, -30, 0, 4)
minimize.BackgroundColor3 = Color3.fromRGB(40, 44, 60)
minimize.TextColor3 = Color3.new(1, 1, 1)
minimize.Font = Enum.Font.GothamBold
minimize.TextSize = 14
minimize.Text = "-"
minimize.Parent = frame
Instance.new("UICorner", minimize).CornerRadius = UDim.new(0, 5)

local body = Instance.new("Frame")
body.Size = UDim2.new(1, 0, 1, -28)
body.Position = UDim2.fromOffset(0, 28)
body.BackgroundTransparency = 1
body.Parent = frame

local function button(text, x, y, width, color)
    local b = Instance.new("TextButton")
    b.Size = UDim2.fromOffset(width, 28)
    b.Position = UDim2.fromOffset(x, y)
    b.BackgroundColor3 = color or Color3.fromRGB(44, 52, 84)
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamSemibold
    b.TextSize = 12
    b.Text = text
    b.AutoButtonColor = true
    b.Parent = body
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    return b
end

local nameBox = Instance.new("TextBox")
nameBox.Size = UDim2.fromOffset(252, 24)
nameBox.Position = UDim2.fromOffset(8, 0)
nameBox.BackgroundColor3 = Color3.fromRGB(32, 36, 52)
nameBox.TextColor3 = Color3.new(1, 1, 1)
nameBox.PlaceholderText = "route name"
nameBox.Text = R.routeName
nameBox.Font = Enum.Font.Gotham
nameBox.TextSize = 12
nameBox.ClearTextOnFocus = false
nameBox.Parent = body
Instance.new("UICorner", nameBox).CornerRadius = UDim.new(0, 6)
nameBox.FocusLost:Connect(function()
    if nameBox.Text ~= "" then
        R.routeName = nameBox.Text
    end
end)

local recButton = button("REC", 8, 30, 122, Color3.fromRGB(150, 38, 38))
local undoButton = button("UNDO PIECE", 138, 30, 122)
local closeButton = button("CLOSE ROUTE", 8, 62, 122, Color3.fromRGB(40, 110, 70))
local newButton = button("NEW ROUTE", 138, 62, 122)
local luaButton = button("COPY LUA", 8, 94, 122)
local jsonButton = button("COPY JSON", 138, 94, 122)

local status = Instance.new("TextLabel")
status.Size = UDim2.fromOffset(252, 44)
status.Position = UDim2.fromOffset(8, 128)
status.BackgroundTransparency = 1
status.TextColor3 = Color3.fromRGB(190, 200, 235)
status.Font = Enum.Font.Gotham
status.TextSize = 11
status.TextWrapped = true
status.TextXAlignment = Enum.TextXAlignment.Left
status.TextYAlignment = Enum.TextYAlignment.Top
status.Text = "press REC, walk and jump, PAUSE (REC again) to retake a part"
status.Parent = body
R.status = status

recButton.MouseButton1Click:Connect(function()
    if R.recording then
        R.pausePiece()
        notify(("paused: %d piece(s)"):format(#R.pieces))
    else
        R.startPiece()
        notify("recording piece " .. #R.pieces)
    end
end)
undoButton.MouseButton1Click:Connect(R.undoPiece)
closeButton.MouseButton1Click:Connect(function()
    local closed = R.closeRoute()
    if closed then
        local s = closed.stats
        local extra = #s.gaps > 0 and (" | " .. s.gaps[1]) or ""
        notify(("closed: %d pieces, %d steps, %d jumps, %.0f studs%s"):format(s.pieces, s.steps, s.jumps, s.studs, extra))
    end
end)
newButton.MouseButton1Click:Connect(R.newRoute)
luaButton.MouseButton1Click:Connect(R.copyLua)
jsonButton.MouseButton1Click:Connect(R.copyJson)

local minimized = false
minimize.MouseButton1Click:Connect(function()
    minimized = not minimized
    body.Visible = not minimized
    frame.Size = minimized and UDim2.fromOffset(268, 28) or UDim2.fromOffset(268, 214)
    minimize.Text = minimized and "+" or "-"
end)

-- drag by the title
do
    local dragging, dragStart, startPosition
    title.Active = true
    title.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging, dragStart, startPosition = true, input.Position, frame.Position
        end
    end)
    UIS.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - dragStart
            frame.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X, startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
        end
    end)
    UIS.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end)
end

-- live status
task.spawn(function()
    while R.alive do
        local samples, jumps, studs = 0, 0, 0
        for _, piece in ipairs(R.pieces) do
            samples += #piece.samples
            for _, e in ipairs(piece.events) do
                if e.k == "state" and e.d:find(">Jumping", 1, true) then
                    jumps += 1
                end
            end
            for index = 2, #piece.samples do
                local a, b = piece.samples[index - 1], piece.samples[index]
                studs += math.sqrt((a[2] - b[2]) ^ 2 + (a[4] - b[4]) ^ 2)
            end
        end
        recButton.Text = R.recording and "PAUSE" or "REC"
        recButton.BackgroundColor3 = R.recording and Color3.fromRGB(190, 120, 30) or Color3.fromRGB(150, 38, 38)
        title.Text = ("Route Recorder  %s  %d pc  %d jumps  %.0f studs"):format(R.recording and "[REC]" or "[paused]", #R.pieces, jumps, studs)
        task.wait(0.5)
    end
end)

function R.stop()
    R.alive = false
    R.recording = false
    for _, c in ipairs(R.conns) do
        pcall(function() c:Disconnect() end)
    end
    pcall(function() gui:Destroy() end)
end

print("[Route Recorder] ready: press REC, walk and jump, PAUSE to retake, CLOSE ROUTE, then COPY LUA (files in " .. FOLDER .. ")")
return R
