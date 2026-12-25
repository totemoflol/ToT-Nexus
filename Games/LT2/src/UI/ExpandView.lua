--[[
    UI/ExpandView.lua
    Expand Land (Property tab): the camera looks straight down on the player's plot, every square that can still be had lies there as a ghost.
    The bright ones touch the player's land and carry a price tag: a press buys it. The faint ones come later.

        ExpandView.open(window, closed, land)    closed() when it ends by itself or with Done; land: Features/Land.lua, or a stand-in
        ExpandView.close()
        ExpandView.isOpen()

    The buttons lie on the screen, not in the world: the camera looks straight down, so a square on the ground is a square on the screen. A
    see-through sheet behind them keeps other presses from the game.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Env = require("Core/Env")
local Land = require("Features/Land")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local ExpandView = {}

local ORDER = 52 -- above the window
local ACROSS = 5 -- squares of the whole plot, one way
local ROOM = 1.12 -- free space round it
local BAR = 44 -- px, the bar at the top
local REFRESH = 0.3 -- s
local MESSAGE = 4 -- s
local LAST = 1.5 -- s the finished plot is shown before the view closes
local GHOST = Color3.fromRGB(255, 205, 80)
local LATER = Color3.fromRGB(200, 200, 210)

local session = nil

local function money(value)
    local text = tostring(math.floor(value))
    repeat
        local changed
        text, changed = text:gsub("^(%-?%d+)(%d%d%d)", "%1,%2")
    until changed == 0
    return "$" .. text
end
ExpandView.money = money

-- Where the camera stands and how many pixels a stud is.
local function aim(plot)
    local camera = Workspace.CurrentCamera
    local screen = camera.ViewportSize
    local half = plot.origin.Size.X * ACROSS / 2 * ROOM
    local tan = math.tan(math.rad(camera.FieldOfView / 2))
    -- the bar takes some of the height: the plot lies in the middle of what is left
    local high = half / tan * screen.Y / math.max(screen.Y - BAR, 1)
    local wide = half / (tan * screen.X / screen.Y)
    local height = math.max(high, wide)
    local scale = screen.Y / 2 / (height * tan)
    local ground = plot.origin.Position
    local middle = ground - Vector3.new(0, 0, BAR / 2 / scale)
    return CFrame.lookAt(middle + Vector3.new(0, height, 0), middle, Vector3.new(0, 0, -1)), function(position)
        return screen.X / 2 + (position.X - middle.X) * scale, screen.Y / 2 + (position.Z - middle.Z) * scale
    end, scale
end

local function say(text)
    if session then
        session.Text, session.Until = text, os.clock() + MESSAGE
        session.Refresh()
    end
end

local function drop(entry)
    entry.Ghost:Destroy()
    entry.Button:Destroy()
end

local function press(key)
    local mine = session
    local entry = mine and mine.Squares[key]
    if not entry or mine.Buying then
        return
    elseif not entry.Beside then
        say("Buy one next to your land first")
        return
    end
    mine.Buying = key
    mine.Refresh()
    task.spawn(function()
        local before = mine.Land.money()
        local ok, why = mine.Land.expand(key)
        if session ~= mine then
            return
        end
        mine.Buying = nil
        say(ok and ("Bought for %s"):format(money(math.max(before - mine.Land.money(), 0))) or why)
    end)
end

local function make(square, size)
    local ghost = Instance.new("Part")
    ghost.Name = "Ghost"
    ghost.Anchored = true
    ghost.CanCollide = false
    ghost.CanTouch = false
    ghost.CanQuery = false
    ghost.CastShadow = false
    ghost.Material = Enum.Material.Neon
    ghost.Size = Vector3.new(size - 1, 0.6, size - 1)
    ghost.CFrame = square.frame * CFrame.new(0, 0.4, 0)
    ghost.Parent = session.World
    local button = Create("TextButton", {
        Name = "Square_" .. square.key,
        Text = "",
        AutoButtonColor = false,
        BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        ZIndex = 2,
        Parent = session.Gui,
    }, { Create.corner(8) })
    local edge = Create("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = GHOST, Thickness = 2, Parent = button })
    local tag = Create.text({
        Name = "Tag",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 15,
        TextXAlignment = Enum.TextXAlignment.Center,
        BackgroundColor3 = "@Section",
        BackgroundTransparency = 0.1,
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        ZIndex = 3,
        Parent = button,
    })
    Create.corner(7).Parent = tag
    button.MouseButton1Click:Connect(function()
        press(square.key)
    end)
    return { Ghost = ghost, Button = button, Edge = edge, Tag = tag, Position = square.frame.Position }
end

local function refresh()
    local mine = session
    local plot = mine.Land.plot()
    if not plot then
        ExpandView.close()
        return
    end
    local size, keep = plot.origin.Size.X, {}
    local count, all = mine.Land.count()
    local price, known = mine.Land.price(count)
    local enough = mine.Land.money() >= price
    for _, square in ipairs(mine.Land.open()) do
        local entry = mine.Squares[square.key] or make(square, size)
        mine.Squares[square.key], keep[square.key], entry.Beside = entry, true, square.beside
        entry.Ghost.Color = square.beside and GHOST or LATER
        entry.Ghost.Transparency = square.beside and (enough and 0.45 or 0.7) or 0.88
        entry.Edge.Transparency = square.beside and 0 or 1
        entry.Tag.Visible = square.beside
        entry.Tag.Text = mine.Buying == square.key and "Buying ..." or (known and "" or "~") .. money(price)
        entry.Tag.TextTransparency = enough and 0 or 0.4
    end
    for key, entry in pairs(mine.Squares) do
        if not keep[key] then
            drop(entry)
            mine.Squares[key] = nil
        end
    end
    local text = os.clock() < (mine.Until or 0) and mine.Text
        or enough and "Press a square to buy it" or "Not enough money for the next one"
    if count >= all then
        text = "All yours"
        mine.Done = mine.Done or os.clock()
        if os.clock() - mine.Done > LAST then
            ExpandView.close()
            return
        end
    end
    mine.Line.Text = ("%d of %d squares   %s   %s"):format(count, all, money(mine.Land.money()), text)
end

local function frame()
    local mine = session
    local plot = mine and mine.Land.plot()
    if not plot then
        return
    end
    local camera = Workspace.CurrentCamera
    local place, onScreen, scale = aim(plot)
    camera.CameraType = Enum.CameraType.Scriptable
    camera.CFrame = place
    local side = math.floor(plot.origin.Size.X * scale) - 4
    for _, entry in pairs(mine.Squares) do
        local x, y = onScreen(entry.Position)
        entry.Button.Position = UDim2.fromOffset(x, y)
        entry.Button.Size = UDim2.fromOffset(side, side)
        entry.Tag.TextSize = math.clamp(math.floor(side / 6), 9, 16)
        entry.Tag.Size = UDim2.fromOffset(math.min(side - 4, 92), math.clamp(math.floor(side / 3), 16, 26))
    end
end

function ExpandView.isOpen()
    return session ~= nil
end

function ExpandView.open(window, closed, land)
    ExpandView.close()
    land = land or Land
    if not land.plot() then
        return false, "Get land first"
    end
    local gui = Create("ScreenGui", {
        Name = "ToTLandView",
        IgnoreGuiInset = true,
        ResetOnSpawn = false,
        DisplayOrder = ORDER,
        ZIndexBehavior = Enum.ZIndexBehavior.Global,
    })
    Env.protectGui(gui)
    gui.Parent = Env.guiParent()
    Create("TextButton", { -- keeps presses from the game
        Name = "Sheet",
        Text = "",
        AutoButtonColor = false,
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Parent = gui,
    })
    local bar = Create("Frame", {
        Name = "Bar",
        Active = true,
        BackgroundColor3 = "@Section",
        BackgroundTransparency = 0.05,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, BAR),
        ZIndex = 4,
        Parent = gui,
    })
    local line = Create.text({
        Name = "Line",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(60, 0), -- Roblox's own button lies in the corner
        Size = UDim2.new(1, -60 - 100, 1, 0),
        ZIndex = 5,
        Parent = bar,
    })
    local done = Create("TextButton", {
        Name = "Done",
        Text = "",
        AutoButtonColor = false,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -8, 0.5, 0),
        Size = UDim2.fromOffset(80, 32),
        ZIndex = 5,
        Parent = bar,
    }, { Create.corner(8) })
    local word = Create.text({
        Name = "Label",
        Text = "Done",
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 6,
        Parent = done,
    })
    Style.button(done, word, "primary")
    done.MouseButton1Click:Connect(ExpandView.close)

    local world = Instance.new("Folder")
    world.Name = "ToTLandGhosts"
    world.Parent = Workspace
    local camera = Workspace.CurrentCamera
    local mine = {
        Gui = gui, Line = line, World = world, Squares = {}, Land = land, Refresh = refresh, Closed = closed,
        CameraType = camera.CameraType, CameraFrame = camera.CFrame, Window = window, Shown = window.Visible,
    }
    session = mine
    window:SetVisible(false)
    refresh()
    mine.Link = RunService.RenderStepped:Connect(frame)
    task.spawn(function()
        while session == mine do
            task.wait(REFRESH)
            if session == mine then
                refresh()
            end
        end
    end)
    local human = Players.LocalPlayer.Character and Players.LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
    if human then
        mine.Died = human.Died:Connect(ExpandView.close)
    end
    return true
end

function ExpandView.close()
    local mine = session
    if not mine then
        return
    end
    session = nil
    if mine.Link then
        mine.Link:Disconnect()
    end
    if mine.Died then
        mine.Died:Disconnect()
    end
    mine.Gui:Destroy()
    mine.World:Destroy()
    local camera = Workspace.CurrentCamera
    camera.CFrame = mine.CameraFrame
    camera.CameraType = mine.CameraType == Enum.CameraType.Scriptable and Enum.CameraType.Custom or mine.CameraType
    if mine.Shown and mine.Window.Main and mine.Window.Main.Parent then
        mine.Window:SetVisible(true)
    end
    if mine.Closed then
        mine.Closed()
    end
end

return ExpandView
