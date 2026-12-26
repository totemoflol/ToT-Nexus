-- The Vehicle tab of the Lumber Tycoon 2 script. Vehicles and pads as read live on 2026-12-26; driving itself was tried in the game, here only what is written and put
-- back. The spawn server is made up (never tried live): it takes the price, removes the old vehicle and brings a new one in the next colour of a list.
--   TOUCH = true, VIEWX, VIEWY     a phone
--   PICTURE = true                 snapshots
local mk = SIM.w.mk
SIM.lens = true
recOf(game).p.PlaceId = 13822889
recOf(game:GetService("Players")).p.MaxPlayers = 6
recOf(game:GetService("Lighting")).p.ClockTime = 14.5
for _, object in ipairs(workspace:GetChildren()) do
    if (object:IsA("Folder") or object:IsA("Model") or object:IsA("BasePart")) and object ~= SIM.player.Character and not object:IsA("Terrain") then
        object:Destroy()
    end
end
mk("Part", { Name = "Flat", Size = Vector3.new(3000, 4, 3000), Position = Vector3.new(0, -2, 0), Anchored = true }, workspace)
local models = mk("Folder", { Name = "PlayerModels" }, workspace)
mk("Folder", { Name = "LogModels" }, workspace)
local interaction = mk("Folder", { Name = "Interaction" }, game:GetService("ReplicatedStorage"))
mk("RemoteEvent", { Name = "RemoteProxy" }, interaction)
mk("RemoteEvent", { Name = "ClientIsDragging" }, interaction)
local money = mk("IntValue", { Name = "Money", Value = 100000 }, SIM.player:FindFirstChild("leaderstats") or mk("Folder", { Name = "leaderstats" }, SIM.player))
isnetworkowner = function()
    return true
end
getgenv().isnetworkowner = isnetworkowner
local human, root = SIM.player.Character:FindFirstChildOfClass("Humanoid"), SIM.player.Character.HumanoidRootPart

local GRIP = PhysicalProperties.new(0.7, 2, 0, 1, 1)
local number = 1000
local function truck(at, colour, owner)
    number += 1
    local model = mk("Model", { Name = "Pickup1_Vehicle" })
    local main = mk("Part", { Name = "Main", Size = Vector3.new(8.2, 1, 5), CFrame = at }, model)
    model.PrimaryPart = main
    mk("VehicleSeat", { Name = "DriveSeat", Size = Vector3.new(2, 1, 2), CFrame = at * CFrame.new(-1.9, 1, 0) }, model)
    mk("Part", { Name = "Bed", Size = Vector3.new(9, 1, 18), CFrame = at * CFrame.new(0, 0, 9) }, model)
    local settings, spec = mk("Configuration", { Name = "Settings" }, model), mk("Configuration", { Name = "Configuration" }, model)
    mk("IntValue", { Name = "SpawnId", Value = number }, settings)
    mk("IntValue", { Name = "Color", Value = BrickColor.new(colour).Number }, settings)
    mk("NumberValue", { Name = "MaxSpeed", Value = 1.15 }, spec)
    mk("NumberValue", { Name = "SteerAngle", Value = 0.65 }, spec)
    local power, steer = mk("Folder", { Name = "PowerWheels" }, model), mk("Folder", { Name = "SteerMotors" }, model)
    for _, spot in ipairs({ { -4.3, -4.4 }, { 4.3, -4.4 }, { -4.3, 14.9 }, { 4.3, 14.9 } }) do
        local wheel = mk("Part", { Name = "Wheel", Size = Vector3.new(1.6, 3.2, 3.2), CFrame = at * CFrame.new(spot[1], -0.3, spot[2]), CustomPhysicalProperties = GRIP }, model)
        if spot[2] < 0 then
            local entry = mk("Folder", { Name = "Folder" }, power)
            mk("ObjectValue", { Name = "Wheel", Value = mk("HingeConstraint", { Name = "Motor" }, wheel) }, entry)
            mk("IntValue", { Name = "DirectionFactor", Value = spot[1] > 0 and -1 or 1 }, entry)
        end
    end
    local entry = mk("Folder", { Name = "Folder" }, steer)
    mk("ObjectValue", { Name = "Motor", Value = mk("Motor", { Name = "Motor" }, main) }, entry)
    mk("IntValue", { Name = "DirectionFactor", Value = 1 }, entry)
    mk("ObjectValue", { Name = "Owner", Value = owner or SIM.player }, model)
    mk("StringValue", { Name = "Type", Value = "Vehicle" }, model)
    mk("StringValue", { Name = "ItemName", Value = "Pickup1_Vehicle" }, model)
    model.Parent = models
    return model, number
end
local function pad(at, vehicle, id)
    local model = mk("Model", { Name = "Pickup1" })
    mk("Part", { Name = "Main", Size = Vector3.new(12, 0.2, 32), CFrame = at, Anchored = true }, model)
    mk("Part", { Name = "SpawnButton", Size = Vector3.new(1, 0.2, 1), CFrame = at * CFrame.new(0, 0.2, -15), Anchored = true }, model)
    mk("StringValue", { Name = "ButtonPrompt", Value = "Respawn Val's All-Purpose Hauler: $1,380" }, mk("BindableEvent", { Name = "ButtonRemote_SpawnButton" }, model))
    mk("IntValue", { Name = "CurrentlySpawnedID", Value = id or 0 }, mk("Configuration", { Name = "Settings" }, model))
    mk("StringValue", { Name = "VehicleName", Value = "Val's All-Purpose Hauler" }, model)
    mk("StringValue", { Name = "Type", Value = "Vehicle Spot" }, model)
    mk("ObjectValue", { Name = "Owner", Value = SIM.player }, model)
    model.Parent = models
    return model
end
local pads, at = {}, {}
for index, colour in ipairs({ "Dark grey", "Silver", "Hot pink", "Dark red" }) do
    at[index] = CFrame.new(index * 16 - 40, 0.1, -40)
    local vehicle, id = truck(at[index] * CFrame.new(0, 2, -5), colour)
    pads[index] = pad(at[index], vehicle, id)
end
local cargo = mk("Model", { Name = "Gift" }, models) -- on the second one
mk("Part", { Name = "Main", Size = Vector3.one * 1.5, CFrame = at[2] * CFrame.new(1, 3.4, 5) }, cargo)
mk("ObjectValue", { Name = "Owner", Value = SIM.player }, cargo)
mk("StringValue", { Name = "ItemName", Value = "Gift" }, cargo)
local mine = truck(CFrame.new(60, 1.9, 0), "Dark grey") -- to drive

local rolls, presses, deaf, colours = 0, {}, 0, { "Sand red", "Silver", "Medium stone grey", "Hot pink" }
local function vehicleOf(which)
    for _, model in ipairs(models:GetChildren()) do
        if model:FindFirstChild("DriveSeat") and model.Settings.SpawnId.Value == which.Settings.CurrentlySpawnedID.Value then
            return model
        end
    end
end
SIM.invoke.RemoteProxy = function(remote)
    local which = remote.Parent
    table.insert(presses, table.find(pads, which))
    if (root.Position - which.SpawnButton.Position).Magnitude > 20 then -- the harder case: only from close by
        deaf += 1
        return
    end
    task.delay(0.1, function()
        rolls += 1
        money.Value -= 1380
        local old = vehicleOf(which)
        if old then
            old:Destroy()
        end
        local _, id = truck(which.Main.CFrame * CFrame.new(0, 2, -5), colours[(rolls - 1) % #colours + 1])
        which.Settings.CurrentlySpawnedID.Value = id
    end)
end

FILESYS["ToTHub/lumber-tycoon.json"] = game:GetService("HttpService"):JSONEncode({ ["ui.autoupdate"] = false, ["vehicle.budget"] = 20000 })
SIM.run(1)
root.CFrame = CFrame.new(0, 3, 0)
SIM.run(0.5)
task.spawn(assert(loadstring(SIM.http["https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/LT2/Main.lua"], "=LT2")))
SIM.runUntil(function()
    return getgenv().ToTLumber ~= nil or #ERRORS > 0
end, 30)
local hub = getgenv().ToTLumber
SIM.check("it starts", hub ~= nil)
if not hub then
    SIM.printLogs(1, 30)
    SIM.report()
    return
end
local set, get = hub.Config.set, hub.Config.get
local tab = hub.Window.TabsByName.Vehicle
tab:Select()
SIM.run(1)
local function find(root, text)
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("TextButton") and object.Text == text or object:IsA("TextLabel") and object.Text == text and object.Parent:IsA("TextButton") then
            return object:IsA("TextButton") and object or object.Parent
        end
    end
    return nil
end
local function fits(root, name)
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("TextLabel") and object.Parent.Visible and object.Text ~= "" and not object.TextFits and not object.TextWrapped then
            SIM.check(name .. " cut off: " .. object.Text, false)
        end
    end
end
local gui = hub.Window.Hud
if PICTURE then
    SIM.snap("vehicle")
end
fits(tab.Frame, "tab")

local function driving()
    local top, wheel = mine.Configuration.MaxSpeed, nil
    SIM.check("nothing is changed by itself", top.Value == 1.15)
    recOf(human).p.SeatPart = mine.DriveSeat
    set("vehicle.fast", true)
    set("vehicle.speed", 3)
    SIM.run(0.3)
    SIM.check("three times as fast", math.abs(top.Value - 3.45) < 0.001)
    set("vehicle.speed", 2)
    SIM.run(0.2)
    SIM.check("then twice", math.abs(top.Value - 2.3) < 0.001)
    set("vehicle.fast", false)
    SIM.run(0.2)
    SIM.check("off: as it was", top.Value == 1.15)
    set("vehicle.fast", true)
    SIM.run(0.2)
    recOf(human).p.SeatPart = nil
    SIM.run(0.2)
    SIM.check("got out: as it was", top.Value == 1.15)
    set("vehicle.fast", false)

    -- a slide: the test moves the truck the way its speed says
    recOf(human).p.SeatPart = mine.DriveSeat
    set("vehicle.drift", true)
    local hinge, motor = mine.PowerWheels:GetChildren()[1].Wheel.Value, mine.SteerMotors.Folder.Motor.Value
    local main, slid, most, turning = mine.Main, 0, 0, true
    for _, part in ipairs(mine:GetDescendants()) do
        if part:IsA("BasePart") and part.Name == "Wheel" then
            wheel = part
        end
    end
    main.AssemblyLinearVelocity = main.CFrame.LookVector * 60
    hinge.AngularVelocity = 1.15 * 35
    local facing, place = 0, main.Position
    local link = game:GetService("RunService").Stepped:Connect(function(_, dt)
        local v, w = main.AssemblyLinearVelocity, main.AssemblyAngularVelocity
        facing += w.Y * dt
        place += Vector3.new(v.X, 0, v.Z) * dt
        mine:PivotTo(CFrame.new(place) * CFrame.Angles(0, facing, 0))
        main.AssemblyLinearVelocity, main.AssemblyAngularVelocity = v, w
    end)
    SIM.run(0.5)
    SIM.check("straight on nothing slides", not hub.Driving.now.sliding and wheel.CustomPhysicalProperties.Friction == 2)
    motor.DesiredAngle = 0.65
    SIM.run(2)
    slid, most = hub.Driving.now.angle, main.AssemblyAngularVelocity.Y
    SIM.check(("it drifts at %.0f degrees, turning %.1f"):format(slid, most), hub.Driving.now.sliding and math.abs(slid - 45) < 4 and most < -0.8 and wheel.CustomPhysicalProperties.Friction < 0.1)
    local smoke = main:FindFirstChildWhichIsA("ParticleEmitter", true)
    SIM.check("with smoke", smoke ~= nil and smoke.Enabled)
    motor.DesiredAngle = 0
    SIM.run(1.5)
    SIM.check("let go: straight again, with its grip", not hub.Driving.now.sliding and wheel.CustomPhysicalProperties.Friction == 2 and not smoke.Enabled)
    motor.DesiredAngle = -0.65
    main.AssemblyLinearVelocity = main.CFrame.LookVector * 60
    SIM.run(1)
    SIM.check("to the left as well", hub.Driving.now.sliding and main.AssemblyAngularVelocity.Y > 0.8)
    recOf(human).p.SeatPart = nil
    link:Disconnect()
    SIM.run(0.3)
    SIM.check("got out in the middle of it: grip back, nothing left on it", wheel.CustomPhysicalProperties.Friction == 2 and main:FindFirstChild("ToTDrift") == nil and main:FindFirstChildOfClass("Trail") == nil)
    main.AssemblyLinearVelocity, main.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
    set("vehicle.drift", false)
end
driving()

local function flipping()
    hub.Window:SetVisible(false)
    mine:PivotTo(CFrame.new(20, 2.5, 6) * CFrame.Angles(0, 0.7, math.pi))
    SIM.run(2.5)
    local shown = gui:FindFirstChild("FlipPanel", true) ~= nil
    for _, label in ipairs(gui:GetDescendants()) do
        shown = shown or label:IsA("TextLabel") and label.Text:find("tipped over") ~= nil and label.Visible
    end
    SIM.check("tipped over: nothing comes on the screen by itself", not shown)
    SIM.check("Flip works", hub.Driving.flip())
    SIM.run(1)
    SIM.check("on its wheels, facing as before", mine:GetPivot().UpVector.Y > 0.99 and math.abs(mine:GetPivot().Position.X - 20) < 0.5)
    if not TOUCH then
        mine:PivotTo(CFrame.new(20, 2.5, 6) * CFrame.Angles(0, 0.7, math.pi))
        SIM.run(0.3)
        SIM.key("H")
        SIM.run(0.4)
        SIM.check("the key does it too", mine:GetPivot().UpVector.Y > 0.99)
    end
    mine:PivotTo(CFrame.new(60, 1.9, 0))
end
flipping()

local function rolling()
    local select, roller = hub.PadSelect, hub.Repainter
    set("vehicle.select", true)
    SIM.run(0.5)
    local panel = gui:FindFirstChild("VehiclePanel", true)
    SIM.check("the panel is there", panel and panel.Visible)
    SIM.press(find(panel, "Roll For Hot pink"), TOUCH)
    SIM.run(0.3)
    SIM.check("nothing selected: nothing happens", not roller.running() and #presses == 0)
    SIM.press(find(panel, "All Empty Ones"), TOUCH)
    SIM.run(0.3)
    SIM.check("the loaded one is left out", select.count() == 3)
    fits(panel, "panel")
    if PICTURE then
        SIM.snap("pads")
    end
    SIM.press(find(panel, "Deselect All"), TOUCH)
    SIM.run(0.2)
    workspace.CurrentCamera.CFrame = CFrame.lookAt(Vector3.new(0, 45, 20), Vector3.new(0, 0, -45))
    SIM.run(0.1)
    for _, index in ipairs({ 1, 2, 3 }) do
        local spot = workspace.CurrentCamera:WorldToScreenPoint((at[index] * CFrame.new(0, 0.1, -13)).Position)
        SIM.click(spot.X, spot.Y, TOUCH)
        SIM.run(0.3)
    end
    SIM.check("pressed in the world: " .. select.count(), select.count() == 3)
    local loaded, before = vehicleOf(pads[2]), money.Value
    SIM.press(find(panel, "Roll For Hot pink"), TOUCH)
    SIM.run(1)
    SIM.check("it rolls", roller.running() and find(panel, "Stop") ~= nil)
    SIM.runUntil(function()
        return not roller.running()
    end, 60)
    local state = roller.state
    SIM.print(("RESULT %d of %d, %d rolls, $%d, %d presses from too far: %s"):format(state.done, state.total, state.rolls, state.spent, deaf, state.text))
    SIM.check("the first one came pink after four", state.done == 2 and state.rolls == 4 and vehicleOf(pads[1]).Settings.Color.Value == BrickColor.new("Hot pink").Number)
    SIM.check("the money is counted right", state.spent == before - money.Value and state.spent == 4 * 1380)
    SIM.check("the loaded one was never pressed, the pink one neither", vehicleOf(pads[2]) == loaded and not table.find(presses, 2) and not table.find(presses, 3))
    SIM.check("it says why: " .. state.text, state.text:find("loaded") ~= nil)
    SIM.check("the character is back, no phantom", (root.Position - Vector3.new(0, 3, 0)).Magnitude < 6 and workspace:FindFirstChild("ToTPhantom") == nil)

    colours = { "Silver", "Sand red" }
    set("vehicle.budget", 5000)
    select.clear()
    root.CFrame = pads[4].SpawnButton.CFrame * CFrame.new(0, 3, -3)
    SIM.run(0.3)
    before, rolls = money.Value, 0
    SIM.check("again", roller.start({ pads[4] }, "Hot pink", get("vehicle.budget")))
    SIM.runUntil(function()
        return not roller.running()
    end, 60)
    SIM.check("it stops at the limit: " .. roller.state.text .. ", $" .. before - money.Value, before - money.Value == 3 * 1380 and roller.state.text:find("Limit") ~= nil)
    SIM.check("and again", roller.start({ pads[4] }, "Hot pink", 250000))
    SIM.run(3)
    roller.stop()
    SIM.runUntil(function()
        return not roller.running()
    end, 8)
    local paid = money.Value
    SIM.run(3)
    SIM.check("Stop: nothing more is bought", roller.state.text == "Stopped" and money.Value == paid)
    recOf(vehicleOf(pads[4]).DriveSeat).p.Occupant = human
    SIM.check("somebody sits in it", roller.start({ pads[4] }, "Hot pink", 250000))
    SIM.run(1)
    SIM.check("it stays: " .. roller.state.text, not roller.running() and money.Value == paid)
    set("vehicle.select", false)
end
rolling()
hub.Window:SetVisible(true)
SIM.run(0.5)
fits(tab.Frame, "tab at the end")
if PICTURE then
    SIM.snap("vehicle2")
end
hub.Stop()
SIM.run(1)
SIM.check("closing leaves nothing", workspace:FindFirstChild("ToTPads") == nil and mine.Configuration.MaxSpeed.Value == 1.15)
SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
if #ERRORS > 0 then
    SIM.printLogs(1, 40)
end
SIM.report()
