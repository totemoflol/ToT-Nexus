-- The Autofarm tab of the Lumber Tycoon 2 script against a stand-in that does what was seen live on 2026-12-26: the axe may be swung in the driver's seat; whatever
-- loose lies near a driven truck is that client's after 0.35 s, wood too, and stays so for 1.7 s; the furnace burns every piece inside it about once a second, and what
-- is left of a log lies round the entrance as logs of its own.
--   FOOT = true                    no truck: one thing at a time, by drag call
--   QUICK = true                   an axe that swings too fast for a trip between two swings
--   TOUCH = true, VIEWX, VIEWY     a phone
--   PICTURE = true                 snapshots
local function farmTest() -- a function: the programs share 200 locals
local mk = SIM.w.mk
SIM.lens = true
recOf(game).p.PlaceId = 13822889
recOf(game:GetService("Lighting")).p.ClockTime = 14.5
for _, object in ipairs(workspace:GetChildren()) do
    if (object:IsA("Folder") or object:IsA("Model") or object:IsA("BasePart")) and object ~= SIM.player.Character and not object:IsA("Terrain") then
        object:Destroy()
    end
end
mk("Part", { Name = "Flat", Size = Vector3.new(4000, 4, 4000), Position = Vector3.new(0, -2, 0), Anchored = true }, workspace)
local models = mk("Folder", { Name = "PlayerModels" }, workspace)
local logs = mk("Folder", { Name = "LogModels" }, workspace)
local storage = game:GetService("ReplicatedStorage")
local interaction = mk("Folder", { Name = "Interaction" }, storage)
mk("RemoteEvent", { Name = "RemoteProxy" }, interaction)
mk("RemoteEvent", { Name = "ClientIsDragging" }, interaction)
local NUMBERS = QUICK and { Damage = 2, SwingCooldown = 0.6, Range = 10 } or { Damage = 10.2, SwingCooldown = 1.9, Range = 16 }
local ICE = { Damage = 0.36, SwingCooldown = 0.4, Range = 9.2, SpecialTrees = { Frost = { Damage = 6, SwingCooldown = 0.31 } } }
local HATCHET = { Damage = 0.2, SwingCooldown = 0.65, Range = 10 }
local AXES = { Many = NUMBERS, IceAxe = ICE, BasicHatchet = HATCHET }
local classes = mk("Folder", { Name = "AxeClasses" }, storage)
for id, numbers in pairs(AXES) do
    SIM.module(classes, "AxeClass_" .. id, { new = function()
        return numbers
    end })
end
mk("StringValue", { Name = "ItemName", Value = "Frost Axe" }, mk("Folder", { Name = "IceAxe" }, mk("Folder", { Name = "ClientItemInfo" }, storage)))
mk("RemoteEvent", { Name = "ClientInteracted" }, interaction)
local me, root = SIM.player, SIM.player.Character.HumanoidRootPart
local human = me.Character:FindFirstChildOfClass("Humanoid")
local backpack = me:FindFirstChildOfClass("Backpack") or mk("Backpack", { Name = "Backpack" }, me)
local axe = mk("Tool", { Name = "Tool" })
mk("BoolValue", { Name = "CuttingTool", Value = true }, axe)
mk("StringValue", { Name = "ToolName", Value = "Many" }, axe)
axe.Parent = backpack
local stats = me:FindFirstChild("leaderstats") or mk("Folder", { Name = "leaderstats" }, me)
local money = mk("IntValue", { Name = "Money", Value = 1000 }, stats)

local function section(model, id, parent, size, frame, fixed)
    local part = mk("Part", { Name = "WoodSection", Size = size, CFrame = frame, Anchored = fixed }, model)
    mk("IntValue", { Name = "ID", Value = id }, part)
    mk("IntValue", { Name = "ParentID", Value = parent }, part)
    return part
end
local HARD = { Frost = 12, Oak = 6, Koa = 5.5, Pine = 5, Generic = 4 }
local health, felled = {}, {}
local function tree(class, at, high, thick, branches)
    local model = mk("Model", { Name = "Model" })
    mk("StringValue", { Name = "TreeClass", Value = class }, model)
    mk("ObjectValue", { Name = "Owner" }, model)
    mk("BindableEvent", { Name = "CutEvent" }, model)
    section(model, 1, -1, Vector3.new(thick, high, thick), CFrame.new(at + Vector3.new(0, high / 2, 0)), true)
    for index = 1, branches do
        section(model, index + 1, 1, Vector3.new(1, 7, 1), CFrame.new(at + Vector3.new(0, high, 0)) * CFrame.Angles(0, index * 1.7, 0) * CFrame.Angles(0.8, 0, 0) * CFrame.new(0, 4 + index % 3 * 3, 0), true)
    end
    health[model] = thick * thick * HARD[class]
    model.Parent = mk("Model", { Name = "TreeRegion" }, workspace)
    return model
end
local koa = tree("Koa", Vector3.new(-600, 0, 400), 20, 3, 40)
local oak = tree("Oak", Vector3.new(500, 0, -700), 14, 2.4, 25)
local pine = tree("Pine", Vector3.new(-300, 0, -500), 24, 2.6, 3)
local elm = tree("Generic", Vector3.new(200, 0, 600), 10, 1.5, 6)
local theirs = tree("Koa", Vector3.new(700, 0, 0), 30, 4, 50)
theirs.Owner.Value = mk("Folder", { Name = "Somebody" }, storage)
local frost = tree("Frost", Vector3.new(-900, 0, -900), 8, 1.4, 5)
local blocked = tree("Koa", Vector3.new(0, 0, 900), 30, 3.2, 60) -- things of others all round it
for index = 0, 11 do
    local at = CFrame.new(0, 1, 900) * CFrame.Angles(0, index / 12 * math.pi * 2, 0) * CFrame.new(0, 0, 9)
    mk("Part", { Name = "Main", Size = Vector3.new(4, 2, 4), CFrame = at }, mk("Model", { Name = "Theirs" }, models))
end

-- the truck, parked beside another one that has a load
local BODY = { { 14, 2, 28, 0, 0, 6 }, { 8, 5, 0.4, 0, 3, 2.3 }, { 0.2, 2.4, 14, 5, 1.7, 9 }, { 0.2, 2.4, 14, -5, 1.7, 9 } }
local function truck(at)
    local model = mk("Model", { Name = "Pickup1_Vehicle" })
    for index, row in ipairs(BODY) do
        local part = mk("Part", { Name = index == 1 and "Main" or "Part" .. index, Size = Vector3.new(row[1], row[2], row[3]), CFrame = at * CFrame.new(row[4], row[5], row[6]) }, model)
        if index == 1 then
            model.PrimaryPart = part
        end
    end
    mk("VehicleSeat", { Name = "DriveSeat", Size = Vector3.new(2, 1, 2), CFrame = at * CFrame.new(-1.9, 1, 0.1) }, model)
    mk("StringValue", { Name = "Type", Value = "Vehicle" }, model)
    mk("ObjectValue", { Name = "Owner", Value = me }, model)
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            recOf(part).p.AssemblyRootPart = model.Main
        end
    end
    model.Parent = models
    return model
end
local mine = not FOOT and truck(CFrame.new(60, 2, 0))
local home = mine and mine:GetPivot()
local seat = mine and mine.DriveSeat

-- the server: who may move what
local since, seen, holder, wrong = {}, {}, nil, 0
local function near(part)
    if not mine or recOf(human).p.SeatPart ~= seat then
        return false
    end
    local gap = part.Position - mine:GetPivot() * Vector3.new(0, 0, 6)
    return (gap * Vector3.new(1, 0, 1)).Magnitude < 15 and math.abs(gap.Y) < 13
end
game:GetService("RunService").Heartbeat:Connect(function()
    if mine and recOf(human).p.SeatPart == seat then
        root.CFrame = seat.CFrame * CFrame.new(0, 2, 0)
    end
    for _, log in ipairs(logs:GetChildren()) do
        local part = log:FindFirstChild("WoodSection")
        if part and near(part) then
            since[log], seen[log] = since[log] or os.clock(), os.clock()
        elseif seen[log] and os.clock() - seen[log] > 1.7 then
            since[log], seen[log] = nil, nil
        end
    end
end)
SIM.invoke.ClientIsDragging = function(model)
    task.delay(0.04, function()
        local part = model:FindFirstChild("WoodSection") or model:FindFirstChild("Main")
        holder = part and (root.Position - part.Position).Magnitude < 17 and model or nil
        local this = holder
        task.delay(1.75, function()
            holder = holder ~= this and holder or nil
        end)
    end)
end
isnetworkowner = function(part)
    if mine and part:IsDescendantOf(mine) then
        return recOf(human).p.SeatPart == seat
    end
    local log = part.Parent
    return holder == log or since[log] ~= nil and os.clock() - since[log] > 0.35
end
getgenv().isnetworkowner = isnetworkowner

-- axes on the land: the game turns them into tools and back
local function lying(id, frame)
    local model = mk("Model", { Name = id })
    model.PrimaryPart = mk("Part", { Name = "Main", Size = Vector3.new(0.8, 2.6, 1.4), CFrame = frame }, model)
    mk("StringValue", { Name = "ToolName", Value = id }, model)
    mk("StringValue", { Name = "ItemName", Value = id }, model)
    mk("ObjectValue", { Name = "Owner", Value = me }, model)
    model.Parent = models
    return model
end
local ICELIES = CFrame.new(-40, 0.8, 30) * CFrame.Angles(0, 1, 0)
local iceModel, hatchet = lying("IceAxe", ICELIES), lying("BasicHatchet", CFrame.new(-44, 0.8, 30))
local fetched, dropped, iceHeld = 0, nil, nil
SIM.invoke.ClientInteracted = function(what, how, frame)
    task.delay(0.1, function()
        if how == "Pick up tool" and what.Parent and (root.Position - what.Main.Position).Magnitude < 14 then
            fetched += 1
            local tool = mk("Tool", { Name = "Tool" })
            mk("BoolValue", { Name = "CuttingTool", Value = true }, tool)
            mk("StringValue", { Name = "ToolName", Value = what.ToolName.Value }, tool)
            what:Destroy()
            tool.Parent = me.Character
        elseif how == "Drop tool" and what.Parent and (root.Position - frame.Position).Magnitude < 20 then
            dropped = lying(what.ToolName.Value, frame + Vector3.new(2, 0, 2))
            dropped.Name = "Model"
            what:Destroy()
        end
    end)
end
local count, last = { swings = 0, fast = 0, far = 0, bare = 0 }, -9
local function cutLog(class, list)
    local log = mk("Model", { Name = "Loose_" .. class })
    mk("StringValue", { Name = "TreeClass", Value = class }, log)
    mk("ObjectValue", { Name = "Owner", Value = me }, log)
    for _, entry in ipairs(list) do
        section(log, entry.id, entry.parent, entry.size, entry.frame, true)
    end
    log.PrimaryPart = log.WoodSection
    log.Parent = logs
    return log
end
SIM.invoke.RemoteProxy = function(event, cut)
    local model = event and event.Parent
    if not health[model] or felled[model] then
        return
    end
    count.swings += 1
    local own = AXES[cut.tool.ToolName.Value]
    local special = own.SpecialTrees and own.SpecialTrees[model.TreeClass.Value] or own
    count.fast += os.clock() - last < special.SwingCooldown - 0.05 and 1 or 0
    count.wrong = (count.wrong or 0) + (cut.hitPoints == special.Damage and 0 or 1)
    count[cut.tool.ToolName.Value .. model.TreeClass.Value] = (count[cut.tool.ToolName.Value .. model.TreeClass.Value] or 0) + 1
    last = os.clock()
    if cut.tool.Parent ~= me.Character then
        count.bare += 1
        return
    end
    local low = model.WoodSection
    local at = (low.CFrame * CFrame.new(0, -low.Size.Y / 2 + cut.height, 0)).Position
    if (root.Position - at).Magnitude > own.Range then
        count.far += 1
        if DEBUG then
            SIM.print("FAR", model.TreeClass.Value, root.Position, at, mine and mine:GetPivot())
        end
        return
    end
    health[model] -= cut.hitPoints
    if health[model] <= 0 then
        felled[model] = os.clock()
        task.delay(LATE and 0.5 or 0.05, function()
            local list = {}
            for _, part in ipairs(model:GetChildren()) do
                if part:IsA("BasePart") then
                    table.insert(list, { id = part.ID.Value, parent = part.ParentID.Value, size = part.Size, frame = part.CFrame })
                    if part ~= low then
                        part:Destroy()
                    end
                end
            end
            cutLog(model.TreeClass.Value, list)
            low.Size = Vector3.new(low.Size.X, 0.3, low.Size.Z)
        end)
    end
end
local FURNACE = Vector3.new(315, 0.2, 83.5)
local store = mk("Model", { Name = "WoodRUs" }, mk("Folder", { Name = "Stores" }, workspace))
local furnace = mk("Model", { Name = "Furnace" }, store)
mk("Part", { Name = "BoundsA", Size = Vector3.one, Position = FURNACE + Vector3.new(-5.3, 4.5, 4.8), Anchored = true }, furnace)
mk("Part", { Name = "BoundsB", Size = Vector3.one, Position = FURNACE - Vector3.new(-5.3, 4.5, 4.8), Anchored = true }, furnace)
local sold, dice = {}, Random.new(3)
task.spawn(function()
    while true do
        task.wait(1)
        for _, log in ipairs(logs:GetChildren()) do
            local rest, fed = {}, 0
            for _, part in ipairs(log:GetChildren()) do
                if part:IsA("BasePart") then
                    local at = part.Position - FURNACE
                    if math.abs(at.X) < 5.3 and math.abs(at.Y) < 4.5 and math.abs(at.Z) < 4.8 then
                        fed += 1
                        money.Value += 10
                        sold[log.TreeClass.Value] = (sold[log.TreeClass.Value] or 0) + 1
                    else
                        table.insert(rest, { id = part.ID.Value, parent = part.ParentID.Value, size = part.Size, frame = part.CFrame })
                    end
                end
            end
            if fed > 0 then
                local class = log.TreeClass.Value
                log:Destroy()
                for index = 1, #rest, 5 do
                    local list = table.move(rest, index, math.min(index + 4, #rest), 1, {})
                    local shift = FURNACE + Vector3.new(dice:NextNumber(-15, 15), 2, dice:NextNumber(9, 24)) - list[1].frame.Position
                    for _, entry in ipairs(list) do
                        entry.frame += shift
                    end
                    cutLog(class, list)
                end
            end
        end
    end
end)

FILESYS["ToTHub/lumber-tycoon.json"] = game:GetService("HttpService"):JSONEncode({ ["ui.autoupdate"] = false })
SIM.run(1)
root.CFrame = CFrame.new(0, 3, 0)
local old = cutLog("Generic", { { id = 1, parent = -1, size = Vector3.new(1, 6, 1), frame = CFrame.new(20, 1, 20) } }) -- cut before: not the farm's business
local leftover = cutLog("Generic", { { id = 1, parent = -1, size = Vector3.new(1, 6, 1), frame = CFrame.new(FURNACE + Vector3.new(0, 1, 15)) } })
local nobodys = {} -- a while ago cut and left: the game took the owner off. They lie in the entrance, one with wood in a model of its own
for index = 1, 6 do
    nobodys[index] = cutLog("Generic", { { id = 1, parent = -1, size = Vector3.new(1, 6, 1), frame = CFrame.new(FURNACE + Vector3.new(index * 3 - 10, 3, 12 + index % 3 * 5)) } })
    nobodys[index].Owner.Value = nil
    nobodys[index].WoodSection.Anchored = false
end
section(mk("Model", { Name = "Model" }, nobodys[1]), 2, 1, Vector3.new(0.4, 3, 0.4), CFrame.new(FURNACE + Vector3.new(0, 3, 18)), true)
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
local farm, tab = hub.WoodFarm, hub.Window.TabsByName.Autofarm
tab:Select()
SIM.run(3)
local function find(text)
    for _, object in ipairs(tab.Frame:GetDescendants()) do
        if (object:IsA("TextButton") or object:IsA("TextLabel")) and object.Text == text then
            local button = object:IsA("TextButton") and object or object:FindFirstAncestorWhichIsA("TextButton")
            return button or object
        end
    end
    return nil
end
local function fits(when)
    for _, object in ipairs(tab.Frame:GetDescendants()) do
        if object:IsA("TextLabel") and object.Text ~= "" and not object.TextFits and not object.TextWrapped then
            SIM.check("cut off " .. when .. ": " .. object.Text, false)
        end
    end
end
fits("at the start")
local best = farm.offers()
SIM.check("the best kinds: " .. (best[1] and best[1].name or "none") .. " first of " .. #best, #best == 5 and best[1].name ~= "Elm")
if PICTURE then
    SIM.snap("autofarm")
end
local begin = find("Start Farming")
SIM.check("there is a button", begin ~= nil)
local low, was, corners = 0, mine and mine:GetPivot().Position, 0
if mine then
    game:GetService("RunService").Heartbeat:Connect(function()
        local now = mine:GetPivot().Position
        if ((now - was) * Vector3.new(1, 0, 1)).Magnitude > 60 then
            corners += 1
            low += math.min(now.Y, was.Y) < 60 and 1 or 0
        end
        was = now
    end)
end
local began = os.clock()
SIM.press(begin, TOUCH)
SIM.run(1)
SIM.check("it runs: " .. farm.state.doing, farm.running() and find("Stop") ~= nil and workspace:FindFirstChild("ToTPhantom") ~= nil)
local moved = hub.Woodcutter.start("Oak", 1)
SIM.check("nothing else takes the character", moved == false)
if DEBUG then
    local told, since0 = "", os.clock()
    game:GetService("RunService").Heartbeat:Connect(function()
        local text = farm.state.doing .. " logs " .. tostring(farm.state.logs) .. " done " .. farm.state.done
        if text ~= told and os.clock() - since0 < DEBUG then
            told = text
            local owned, first = 0, logs:GetChildren()[2]
            for _, log in ipairs(logs:GetChildren()) do
                owned += isnetworkowner(log:FindFirstChild("WoodSection") or log) and 1 or 0
            end
            SIM.print(("%.2f %s | owned %d of %d, truck %s, wood %s"):format(os.clock() - since0, text, owned, #logs:GetChildren(), tostring(mine and mine:GetPivot().Position), tostring((logs:GetChildren()[#logs:GetChildren()]:FindFirstChild("WoodSection") or old.WoodSection).Position)))
        end
    end)
end
SIM.runUntil(function()
    return farm.state.doing == "Waiting for trees to grow" or #ERRORS > 0
end, DEBUG or FOOT and 150 or 90)
local took, pieces = os.clock() - began, 41 + 26 + 4 + 7 + 1 + 6
SIM.run(0.5)
local got = 0
for _, number in pairs(sold) do
    got += number
end
SIM.check(("%d trees in %.1f s, %d of %d pieces sold: %s"):format(farm.state.done, took, got, pieces, farm.state.doing), farm.state.done == (FOOT and 6 or 5) and got >= pieces - 2 and took < (FOOT and 150 or QUICK and 75 or 40))
SIM.check(("%d swings, too fast %d, too far %d, without the axe %d"):format(count.swings, count.fast, count.far, count.bare), count.fast + count.far + count.bare == 0)
SIM.check(("the frost axe is fetched and cuts the frost tree: %d swings, others %d there, and %d elsewhere; the hatchet stays"):format(count.IceAxeFrost or 0, count.ManyFrost or 0, count.IceAxeKoa or 0),
    fetched == 1 and (count.IceAxeFrost or 0) >= 4 and not count.ManyFrost and not count.IceAxeKoa and count.wrong == 0 and hatchet.Parent == models)
SIM.check("not somebody else's tree" .. (mine and ", nor the one between other things" or ""), not felled[theirs] and (FOOT or not felled[blocked]))
SIM.check(("money: %d made, %d counted, %.0f an hour"):format(money.Value - 1000, farm.state.spent, farm.perHour()), farm.state.spent == money.Value - 1000 and farm.state.spent == got * 10)
SIM.check("old wood stays, what lay at the dropoff is sold", old.Parent == logs and leftover.Parent == nil)
if mine then
    SIM.check(("%d far trips of the truck, %d of them low"):format(corners, low), corners > 4 and low == 0)
    SIM.check("it waits at its place", (mine:GetPivot().Position - home.Position).Magnitude < 0.01)
end
fits("while it runs")
if PICTURE then
    SIM.snap("autofarm-running")
end
local order = {}
for model, when in pairs(felled) do
    table.insert(order, { model.TreeClass.Value, when })
end
table.sort(order, function(a, b)
    return a[2] < b[2]
end)
local rank = {}
for index, entry in ipairs(order) do
    rank[entry[1]] = rank[entry[1]] or index
end
SIM.check("what pays the most a second comes first: " .. order[1][1], rank.Pine < rank.Oak and (FOOT or rank.Koa < rank.Oak))
-- one grows: it goes on by itself, and is stopped in the middle
local new = tree("Oak", Vector3.new(400, 0, 500), 14, 2.4, 25)
SIM.runUntil(function()
    return farm.state.doing == "Chopping Oak"
end, 30)
SIM.check("a new tree is taken: " .. farm.state.doing, farm.state.doing == "Chopping Oak")
SIM.run(0.5)
SIM.press(find("Stop"), TOUCH)
SIM.runUntil(function()
    return not farm.running()
end, 10)
SIM.run(2)
SIM.check("Stop: " .. farm.state.text, not farm.running() and farm.state.text == "Stopped" and not felled[new])
SIM.check("the character is back at " .. tostring(root.Position) .. ", hands empty, no phantom", (root.Position - Vector3.new(0, 3, 0)).Magnitude < 5 and axe.Parent == backpack and not workspace:FindFirstChild("ToTPhantom") and recOf(human).p.SeatPart == nil)
SIM.check("the frost axe lies where it lay: " .. tostring(dropped and dropped:GetPivot().Position), dropped ~= nil and dropped.Parent == models and (dropped:GetPivot().Position - ICELIES.Position).Magnitude < 0.05)
if mine then
    SIM.check("the truck stands as before", (mine:GetPivot().Position - home.Position).Magnitude < 0.01 and mine:GetPivot().UpVector.Y > 0.999)
end
hub.Config.set("farm.tree", "Pine")
SIM.press(find("Start Farming"), TOUCH)
SIM.run(3)
SIM.check("only pines, none stands: " .. farm.state.doing, farm.state.doing == "Waiting for trees to grow" and not felled[new])
hub.Stop()
SIM.run(1)
SIM.check("closing leaves nothing", workspace:FindFirstChild("ToTPhantom") == nil and not SIM.guis():find("ToTLumber"))
SIM.report()
end
farmTest()
