--[[
    Games/RB/Fly.lua
    RAGDOLL BEASTS: a small panel with what works there instead of a normal fly script.

        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/RB/Fly.lua"))()

    The server moves every body. A client only sends five inputs (move, look, left hand, right hand, jump;
    InputMain.sendSnapshot), so changing the body's place on the client does nothing. Measured in the tutorial:
    no jump in mid-air, a move larger than 1 is cut to 1.
        Fly Camera   the view flies, the body stays where it is. The game's own stick or WASD moves it, its
                     jump button is up, a hand button is down.
        High Jump    hold jump: both hands swing down and up every 0.3 s, which throws the body up to about
                     8 studs (a plain jump: under 3). It is a bounce and differs from jump to jump.

    Works in any mode while everyone else in the server is your Roblox friend (or you are alone);
    it switches itself off when a stranger is there, so it is never used against strangers.
    Running it again replaces the old panel.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local globals = (type(getgenv) == "function" and getgenv()) or _G
if type(globals.ToTRagdoll) == "table" then
    globals.ToTRagdoll.Stop()
end

local CAMERA_STEP = "ToTRagdollCamera"
local AFTER_GAME = Enum.RenderPriority.Camera.Value + 5 -- the game places its camera at Camera + 1
local SWING = 0.3 -- s, one swing of the arms down and up
local SPEEDS = { 20, 40, 80, 160 } -- studs per second

local function notify(text)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", { Title = "ToT Hub", Text = text, Duration = 6 })
    end)
end

local gameGlobals = type(getrenv) == "function" and getrenv()._G or _G
local classes = type(gameGlobals) == "table" and gameGlobals.classes
local input = type(classes) == "table" and classes.InputMain
if type(input) ~= "table" or type(input.GetInputState) ~= "function" then
    notify("This only runs in RAGDOLL BEASTS, once the game has loaded")
    return
end

local me = Players.LocalPlayer
local friends = {} -- UserId -> true / false
local function onlyFriends()
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= me then
            local id = player.UserId
            if friends[id] == nil then
                local ok, friend = pcall(me.IsFriendsWith, me, id)
                if not ok then
                    return false -- unknown counts as a stranger; asked again next time
                end
                friends[id] = friend == true
            end
            if not friends[id] then
                return false
            end
        end
    end
    return true
end

local real = input.GetInputState
local flying, jumping, speed = false, false, 2
local eye = nil -- where the fly camera is
local connections = {}
local paint -- defined with the panel

-- What the game sends to the server, 60 times a second.
local function replaced()
    local state = real()
    if flying then
        state.MoveDirection = Vector2.zero
        state.UsingLeft, state.UsingRight, state.Jumping = false, false, false
    elseif jumping and state.Jumping then
        local down = os.clock() % SWING < SWING / 2
        state.UsingLeft, state.UsingRight, state.Jumping = true, true, down
        state.LookDirection = Vector2.new(down and -1 or 0, state.LookDirection.Y)
    end
    return state
end

local function moveCamera(dt)
    local state = real()
    local camera = workspace.CurrentCamera
    eye = eye or camera.CFrame.Position
    local turn = CFrame.fromOrientation(state.LookDirection.X, state.LookDirection.Y, 0)
    local up = (state.Jumping and 1 or 0) - ((state.UsingLeft or state.UsingRight) and 1 or 0)
    local wanted = turn:VectorToWorldSpace(Vector3.new(state.MoveDirection.X, 0, -state.MoveDirection.Y)) + Vector3.new(0, up, 0)
    eye += wanted * SPEEDS[speed] * math.min(dt, 0.1)
    camera.CFrame = CFrame.new(eye) * turn
end

local function setFlying(on)
    if on == flying then
        return
    end
    flying, eye = on, nil
    if on then
        RunService:BindToRenderStep(CAMERA_STEP, AFTER_GAME, moveCamera)
    else
        RunService:UnbindFromRenderStep(CAMERA_STEP) -- the game places the camera again in the next frame
    end
end

local function switch(what, on)
    if on and not onlyFriends() then
        notify("Only while everyone else here is your friend")
        on = false
    end
    if what == "fly" then
        setFlying(on)
        jumping = jumping and not on
    else
        jumping = on
        if on then
            setFlying(false)
        end
    end
    paint()
end

-- Panel ------------------------------------------------------------------------------------------

local function make(class, properties)
    local object = Instance.new(class)
    local parent = properties.Parent
    properties.Parent = nil
    for name, value in pairs(properties) do
        object[name] = value
    end
    object.Parent = parent
    return object
end
local function round(object, radius)
    make("UICorner", { CornerRadius = UDim.new(0, radius), Parent = object })
    return object
end

local YELLOW, GREY = Color3.fromRGB(255, 200, 60), Color3.fromRGB(52, 53, 60)
local gui = make("ScreenGui", { Name = "ToTRagdoll", ResetOnSpawn = false, DisplayOrder = 100, IgnoreGuiInset = true })
local panel = round(make("Frame", {
    Name = "Panel",
    Active = true,
    BackgroundColor3 = Color3.fromRGB(24, 24, 28),
    BackgroundTransparency = 0.08,
    BorderSizePixel = 0,
    AnchorPoint = Vector2.new(0.5, 0),
    Position = UDim2.new(0.5, 0, 0, 12),
    Size = UDim2.fromOffset(236, 150),
    Parent = gui,
}), 12)

local function label(text, place, size, properties)
    return make("TextLabel", {
        Name = "Label",
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        Text = text,
        TextColor3 = Color3.new(1, 1, 1),
        TextSize = properties and properties.TextSize or 13,
        TextWrapped = true,
        TextXAlignment = properties and properties.TextXAlignment or Enum.TextXAlignment.Left,
        Position = place,
        Size = size,
        Parent = panel,
    })
end
local function button(name, text, place, size, onPress)
    local object = round(make("TextButton", {
        Name = name,
        AutoButtonColor = true,
        BackgroundColor3 = GREY,
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        Text = text,
        TextColor3 = Color3.new(1, 1, 1),
        TextSize = 13,
        Position = place,
        Size = size,
        Parent = panel,
    }), 8)
    object.Activated:Connect(onPress)
    return object
end

label("ToT Hub - Ragdoll Beasts", UDim2.fromOffset(12, 6), UDim2.new(1, -56, 0, 24))
local flyButton = button("Fly", "Fly Camera", UDim2.fromOffset(12, 36), UDim2.fromOffset(102, 36), function()
    switch("fly", not flying)
end)
local jumpButton = button("Jump", "High Jump", UDim2.fromOffset(122, 36), UDim2.fromOffset(102, 36), function()
    switch("jump", not jumping)
end)
button("Slower", "-", UDim2.fromOffset(12, 80), UDim2.fromOffset(36, 28), function()
    speed = math.max(speed - 1, 1)
    paint()
end)
button("Faster", "+", UDim2.fromOffset(188, 80), UDim2.fromOffset(36, 28), function()
    speed = math.min(speed + 1, #SPEEDS)
    paint()
end)
local speedLabel = label("", UDim2.fromOffset(52, 80), UDim2.fromOffset(132, 28), { TextXAlignment = Enum.TextXAlignment.Center })
local hint = label("", UDim2.fromOffset(12, 112), UDim2.new(1, -24, 0, 32), { TextSize = 11 })

paint = function()
    for object, on in pairs({ [flyButton] = flying, [jumpButton] = jumping }) do
        object.BackgroundColor3 = on and YELLOW or GREY
        object.TextColor3 = on and Color3.fromRGB(30, 24, 0) or Color3.new(1, 1, 1)
    end
    speedLabel.Text = ("Camera speed %d"):format(SPEEDS[speed])
    hint.Text = flying and "Stick: fly. Jump: up. Hand button: down. Your body stays where it is"
        or jumping and "Hold jump. It bounces you up to about 8 studs"
        or "Any mode, while only you and friends are here"
end

-- dragging
local dragged, from, placed = nil, nil, nil
table.insert(connections, panel.InputBegan:Connect(function(object)
    if object.UserInputType == Enum.UserInputType.Touch or object.UserInputType == Enum.UserInputType.MouseButton1 then
        dragged, from, placed = object, object.Position, panel.Position
    end
end))
table.insert(connections, UserInputService.InputChanged:Connect(function(object)
    if dragged and (object == dragged or (dragged.UserInputType == Enum.UserInputType.MouseButton1 and object.UserInputType == Enum.UserInputType.MouseMovement)) then
        local by = object.Position - from
        panel.Position = placed + UDim2.fromOffset(by.X, by.Y)
    end
end))
table.insert(connections, UserInputService.InputEnded:Connect(function(object)
    if object == dragged then
        dragged = nil
    end
end))

local handle = {}
function handle.Stop()
    setFlying(false)
    jumping = false
    if input.GetInputState == replaced then
        input.GetInputState = real
    end
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    gui:Destroy()
    if globals.ToTRagdoll == handle then
        globals.ToTRagdoll = nil
    end
end
button("Close", "X", UDim2.new(1, -36, 0, 6), UDim2.fromOffset(26, 24), handle.Stop)

local function check()
    if (flying or jumping) and not onlyFriends() then
        switch("fly", false)
        switch("jump", false)
        notify("Switched off: someone here is not your friend")
    end
end
table.insert(connections, Players.PlayerAdded:Connect(check))

input.GetInputState = replaced
globals.ToTRagdoll = handle
paint()
local parent = type(gethui) == "function" and gethui() or game:GetService("CoreGui")
gui.Parent = parent
