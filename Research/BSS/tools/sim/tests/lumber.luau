-- The Lumber Tycoon 2 script (Games/LT2/Main.lua): Home's numbers, and the item teleport against a stand-in server that does what was
-- measured in the game: one item at a time, near the character only, a move that has not arrived yet is lost when the next is asked for.
--   TOUCH = true     a phone: the fly panel instead of the key
--   BLIND = true     an executor without isnetworkowner
local mk = SIM.w.mk
recOf(game).p.PlaceId = 13822889
recOf(game:GetService("Players")).p.MaxPlayers = 6
recOf(game:GetService("Lighting")).p.ClockTime = 14.5
local models = mk("Folder", { Name = "PlayerModels" }, workspace)
local interaction = mk("Folder", { Name = "Interaction" }, game:GetService("ReplicatedStorage"))
mk("RemoteEvent", { Name = "ClientIsDragging" }, interaction)
local stats = SIM.player:FindFirstChild("leaderstats") or mk("Folder", { Name = "leaderstats" }, SIM.player)
local money = mk("IntValue", { Name = "Money", Value = 20 }, stats)
local slot = mk("IntValue", { Name = "CurrentSaveSlot", Value = -1 }, SIM.player)

local function item(name, kind, position, owner)
    local model = mk("Model", { Name = name })
    local part = mk("Part", { Name = "Main", Position = position, Size = Vector3.new(2, 2, 2), Anchored = false, CanCollide = false }, model)
    model.PrimaryPart = part
    mk("StringValue", { Name = "Type", Value = kind }, model)
    mk("ObjectValue", { Name = "Owner", Value = owner }, model)
    model.Parent = models
    return model
end
local gifts = {}
for index = 1, 12 do
    gifts[index] = item("Gift", "Gift", Vector3.new(100 + index * 3, 3, 0), SIM.player)
end
local plank = item("Plank", "", Vector3.new(0, 3, 40), SIM.player)
mk("Part", { Name = "WoodSection", Position = Vector3.new(0, 3, 40), Size = Vector3.one }, plank)
local theirs = item("Gift", "Gift", Vector3.new(110, 3, 5), nil)

-- the server
local owned, asked, real = nil, 0, {}
local function where(model)
    return model.Main.Position
end
for _, model in ipairs(models:GetChildren()) do
    real[model] = where(model)
end
SIM.invoke.ClientIsDragging = function(model)
    asked += 1
    task.delay(0.05, function()
        if owned and owned ~= model then -- handed back: only what had arrived counts
            owned:PivotTo(CFrame.new(real[owned]))
        end
        local root = SIM.player.Character.HumanoidRootPart
        owned = (root.Position - real[model]).Magnitude < 30 and model or nil
        local mine = owned
        task.spawn(function()
            while mine and owned == mine do
                local at = where(mine)
                task.delay(0.06, function()
                    if owned == mine then
                        real[mine] = at
                    end
                end)
                task.wait()
            end
        end)
    end)
end
getgenv().isnetworkowner = not BLIND and function(part)
    return owned ~= nil and part:IsDescendantOf(owned)
end or nil

FILESYS["ToTHub/lumber-tycoon.json"] = game:GetService("HttpService"):JSONEncode({ ["ui.autoupdate"] = false, ["opener.enabled"] = true, ["ui.lasttab"] = "Gifts" })
SIM.run(1)
task.spawn(assert(loadstring(SIM.http["https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/LT2/Main.lua"], "=LT2")))
SIM.runUntil(function()
    return getgenv().ToTLumber ~= nil or #ERRORS > 0
end, 30)
local hub = getgenv().ToTLumber
SIM.check("it starts, also with the old settings", hub ~= nil)
if not hub then
    SIM.printLogs(1, 30)
    SIM.report()
    return
end
local home = hub.Window.TabsByName.Home
SIM.check("the tabs", home ~= nil and hub.Window.TabsByName.Settings ~= nil and hub.Window.TabsByName.Gifts ~= nil)
SIM.check("the Gift Opener is off, whatever was saved", not hub.Config.get("opener.enabled"))
if PICTURE then
    hub.Window.TabsByName.Gifts:Select()
    SIM.run(0.5)
    SIM.snap("gifts")
end
home:Select()
local function tile(name)
    for _, object in ipairs(home.Frame:GetDescendants()) do
        if object.Name == name and object:FindFirstChild("Value") then
            return object.Value.Text
        end
    end
end
SIM.run(3)
slot.Value = 1
SIM.run(1)
money.Value = 5000000
SIM.run(17)
SIM.check("loading a slot is no income: " .. tile("Money") .. ", earned " .. tile("Earned"), tile("Money") == "$5M" and tile("Earned") == "$0")
money.Value += 60000
SIM.run(2)
money.Value -= 10000
SIM.run(2)
SIM.check("earned and spent: " .. tile("Earned") .. ", " .. tile("Spent"), tile("Earned") == "$60k" and tile("Spent") == "$10k")
SIM.check("my items only: " .. tile("My Items"), tile("My Items") == "13" and hub.Stats.items.kinds.Gift == 12 and hub.Stats.items.kinds.Wood == 1)
SIM.print(tile("Per Hour"), tile("Time Played"), tile("Players"), tile("Ping"), tile("FPS"), tile("Time In Game"))
if PICTURE then
    SIM.snap("lumber")
end
hub.Stats.reset()
SIM.run(1.5)
SIM.check("start counting again", tile("Earned") == "$0" and tile("Money") == "$5.05M")

-- noclip, infinite jump, btools
do
    local set, character = hub.Config.set, SIM.player.Character
    local body = character.HumanoidRootPart
    body.CanCollide = true
    set("player.noclip", true)
    SIM.run(0.2)
    local through = not body.CanCollide
    body.CanCollide = true -- the engine does that
    SIM.run(0.1)
    SIM.check("noclip: nothing of the character is solid", through and not body.CanCollide)
    set("player.noclip", false)
    SIM.check("off: solid again", body.CanCollide)

    local person, states = character:FindFirstChildOfClass("Humanoid"), 0
    local link = person.StateChanged:Connect(function(_, new)
        states += new == Enum.HumanoidStateType.Jumping and 1 or 0
    end)
    local function ask()
        fireEvent(recOf(game:GetService("UserInputService")), "JumpRequest")
        SIM.run(0.3)
    end
    ask()
    local without = states
    set("player.infinitejump", true)
    ask()
    ask()
    SIM.check(("infinite jump: %d jumps for 2 presses, %d without it"):format(states - without, without), states - without == 2 and without == 0)
    set("player.infinitejump", false)
    link:Disconnect()

    local pack = SIM.player:FindFirstChildOfClass("Backpack") or mk("Backpack", { Name = "Backpack" }, SIM.player)
    local tree = mk("Part", { Name = "Tree", Position = Vector3.new(500, 5, 0), Size = Vector3.new(4, 10, 4), Anchored = true }, workspace)
    local tools = hub.BTools
    set("player.btools", true)
    SIM.run(0.5)
    SIM.check("four tools", pack:FindFirstChild("Delete") and pack:FindFirstChild("Copy") and pack:FindFirstChild("Move") and pack:FindFirstChild("Undo") and true or false)
    pack:ClearAllChildren()
    SIM.run(1.5)
    SIM.check("a new character gets them again", #pack:GetChildren() == 4)
    tools.delete(tree)
    local gone = tree.Parent == nil
    tools.undo()
    SIM.check("delete and undo", gone and tree.Parent == workspace)
    local copy = tools.copy(tree)
    SIM.check("a copy on top of it", copy ~= nil and copy.Parent == workspace and copy.Position.Y == 15)
    tools.move(tree, Vector3.new(520, 5, 0))
    tools.delete(body)
    SIM.check("moved; characters are left alone", tree.Position.X == 520 and body.Parent == character)
    tools.delete(tree)
    set("player.btools", false)
    SIM.check("off: the tools are gone and all is as before", #pack:GetChildren() == 0 and tree.Parent == workspace and tree.Position.X == 500 and copy.Parent == nil)
    tree:Destroy()
end

-- water, hard dragger
do
    local set, body = hub.Config.set, SIM.player.Character.HumanoidRootPart
    local home = body.CFrame
    local sea = mk("Part", { Name = "Water", Position = Vector3.new(2000, -12.5, 0), Size = Vector3.new(400, 1, 400), Anchored = true, CanCollide = false }, mk("Model", { Name = "Water" }, workspace))
    set("game.nowater", true)
    SIM.run(0.2)
    SIM.check("remove water: cannot be seen, its collision untouched", sea.Transparency == 1 and sea.CanCollide == false)
    set("game.nowater", false)
    SIM.check("and back", sea.Transparency == 0)
    body.CFrame = CFrame.new(2000, 5, 0)
    set("game.waterwalk", true)
    SIM.run(3)
    SIM.check(("walk on water: stands on it (y %.1f)"):format(body.Position.Y), body.Position.Y > -12 and body.Position.Y < -5 and sea.CanCollide == false)
    local floor = workspace.ToTWaterFloor
    body.CFrame = CFrame.new(2120, -8.8, 60)
    SIM.run(1)
    SIM.check("the floor goes along", body.Position.Y > -10 and (floor.Position - body.Position).Magnitude < 25)
    body.CFrame = CFrame.new(2000, -20, 0)
    SIM.run(0.05)
    SIM.check("well below it lets the character through", floor.CanCollide == false)
    body.CFrame = CFrame.new(2000, -13, 0)
    SIM.run(1)
    SIM.check(("a swimmer is lifted onto it (y %.1f)"):format(body.Position.Y), body.Position.Y > -11 and floor.CanCollide)
    body.CFrame = CFrame.new(2000, -13.5, 0) -- a hard landing goes in a little
    SIM.run(0.05)
    SIM.check("it stays solid when the character sinks in a little", floor.CanCollide)
    body.CFrame = home
    set("game.waterwalk", false)
    SIM.check("off: the floor is gone", workspace:FindFirstChild("ToTWaterFloor") == nil)

    local log = mk("Part", { Name = "Log", Position = Vector3.new(700, 5, 0), Size = Vector3.new(4, 4, 40), Anchored = true }, workspace)
    recOf(log).p.AssemblyMass = 300
    local dragger = mk("Part", { Name = "Dragger", Anchored = true })
    local pull = mk("BodyPosition", { MaxForce = Vector3.new(17000, 17000, 17000), D = 800, P = 10000 }, dragger)
    local gyro = mk("BodyGyro", { MaxTorque = Vector3.new(200, 200, 200), P = 1200, D = 140 }, dragger)
    mk("Weld", { Part0 = dragger, Part1 = log }, dragger)
    set("player.harddrag", true)
    dragger.Parent = workspace
    SIM.run(0.2)
    SIM.check("hard dragger: the pull carries the weight", pull.MaxForce.X == math.huge and pull.P >= log.AssemblyMass * 700 and gyro.MaxTorque.X > 200)
    dragger.Parent = nil
    SIM.run(0.2)
    SIM.check("let go: the game's own values", pull.MaxForce.X == 17000 and pull.P == 10000 and pull.D == 800 and gyro.P == 1200 and gyro.MaxTorque.X == 200)
    set("player.harddrag", false)
    log:Destroy()
end

-- the Property tab: a stand-in for the land shop, 100 for a plot, 3000 for each square owned for another
do
    local tab = hub.Window.TabsByName.Property
    local lots = mk("Folder", { Name = "Properties" }, workspace)
    local function lot(x)
        local plot = mk("Model", { Name = "Property" }, lots)
        mk("ObjectValue", { Name = "Owner" }, plot)
        mk("Part", { Name = "OriginSquare", Position = Vector3.new(x, 0, 900), Size = Vector3.new(40, 0.2, 40), Anchored = true }, plot)
        return plot
    end
    local taken, near, away = lot(100), lot(300), lot(900)
    taken.Owner.Value = SIM.newInst("Player")
    local shop = mk("Folder", { Name = "PropertyPurchasing" }, game:GetService("ReplicatedStorage"))
    mk("RemoteFunction", { Name = "SetPropertyPurchasingValue" }, shop)
    mk("RemoteEvent", { Name = "ClientPurchasedProperty" }, shop)
    mk("RemoteEvent", { Name = "ClientExpandedProperty" }, shop)
    local before, open, wrong, free = money.Value, false, 0, false
    money.Value = 100 + 3000 + 6000
    SIM.invoke.SetPropertyPurchasingValue = function(on)
        open = on
    end
    SIM.invoke.ClientPurchasedProperty = function(plot, from)
        task.delay(0.2, function()
            if open and typeof(from) == "Vector3" and plot.Owner.Value == nil and money.Value >= 100 then
                money.Value -= 100
                plot.Owner.Value = SIM.player
            else
                wrong += 1
            end
        end)
    end
    SIM.invoke.ClientExpandedProperty = function(plot, frame)
        task.delay(0.2, function()
            local offset, beside = frame.Position - plot.OriginSquare.Position, false
            for _, part in ipairs(plot:GetChildren()) do
                if part:IsA("BasePart") then
                    local apart = (part.Position - frame.Position).Magnitude
                    beside = beside or math.abs(apart - 40) < 1
                    wrong += apart < 1 and 1 or 0
                end
            end
            if not open or not beside or math.abs(offset.X) > 81 or math.abs(offset.Z) > 81 then
                wrong += 1
            elseif money.Value >= 3000 * (#plot:GetChildren() - 1) then
                money.Value -= free and 0 or 3000 * (#plot:GetChildren() - 1)
                mk("Part", { Name = "Square", Position = frame.Position, Size = Vector3.new(40, 0.2, 40), Anchored = true }, plot)
            end
        end)
    end
    local function find(text)
        for _, object in ipairs(tab.Frame:GetDescendants()) do
            if object:IsA("TextLabel") and object.Text == text then
                return object:FindFirstAncestorWhichIsA("TextButton")
            end
        end
    end
    tab:Select()
    SIM.run(0.5)
    if PICTURE then
        SIM.snap("property")
    end
    local get, max = find("Get Land"), find("Max Land")
    SIM.press(get, TOUCH)
    SIM.run(1)
    SIM.check("one press buys nothing", near.Owner.Value == nil and money.Value == 9100)
    SIM.press(get, TOUCH)
    SIM.run(2)
    SIM.check("get land: the nearest free plot", near.Owner.Value == SIM.player and away.Owner.Value == nil and not open)
    local expand = hub.Config
    SIM.run(1)
    SIM.check("with land the button gives way to the switch", not get.Parent.Visible or not get.Visible)
    local camera = workspace.CurrentCamera
    local was = camera.CameraType
    expand.set("land.expand", true)
    SIM.run(0.6)
    local gui = gethui():FindFirstChild("ToTLandView")
    local function square(key)
        return gui:FindFirstChild("Square_" .. key)
    end
    local function tags()
        local count, text = 0, nil
        for _, object in ipairs(gui:GetChildren()) do
            if object.Name:sub(1, 7) == "Square_" and object.Tag.Visible then
                count += 1
                text = object.Tag.Text
            end
        end
        return count, text
    end
    local count, text = tags()
    SIM.check(("from above: %d ghosts, %d with a price (%s)"):format(#workspace.ToTLandGhosts:GetChildren(), count, text), #workspace.ToTLandGhosts:GetChildren() == 24 and count == 4 and text == "~$3,000")
    SIM.check("camera above, looking down, window out of the way", camera.CameraType == Enum.CameraType.Scriptable and camera.CFrame.LookVector.Y < -0.99 and not hub.Window.Visible)
    local left, right = square("-2,0"), square("2,0")
    local screen = camera.ViewportSize
    local size = left.AbsoluteSize
    SIM.check(("the plot fills the screen below the bar (squares of %d px)"):format(size.X), size.X > 40 and left.AbsolutePosition.X > 0 and right.AbsolutePosition.X + size.X < screen.X
        and square("0,-2").AbsolutePosition.Y >= gui.Bar.AbsolutePosition.Y + 44 and square("0,2").AbsolutePosition.Y + size.Y <= gui.Bar.AbsolutePosition.Y + screen.Y and right.AbsolutePosition.X - left.AbsolutePosition.X >= size.X * 4)
    if PICTURE then
        SIM.snap("expand")
    end
    SIM.press(square("2,0"), TOUCH)
    SIM.run(1)
    SIM.check("a square that does not touch the land is not sold", #near:GetChildren() - 1 == 1)
    SIM.press(square("1,0"), TOUCH)
    SIM.run(2)
    count, text = tags()
    SIM.check(("a press buys it, the next costs %s"):format(text), #near:GetChildren() - 1 == 2 and money.Value == 6000 and text == "~$6,000" and count == 6 and square("1,0") == nil)
    SIM.press(square("2,0"), TOUCH)
    SIM.run(2)
    SIM.press(square("-1,0"), TOUCH)
    SIM.run(2)
    SIM.check(("no money, no square; the bar says so: %s"):format(gui.Bar.Line.Text), #near:GetChildren() - 1 == 3 and money.Value == 0 and gui.Bar.Line.Text:find("Not enough money") ~= nil)
    SIM.press(gui.Bar.Done, TOUCH)
    SIM.run(0.5)
    SIM.check("Done: all as before", gethui():FindFirstChild("ToTLandView") == nil and workspace:FindFirstChild("ToTLandGhosts") == nil and camera.CameraType == was and hub.Window.Visible and not expand.get("land.expand") and not open)
    money.Value = 9000 + 12000
    local function buyAll()
        SIM.run(1)
        SIM.press(max, TOUCH)
        SIM.run(0.5)
        SIM.press(max, TOUCH)
    end
    buyAll()
    SIM.run(6)
    SIM.check(("max land stops when the money is gone (%d squares)"):format(#near:GetChildren() - 1), money.Value == 0 and #near:GetChildren() - 1 == 5 and not open)
    money.Value, free = 1e7, true
    buyAll()
    SIM.run(9)
    SIM.check("land that costs nothing: it stops after one", #near:GetChildren() - 1 == 6 and money.Value == 1e7)
    free = false
    buyAll()
    SIM.run(25)
    SIM.check("and buys the rest: 25 squares, no wrong order", #near:GetChildren() - 1 == 25 and wrong == 0 and not open and money.Value == 1e7 - 3000 * (24 * 25 / 2 - 15))
    expand.set("land.expand", true)
    SIM.run(0.5)
    SIM.check("nothing left: the view does not open", gethui():FindFirstChild("ToTLandView") == nil and not expand.get("land.expand"))
    money.Value = before
    lots:Destroy()
    shop:Destroy()
    hub.Window.TabsByName.Home:Select() -- its numbers stand still while another tab is open
end

-- the Game tab
do
    local set, Lighting = hub.Config.set, game:GetService("Lighting")
    local tab = hub.Window.TabsByName.Game
    local function find(name, text)
        for _, object in ipairs(tab.Frame:GetDescendants()) do
            if object:IsA("TextLabel") and object.Text == text then
                return object:FindFirstAncestorWhichIsA(name)
            end
        end
    end
    local air = mk("Atmosphere", { Density = 0.4, Haze = 2 }, Lighting)
    Lighting.FogStart, Lighting.FogEnd = 100, 900
    set("game.day", true)
    SIM.run(0.3)
    local day = Lighting.ClockTime
    Lighting.ClockTime = 20 -- the game's clock goes on
    SIM.run(1.5)
    SIM.check("always day, Home shows the game's time: " .. tile("Time In Game"), day == 13 and Lighting.ClockTime == 13 and tile("Time In Game") == "20:00")
    set("game.night", true)
    SIM.run(0.3)
    SIM.check("night takes over from day", Lighting.ClockTime == 0 and not hub.Config.get("game.day"))
    set("game.night", false)
    set("game.nofog", true)
    SIM.run(0.3)
    SIM.check("off: the game's own time", Lighting.ClockTime == 20)
    SIM.check("no fog", Lighting.FogEnd > 1e5 and air.Density == 0)
    set("game.nofog", false)
    SIM.run(0.3)
    SIM.check("and back", Lighting.FogStart == 100 and Lighting.FogEnd == 900 and math.abs(air.Density - 0.4) < 0.001 and air.Haze == 2)

    Lighting.Ambient, Lighting.Brightness, Lighting.GlobalShadows = Color3.fromRGB(25, 25, 25), 0.8, true
    Lighting.OutdoorAmbient = Color3.fromRGB(60, 60, 90)
    set("game.fullbright", true)
    SIM.run(0.3)
    local lit = Lighting.Ambient.R > 0.6 and Lighting.OutdoorAmbient.R > 0.6 and not Lighting.GlobalShadows
    Lighting.OutdoorAmbient = Color3.fromRGB(40, 40, 70) -- the game writes on
    SIM.run(0.3)
    SIM.check("full bright, also when the game writes its own light again", lit and Lighting.OutdoorAmbient.R > 0.6 and Lighting.ClockTime == 20)
    Lighting.OutdoorAmbient = Color3.fromRGB(230, 230, 240) -- midday
    SIM.run(0.3)
    local noon = Lighting.OutdoorAmbient.R
    Lighting.OutdoorAmbient = Color3.fromRGB(40, 40, 70)
    SIM.run(0.3)
    SIM.check(("midday is not made darker (%.2f), and night is bright again (%.2f)"):format(noon, Lighting.OutdoorAmbient.R), noon > 0.89 and Lighting.OutdoorAmbient.R > 0.69 and Lighting.OutdoorAmbient.R < 0.71)
    set("game.fullbright", false)
    SIM.run(0.3)
    SIM.check("off: the game's light, its latest", math.abs(Lighting.OutdoorAmbient.R - 40 / 255) < 0.01 and math.abs(Lighting.Ambient.R - 25 / 255) < 0.01 and Lighting.GlobalShadows and math.abs(Lighting.Brightness - 0.8) < 0.01)

    local friend, record = SIM.newInst("Player")
    record.p.Name = "Friend"
    friend.Parent = game:GetService("Players")
    local model = mk("Model", { Name = "Friend" }, workspace)
    mk("Part", { Name = "HumanoidRootPart", Position = Vector3.new(300, 3, 0), Size = Vector3.new(2, 2, 1), Anchored = true, CanCollide = false }, model)
    record.p.Character = model
    local plot = mk("Model", { Name = "Property" }, mk("Folder", { Name = "Properties" }, workspace))
    mk("Part", { Name = "Other", Position = Vector3.new(0, 0, -900), Size = Vector3.new(5, 1, 5), Anchored = true }, plot)
    local square = mk("Part", { Name = "Square", Position = Vector3.new(0, 0, -500), Size = Vector3.new(40, 1, 40), Anchored = true }, plot)
    local owner = mk("ObjectValue", { Name = "Owner" }, plot)
    local body, home = SIM.player.Character.HumanoidRootPart, SIM.player.Character.HumanoidRootPart.CFrame
    tab:Select()
    SIM.run(0.5)
    if PICTURE then
        SIM.snap("game")
    end
    local go, base = find("TextButton", "Teleport To Player"), find("TextButton", "Teleport To Base")
    SIM.press(go, TOUCH)
    SIM.run(0.2)
    SIM.check("nobody chosen: stays", (body.Position - home.Position).Magnitude < 5)
    SIM.press(find("TextButton", "Player"), TOUCH)
    SIM.run(0.5)
    local entry = find("TextButton", "Friend")
    if not entry then
        for _, object in ipairs(tab.Frame:GetDescendants()) do
            entry = entry or object:IsA("TextButton") and object.Text == "Friend" and object or nil
        end
    end
    SIM.check("the list has the other players", entry ~= nil)
    SIM.press(entry, TOUCH)
    SIM.run(0.5)
    SIM.press(go, TOUCH)
    SIM.check("beside the player", (body.Position - Vector3.new(300, 3, 0)).Magnitude < 8)
    SIM.press(base, TOUCH)
    SIM.check("no base: stays there", body.Position.X > 250)
    owner.Value = friend
    SIM.press(base, TOUCH)
    SIM.check("on the base", (body.Position - square.Position).Magnitude < 9)
SIM.check("nothing is on hold any more", find("TextButton", "Walk On Water !") == nil and find("TextButton", "Remove Water !") == nil)
    body.CFrame = home
    friend:Destroy()
    SIM.run(1)
end

-- the Player tab
local set, get = hub.Config.set, hub.Config.get
local human = SIM.player.Character:FindFirstChildOfClass("Humanoid")
local usual, player = human.WalkSpeed, hub.Window.TabsByName.Player
local function row(text)
    for _, object in ipairs(player.Frame:GetDescendants()) do
        if object:IsA("TextLabel") and object.Text == text then
            return object
        end
    end
end
SIM.check("the right controls for " .. (TOUCH and "a phone" or "a PC"), (row("Fly GUI") ~= nil) == (TOUCH == true) and (row("Fly Keybind") ~= nil) == (TOUCH ~= true) and row("Fly") ~= nil)
player:Select()
SIM.run(1)
if PICTURE then
    SIM.snap("player")
end
set("player.walk", true)
SIM.run(0.2)
local quick = human.WalkSpeed
human.WalkSpeed = 12 -- the game writes its own
SIM.run(0.2)
local still = human.WalkSpeed
set("player.walk", false)
SIM.run(0.2)
SIM.check(("walk speed %d, held against the game, then its own %d again"):format(quick, human.WalkSpeed), quick == 40 and still == 40 and human.WalkSpeed == 12)
human.WalkSpeed = usual
local function flying()
    return SIM.player.Character.HumanoidRootPart:FindFirstChild("ToTFly") ~= nil and human.PlatformStand
end
if TOUCH then
    local panel = hub.Window.Hud:FindFirstChild("FlyPanel", true)
    SIM.check("the panel is there but hidden", panel ~= nil and not panel.Visible)
    set("fly.gui", true)
    hub.Window:SetVisible(false)
    SIM.run(0.5)
    if PICTURE then
        SIM.snap("flypanel")
    end
    local a = SIM.press(panel.Fly, true)
    SIM.run(0.3)
    SIM.check("its Fly button flies", a and flying() and panel.Fly.Label.Text == "Stop Flying")
    SIM.press(panel.Faster, true)
    SIM.press(panel.Faster, true)
    SIM.press(panel.Slower, true)
    SIM.run(0.2)
    SIM.check("+ and -: " .. panel.Speed.Text, get("fly.speed") == 70 and panel.Speed.Text == "70")
    SIM.press(panel.Fly, true)
    SIM.run(0.3)
    SIM.check("and stops", not flying() and not human.PlatformStand)
    set("fly.gui", false)
    SIM.check("hidden again", not panel.Visible)
    hub.Window:SetVisible(true)
else
    local label = row("Fly Keybind")
    local box = label.Parent
    SIM.check("no key: ?", box.Value.Text == "?")
    SIM.press(box)
    SIM.check("waiting: ...", box.Value.Text == "...")
    SIM.key("G")
    SIM.run(0.2)
    SIM.check("bound: " .. box.Value.Text, box.Value.Text == "G" and get("fly.key") == "G" and not get("fly.enabled"))
    SIM.key("G")
    SIM.run(0.3)
    SIM.check("the key flies", flying())
    SIM.key("G")
    SIM.run(0.3)
    SIM.check("and stops", not flying() and not human.PlatformStand)
end
-- steering: the camera looks 45 degrees up along -Z
set("fly.speed", 60)
set("fly.enabled", true)
SIM.run(0.2)
SIM.check("still: hovers", SIM.player.Character.HumanoidRootPart.ToTFly.Velocity.Magnitude < 0.01)
local upwards = CFrame.lookAt(Vector3.zero, Vector3.new(0, 1, -1))
local function goes(camera, wish, up, x, y, z)
    return (hub.Fly.way(camera, wish, up) - Vector3.new(x, y, z)).Magnitude < 0.01
end
local half = math.sqrt(0.5)
SIM.check("ahead goes up with the look", goes(upwards, Vector3.new(0, 0, -1), 0, 0, half, -half))
SIM.check("back goes down", goes(upwards, Vector3.new(0, 0, 1), 0, 0, -half, half))
SIM.check("sideways stays level", goes(upwards, Vector3.new(1, 0, 0), 0, 1, 0, 0))
SIM.check("half a stick is half the speed", goes(CFrame.new(), Vector3.new(0, 0, -0.5), 0, 0, 0, -0.5))
SIM.check("up, and both together are not faster", goes(CFrame.new(), Vector3.zero, 1, 0, 1, 0) and goes(CFrame.new(), Vector3.new(0, 0, -1), 1, 0, half, -half))
do -- the body points where the screen points, tilted with it
    local camera, turn = workspace.CurrentCamera, SIM.player.Character.HumanoidRootPart.ToTFlyTurn
    SIM.run(0.2)
    SIM.check("the body is turned as the camera is", (turn.CFrame.LookVector - camera.CFrame.LookVector).Magnitude < 0.02 and (turn.CFrame.UpVector - camera.CFrame.UpVector).Magnitude < 0.02)
end
set("fly.enabled", false)
SIM.run(0.1)
SIM.check("stopped it stands upright", SIM.player.Character.HumanoidRootPart.CFrame.UpVector.Y > 0.99)
SIM.run(1)
SIM.check("nothing of it is left on the character", not flying() and SIM.player.Character.HumanoidRootPart:FindFirstChild("ToTFlyTurn") == nil)

local root = SIM.player.Character.HumanoidRootPart
root.CFrame = CFrame.new(0, 3, 0)
SIM.run(1)
if #ERRORS > 0 or SIM.logged("[Error]") then
    SIM.printLogs(1, 25)
end
local result, at = nil, os.clock()
task.spawn(function()
    result = { hub.Items.move(gifts, function(_, index)
        return CFrame.new(-60, 3, index * 3)
    end) }
end)
SIM.runUntil(function()
    return result ~= nil
end, 30, 1 / 60)
local took = os.clock() - at
SIM.run(1)
local there = 0
for index, model in ipairs(gifts) do
    there += (real[model] - Vector3.new(-60, 3, index * 3)).Magnitude < 1 and 1 or 0
end
SIM.check(("teleport: %d of 12 stay on the server, %.2f s an item, %d calls"):format(there, took / 12, asked), result[1] == 12 and there == 12)
SIM.check("the character is back where it was", (root.Position - Vector3.new(0, 3, 0)).Magnitude < 3)
local before = asked
local sent, why
task.spawn(function()
    sent, why = hub.Items.send(theirs, CFrame.new(0, 3, 0))
end)
SIM.run(1)
SIM.check("somebody else's item is not touched: " .. tostring(why), sent == false and asked == before)
hub.Stop()
SIM.run(1)
SIM.check("closing leaves no window", not SIM.guis():find("ToTLumber"))
SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
if #ERRORS > 0 then
    SIM.printLogs(1, 40)
end
SIM.report()
