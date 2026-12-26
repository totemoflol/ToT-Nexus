-- The Wood tab of the Lumber Tycoon 2 script against a stand-in that does what was seen live on 2026-12-26: a tree takes the damage of the axe that is in
-- the character's hand, not faster than it swings and only from within its range; cut off, all of the wood is one loose model in LogModels that is the
-- cutter's; it is handed over near it, one at a time. Says nothing about the real server beyond that.
--   TOUCH = true, VIEWX, VIEWY     a phone
--   PICTURE = true                 snapshots
local mk = SIM.w.mk
SIM.lens = true
recOf(game).p.PlaceId = 13822889
recOf(game:GetService("Lighting")).p.ClockTime = 14.5
for _, object in ipairs(workspace:GetChildren()) do
    if (object:IsA("Folder") or object:IsA("Model") or object:IsA("BasePart")) and object ~= SIM.player.Character and not object:IsA("Terrain") then
        object:Destroy()
    end
end
mk("Part", { Name = "Flat", Size = Vector3.new(3000, 4, 3000), Position = Vector3.new(0, -2, 0), Anchored = true }, workspace)
mk("Folder", { Name = "PlayerModels" }, workspace)
local logs = mk("Folder", { Name = "LogModels" }, workspace)
local storage = game:GetService("ReplicatedStorage")
local interaction = mk("Folder", { Name = "Interaction" }, storage)
mk("RemoteEvent", { Name = "RemoteProxy" }, interaction)
mk("RemoteEvent", { Name = "ClientIsDragging" }, interaction)
local classes = mk("Folder", { Name = "AxeClasses" }, storage)
local AXES = { Hatchet = { Damage = 0.2, SwingCooldown = 0.65, Range = 10 }, Many = { Damage = 10.2, SwingCooldown = 1.9, Range = 16 }, Swamp = { Damage = 0.8, SwingCooldown = 0.55, Range = 9, SpecialTrees = { GoldSwampy = { Damage = 20, SwingCooldown = 0.35 } } } }
for name, numbers in pairs(AXES) do
    SIM.module(classes, "AxeClass_" .. name, { new = function()
        return numbers
    end })
end
local info = mk("Folder", { Name = "ClientItemInfo" }, storage)
mk("StringValue", { Name = "ItemName", Value = "The Many Axe" }, mk("Folder", { Name = "Many" }, info))
local backpack = SIM.player:FindFirstChildOfClass("Backpack") or mk("Backpack", { Name = "Backpack" }, SIM.player)
local function axe(name)
    local tool = mk("Tool", { Name = "Tool" })
    mk("BoolValue", { Name = "CuttingTool", Value = true }, tool)
    mk("StringValue", { Name = "ToolName", Value = name }, tool)
    tool.Parent = backpack
    return tool
end
local function section(model, id, parent, size, frame)
    local part = mk("Part", { Name = "WoodSection", Size = size, CFrame = frame, Anchored = true }, model)
    mk("IntValue", { Name = "ID", Value = id }, part)
    mk("IntValue", { Name = "ParentID", Value = parent }, part)
    return part
end
local health, taken = {}, {}
local function tree(class, at, high, thick, branches)
    local region = mk("Model", { Name = "TreeRegion" }, workspace)
    local model = mk("Model", { Name = "Model" })
    mk("StringValue", { Name = "TreeClass", Value = class }, model)
    mk("ObjectValue", { Name = "Owner" }, model)
    mk("BindableEvent", { Name = "CutEvent" }, model)
    section(model, 1, -1, Vector3.new(thick, high, thick), CFrame.new(at + Vector3.new(0, high / 2, 0)))
    for index = 1, branches do
        section(model, index + 1, 1, Vector3.new(1, 8, 1), CFrame.new(at + Vector3.new(0, high, 0)) * CFrame.Angles(0, index * 1.7, 0) * CFrame.Angles(0.8, 0, 0) * CFrame.new(0, 4, 0))
    end
    local leaves = mk("Model", { Name = "Leaves" }, model)
    mk("Part", { Name = "LeafPart", Size = Vector3.new(9, 5, 9), Position = at + Vector3.new(0, high + 5, 0), Anchored = true, Color = Color3.fromRGB(40, 120, 40) }, leaves)
    model.Parent = region
    health[model] = thick * 10
    return model
end
local big, middling, small = tree("Oak", Vector3.new(400, 0, 0), 30, 3, 8), tree("Oak", Vector3.new(0, 0, 500), 20, 2, 5), tree("Oak", Vector3.new(-300, 0, -300), 12, 1.5, 2)
local gold = tree("GoldSwampy", Vector3.new(300, 0, 300), 14, 2, 3)
local stump = tree("Oak", Vector3.new(60, 0, 60), 0.3, 2, 0)
local theirs = tree("Oak", Vector3.new(80, 0, 200), 60, 5, 9)
theirs.Owner.Value = mk("Folder", { Name = "Somebody" }, storage)
mk("Part", { Name = "Roof", Size = Vector3.new(14, 4.6, 7), Position = Vector3.new(0, 2.3, -12), Anchored = true }, mk("Model", { Name = "Mill" }, workspace.PlayerModels))
-- somebody's things beside the player: nothing may come down on them
mk("Part", { Name = "Parked", Size = Vector3.new(20, 2, 60), Position = Vector3.new(0, 1, -45), Anchored = false }, mk("Model", { Name = "Theirs" }, workspace.PlayerModels))

local root = SIM.player.Character.HumanoidRootPart
local human = SIM.player.Character:FindFirstChildOfClass("Humanoid")
local count = { swings = 0, fast = 0, far = 0, bare = 0, low = 1e9 }
local last = -9
local carried = nil
SIM.invoke.RemoteProxy = function(event, cut)
    local model = event and event.Parent
    if model and model.Parent == logs then
        return SIM.joint(model, cut)
    end
    if not (model and health[model]) or taken[model] then
        return
    end
    count.swings += 1
    if cut.tool.Parent ~= SIM.player.Character then
        count.bare += 1
        return
    elseif carried == cut.tool then -- in the hand while something was carried: it cuts nothing until it is drawn again
        return
    end
    local numbers = AXES[cut.tool.ToolName.Value]
    local special = numbers.SpecialTrees and numbers.SpecialTrees[model.TreeClass.Value] or numbers
    if os.clock() - last < special.SwingCooldown - 0.05 then
        count.fast += 1
    end
    last = os.clock()
    local lowest = model.WoodSection
    local at = (lowest.CFrame * CFrame.new(0, -lowest.Size.Y / 2 + cut.height, 0)).Position
    if (root.Position + Vector3.new(0, 1.5, 0) - at).Magnitude > numbers.Range then
        count.far += 1
        return
    end
    SIM.check("the axe hits with its own damage", cut.hitPoints == special.Damage)
    health[model] -= cut.hitPoints
    if health[model] > 0 then
        return
    end
    taken[model] = true
    count.low = math.min(count.low, cut.height)
    task.delay(0.05, function()
        local log = mk("Model", { Name = "Loose_" .. model.TreeClass.Value })
        mk("StringValue", { Name = "TreeClass", Value = model.TreeClass.Value }, log)
        mk("ObjectValue", { Name = "Owner", Value = SIM.player }, log)
        mk("BindableEvent", { Name = "CutEvent" }, log)
        for _, part in ipairs(model:GetChildren()) do
            if part:IsA("BasePart") then
                section(log, part.ID.Value, part.ParentID.Value, part.Size, part.CFrame)
            end
        end
        lowest.Size = Vector3.new(lowest.Size.X, cut.height, lowest.Size.Z)
        for _, part in ipairs(model:GetChildren()) do
            if part:IsA("BasePart") and part ~= lowest then
                part:Destroy()
            end
        end
        log.Parent = logs
    end)
end
local holder, path = nil, {}
SIM.invoke.ClientIsDragging = function(model)
    carried = SIM.player.Character:FindFirstChildOfClass("Tool")
    task.delay(0.04, function()
        local part = model:FindFirstChild("WoodSection") -- burnt meanwhile: nothing to hand over
        holder = part and (root.Position - part.Position).Magnitude < 17 and model or nil
        local mine = holder
        task.delay(1.75, function()
            if holder == mine then
                holder = nil
            end
        end)
    end)
end
isnetworkowner = function(part) -- a global here, else the script does not see it and works blind
    return holder ~= nil and part:IsDescendantOf(holder)
end
getgenv().isnetworkowner = isnetworkowner

-- the wood dropoff: about once a second it burns what lies in the furnace and pays 1 for each piece
local stats = SIM.player:FindFirstChild("leaderstats") or mk("Folder", { Name = "leaderstats" }, SIM.player)
local money = mk("IntValue", { Name = "Money", Value = 100 }, stats)
local store = mk("Model", { Name = "WoodRUs" }, mk("Folder", { Name = "Stores" }, workspace))
local furnace = mk("Model", { Name = "Furnace" }, store)
mk("Part", { Name = "BoundsA", Size = Vector3.one, Position = Vector3.new(-505, 4.7, 88), Anchored = true }, furnace)
mk("Part", { Name = "BoundsB", Size = Vector3.one, Position = Vector3.new(-495, -4.3, 79), Anchored = true }, furnace)
local burnt = {}
local STUCK = 0 -- times that a plank does not burn
task.spawn(function()
    while true do
        task.wait(0.8)
        for _, plank in ipairs(workspace.PlayerModels:GetChildren()) do -- planks go whole, $10 a cubic stud
            local part = plank.Name == "Plank" and plank:FindFirstChild("WoodSection")
            if part and math.abs(part.Position.X + 500) < 5 and math.abs(part.Position.Z - 83.5) < 5 and math.abs(part.Position.Y - 0.2) < 4.5 then
                if STUCK > 0 then
                    STUCK -= 1
                    part.CFrame = CFrame.new(-512, 1, 78)
                else
                    money.Value += math.floor(part.Size.X * part.Size.Y * part.Size.Z * 10)
                    plank:Destroy()
                end
            end
        end
        for _, log in ipairs(logs:GetChildren()) do
            local fed = 0
            for _, part in ipairs(log:GetChildren()) do
                if part:IsA("BasePart") and fed < 3 and math.abs(part.Position.X + 500) < 6 and math.abs(part.Position.Z - 83.5) < 6 and part.Position.Y < 8 then
                    burnt[log.Name] = (burnt[log.Name] or 0) + 1
                    money.Value += 1
                    fed += 1
                    part:Destroy()
                end
            end
            if fed > 0 then -- the rest snaps off: logs of their own beside the furnace (live)
                for index, part in ipairs(log:GetChildren()) do
                    if part:IsA("BasePart") then
                        local piece = mk("Model", { Name = log.Name }, logs)
                        mk("ObjectValue", { Name = "Owner", Value = log.Owner.Value }, piece)
                        mk("StringValue", { Name = "TreeClass", Value = log.TreeClass.Value }, piece)
                        part.Parent = piece
                        part.Name = "WoodSection"
                        part.CFrame = CFrame.new(-512 - index % 4 * 3, 1, 78 + index * 1.5)
                    end
                end
            end
            if not log:FindFirstChild("WoodSection") then
                log:Destroy()
            end
        end
    end
end)

FILESYS["ToTHub/lumber-tycoon.json"] = game:GetService("HttpService"):JSONEncode({ ["ui.autoupdate"] = false, ["wood.amount"] = 2 })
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
local cutter, set = hub.Woodcutter, hub.Config.set
local tab = hub.Window.TabsByName.Wood
tab:Select()
SIM.run(1)
local function button(text)
    for _, object in ipairs(tab.Frame:GetDescendants()) do
        if object:IsA("TextButton") and object.Text == text or object:IsA("TextLabel") and object.Text == text and object.Parent:IsA("TextButton") then
            return object:IsA("TextButton") and object or object.Parent
        end
    end
    return nil
end
local function label(text)
    for _, object in ipairs(tab.Frame:GetDescendants()) do
        if object:IsA("TextLabel") and object.Text:find(text, 1, true) then
            return object.Text
        end
    end
    return nil
end
local view = tab.Frame:FindFirstChild("TreeView", true)
SIM.check("a model of the tree is shown", view and view.CurrentCamera and view:FindFirstChild("Tree") and #view.Tree:GetChildren() >= 3)
local before = view.CurrentCamera.CFrame
SIM.run(0.5)
SIM.check("and turns", view.CurrentCamera.CFrame ~= before)
SIM.check("stumps and other people's trees do not count: " .. tostring(label("in the game,")), label("3 in the game,") ~= nil)
SIM.check("no axe: " .. tostring(label("axe")), label("but you have no axe with you") ~= nil)
SIM.press(button("Get Trees"), TOUCH)
SIM.run(0.5)
SIM.check("nothing starts without one", not cutter.running())
axe("Hatchet")
local many = axe("Many")
axe("Swamp")
SIM.run(5)
SIM.check("the axe is named: " .. tostring(label("cut with")), label("cut with your Many Axe") ~= nil)
if PICTURE then
    SIM.snap("wood")
end
for _, object in ipairs(tab.Frame:GetDescendants()) do
    if object:IsA("TextLabel") and object.Text ~= "" and not object.TextFits and not object.TextWrapped then
        SIM.check("cut off: " .. object.Text, false)
    end
end

-- two oaks. The grip of a tool put away just now is still there
mk("Weld", { Name = "RightGrip", Part0 = root, Part1 = mk("Part", { Name = "Handle", Size = Vector3.one }, many) }, root)
local highest = 0
local watching = game:GetService("RunService").Heartbeat:Connect(function()
    highest = math.max(highest, root.Position.Y)
end)
SIM.press(button("Get Trees"), TOUCH)
SIM.run(1)
SIM.check("it runs, the button stops it", cutter.running() and button("Stop") ~= nil)
SIM.check("the player walks on as a phantom", workspace:FindFirstChild("ToTPhantom") ~= nil)
SIM.check("that hangs on nothing of the real character", workspace.ToTPhantom:FindFirstChild("RightGrip", true) == nil)
do -- something ties it to the real one later on: cut off, and back where it was
    local own = workspace.ToTPhantom.HumanoidRootPart
    local was = own.Position
    local rope = mk("Weld", { Name = "Rope", Part0 = own, Part1 = root }, root)
    own.CFrame = root.CFrame + Vector3.new(0, 200, 0)
    SIM.run(0.1)
    SIM.check(("tied to the real one it gets loose (%.1f studs off)"):format((own.Position - was).Magnitude), rope.Parent == nil and (own.Position - was).Magnitude < 3)
end
local gift = mk("Model", { Name = "White" }, workspace.PlayerModels)
gift.PrimaryPart = mk("Part", { Name = "Main", Size = Vector3.one, Position = Vector3.new(15, 0.5, 15) }, gift)
mk("ObjectValue", { Name = "Owner", Value = SIM.player }, gift)
local moved, why = hub.Organiser.place(hub.Organiser.plan({ gift }, 1, 1), CFrame.new(20, 0, 20))
SIM.check("nothing else takes the character: " .. tostring(why), moved == false and why:find("busy", 1, true) ~= nil)
gift:Destroy()
local began = os.clock()
SIM.runUntil(function()
    return not cutter.running()
end, 60)
SIM.run(1)
SIM.check(("two trees in %.1f s: %s"):format(os.clock() - began, cutter.state.text), cutter.state.done == 2 and cutter.state.text == "Done")
SIM.check("the biggest that are nobody's, at the root", taken[big] and taken[middling] and not taken[small] and not taken[theirs] and count.low == 0.3)
SIM.check(("%d swings: none too fast (%d), too far (%d) or without the axe in hand (%d)"):format(count.swings, count.fast, count.far, count.bare), count.fast + count.far + count.bare == 0)
local least, most, clear = 1e9, 0, true
for _, log in ipairs(logs:GetChildren()) do
    for _, part in ipairs(log:GetChildren()) do
        if part:IsA("BasePart") then
            local p = part.Position
            least, most = math.min(least, p.Magnitude), math.max(most, p.Magnitude)
            if p.Y <= 0 or math.abs(p.X) < 12 and math.abs(p.Z + 45) < 32 then
                SIM.print("WRONG", log.Name, part.ID.Value, p, part.Size)
            end
            clear = clear and p.Y > 0 and not (math.abs(p.X) < 12 and math.abs(p.Z + 45) < 32)
        end
    end
end
SIM.check(("they lie near the player (%.0f to %.0f studs), all above the ground and not on what is parked there"):format(least, most), #logs:GetChildren() == 2 and least > 4 and most < 90 and clear)
local a, b = logs:GetChildren()[1], logs:GetChildren()[2]
local apart = true
for _, p in ipairs(a:GetChildren()) do
    for _, q in ipairs(b:GetChildren()) do
        apart = apart and not (p:IsA("BasePart") and q:IsA("BasePart") and (p.Position - q.Position).Magnitude < 1)
    end
end
SIM.check("not in each other", apart)
SIM.check(("far trips go over things (%.0f studs up)"):format(highest), highest > 80)
SIM.check("the character is back, hands empty, no phantom", (root.Position - Vector3.new(0, 3, 0)).Magnitude < 4 and many.Parent == backpack and not workspace:FindFirstChild("ToTPhantom"))
watching:Disconnect()

-- selling
local function boards()
    local models, theirs2, mine = workspace.PlayerModels, mk("Player", { Name = "Else" }), {}
    local function wood(name, at, size, owner, fixed, class)
        local model = mk("Model", { Name = name })
        section(model, 1, -1, size, CFrame.new(at)).Anchored = fixed == true
        mk("StringValue", { Name = "TreeClass", Value = class or "Generic" }, model)
        mk("ObjectValue", { Name = "Owner", Value = owner }, model)
        model.Parent = models
        return model
    end
    for index = 0, 13 do
        mine[index + 1] = wood("Plank", Vector3.new(30 + index % 7 * 5, 0.8, 30 + index // 7 * 9), Vector3.new(2.4, 3 + index % 3, 1.6), SIM.player)
    end
    local birch = wood("Plank", Vector3.new(80, 0.8, 30), Vector3.new(2, 12, 1), SIM.player, false, "Birch") -- longer than the furnace
    local other = wood("Plank", Vector3.new(90, 0.8, 30), Vector3.new(2, 4, 1), theirs2)
    local sign = wood("PropertySoldSign", Vector3.new(95, 0.8, 30), Vector3.new(2, 4, 1), SIM.player, false, "Sign")
    local wall = wood("Plank", Vector3.new(100, 0.8, 30), Vector3.new(2, 4, 1), SIM.player, true)
    local camera, select, seller = workspace.CurrentCamera, hub.TreeSelect, hub.WoodSeller
    local function press(model)
        local part = model.WoodSection
        camera.CFrame = CFrame.lookAt(part.Position + Vector3.new(0, 60, 1), part.Position)
        SIM.run(0.1)
        local at = camera:WorldToScreenPoint(part.Position)
        SIM.click(at.X, at.Y, TOUCH)
        SIM.run(0.4)
    end
    camera.CameraType = Enum.CameraType.Scriptable
    set("wood.select", true)
    set("wood.mode", "Single")
    SIM.run(0.4)
    local panel = hub.Window.Hud:FindFirstChild("WoodPanel", true)
    press(other)
    press(sign)
    press(wall)
    SIM.check("not somebody else's, not the sign, not a wall", select.count() == 0)
    press(mine[1])
    SIM.check("a plank is picked: " .. panel.Title.Text, select.count() == 1 and panel.Title.Text == "1 plank selected")
    set("wood.mode", "Group")
    press(mine[2])
    SIM.check("Group: the planks of that wood: " .. panel.Title.Text, select.count() == 14 and panel.Title.TextFits)
    local before, began = money.Value, os.clock()
    STUCK = 1
    SIM.press(panel.Choose.Sell, TOUCH)
    SIM.runUntil(function()
        return not seller.running()
    end, 60)
    local state = seller.state
    SIM.print(("RESULT planks: %d of %d in %.1f s for $%d: %s"):format(state.done, state.total, os.clock() - began, state.spent, state.text))
    SIM.check("all sold, the one that missed as well", state.done == 14 and state.text == "Done" and state.spent == money.Value - before and math.abs(state.spent - 2.4 * 1.6 * 10 * (3 * 5 + 4 * 5 + 5 * 4)) < 14)
    SIM.check("quickly", os.clock() - began < 9)
    SIM.check("birch and the others stay", birch.Parent and other.Parent and sign.Parent and wall.Parent and select.count() == 0)
    set("wood.select", false)
    hub.Window:SetVisible(true)
    SIM.run(0.5)
    local all = button("Sell All Planks")
        SIM.press(all, TOUCH)
    SIM.run(0.5)
    SIM.check("one press sells nothing", not seller.running() and birch.Parent == models)
    SIM.press(button("Press again to sell them all") or all, TOUCH)
    SIM.runUntil(function()
        return not seller.running() and not birch.Parent
    end, 20)
    SIM.check("the second does, a long one too: " .. seller.state.text, not birch.Parent and other.Parent == models and wall.Parent == models and sign.Parent == models)
    set("wood.mode", "Single")
    for _, model in ipairs({ other, wall, sign }) do
        model:Destroy()
    end
end
boards()

local function trade()
    local somebodys = logs:GetChildren()[1]:Clone()
    somebodys.Owner.Value = theirs.Owner.Value
    somebodys:PivotTo(CFrame.new(60, 10, 60))
    somebodys.Parent = logs
    local camera, select = workspace.CurrentCamera, hub.TreeSelect
    camera.CameraType = Enum.CameraType.Scriptable
    local function press(model)
        local part = model.WoodSection
        camera.CFrame = CFrame.lookAt(part.Position + Vector3.new(0, 60, 1), part.Position)
        SIM.run(0.1)
        local at = camera:WorldToScreenPoint(part.Position)
        SIM.click(at.X, at.Y, TOUCH)
        SIM.run(0.4)
    end
    set("wood.select", true)
    SIM.run(0.4)
    local panel = hub.Window.Hud:FindFirstChild("WoodPanel", true)
    SIM.check("Select Trees closes the window and shows the panel: " .. panel.Title.Text, panel.Visible and not hub.Window.Visible and SIM.player:GetMouse().TargetFilter == workspace)
    press(a)
    SIM.check("one pressed: " .. panel.Title.Text, select.count() == 1 and select.list()[1] == a)
    if PICTURE then
        SIM.snap("selltrees")
    end
    press(a)
    SIM.check("pressed again: not any more", select.count() == 0)
    press(somebodys)
    SIM.check("nobody else's", select.count() == 0)
    SIM.press(panel.Choose.Group, TOUCH)
    SIM.run(0.2)
    press(b)
    SIM.check("Group: all of that kind that are the player's (" .. select.count() .. ")", select.count() == 2)
    SIM.press(panel.Choose.Deselect, TOUCH)
    SIM.run(0.2)
    SIM.check("Deselect All", select.count() == 0)
    press(b)
    local before, pieces = money.Value, #a:GetChildren() + #b:GetChildren() - 6
    SIM.press(panel.Choose.Sell, TOUCH)
    SIM.run(0.5)
    SIM.check("selling, with a Stop: " .. panel.Title.Text, hub.WoodSeller.running() and panel.Selling.Visible and workspace:FindFirstChild("ToTPhantom") ~= nil)
    local began = os.clock()
    SIM.runUntil(function()
        return not hub.WoodSeller.running()
    end, 90)
    local state = hub.WoodSeller.state
    SIM.check(("sold %d of %d in %.1f s for $%d: %s"):format(state.done, state.total, os.clock() - began, state.spent, state.text),
        state.done == 2 and state.text == "Done" and state.spent == money.Value - before and state.spent == pieces and not a.Parent and not b.Parent)
    local left = 0
    for _, log in ipairs(logs:GetChildren()) do
        if log.Owner.Value == SIM.player and (log.WoodSection.Position - Vector3.new(-500, 0, 83)).Magnitude < 60 then
            left += 1
        end
    end
    SIM.check("no snapped off pieces are left beside the furnace (" .. left .. ")", left == 0)
    SIM.check("nobody else's wood was sold", somebodys.Parent == logs)
    SIM.check("nothing is selected any more, the character is back", select.count() == 0 and (root.Position - Vector3.new(0, 3, 0)).Magnitude < 4)
    set("wood.select", false)
    SIM.run(0.3)
    SIM.check("off: no panel, no filter", not panel.Visible and SIM.player:GetMouse().TargetFilter == nil)
    hub.Window:SetVisible(true)
    tab:Select()
    camera.CameraType = Enum.CameraType.Custom
    SIM.run(1)
end
trade()

-- dismembering and the sawmill
local function lumber()
    local made, joints, wrong = 0, 0, 0
    local function log(from, list)
        local model = mk("Model", { Name = from.Name })
        mk("StringValue", { Name = "TreeClass", Value = from.TreeClass.Value }, model)
        mk("ObjectValue", { Name = "Owner", Value = SIM.player }, model)
        mk("BindableEvent", { Name = "CutEvent" }, model)
        for _, part in ipairs(list) do
            part.Parent = model
        end
        model.Parent = logs
        return model
    end
    function SIM.joint(model, cut) -- one hit is enough; the piece keeps its lower end, what is over the cut comes off with all that hangs on it
        local numbers = AXES[cut.tool.ToolName.Value]
        if cut.tool.Parent ~= SIM.player.Character or carried == cut.tool then
            wrong += 1
            return
        end
        if os.clock() - last < numbers.SwingCooldown - 0.05 then
            count.fast += 1
        end
        last = os.clock()
        local byId, hit = {}, nil
        for _, part in ipairs(model:GetChildren()) do
            if part:IsA("BasePart") then
                byId[part.ID.Value] = part
                hit = part.ID.Value == cut.sectionId and part or hit
            end
        end
        if not hit or cut.height < 0.3 or (root.Position - (hit.CFrame * CFrame.new(0, cut.height - hit.Size.Y / 2, 0)).Position).Magnitude > numbers.Range then
            wrong += 1
            return
        end
        joints += 1
        count.cutAt = os.clock()
        task.delay(0.05, function()
            local long, frame = hit.Size.Y, hit.CFrame
            local upper = section(model, hit.ID.Value, hit.ParentID.Value, Vector3.new(hit.Size.X, long - cut.height, hit.Size.Z), frame * CFrame.new(0, cut.height / 2, 0))
            hit.Size = Vector3.new(hit.Size.X, cut.height, hit.Size.Z)
            hit.CFrame = frame * CFrame.new(0, (cut.height - long) / 2, 0)
            local off = { upper }
            for id, part in pairs(byId) do
                local above = part.ParentID.Value
                while byId[above] and above ~= hit.ID.Value do
                    above = byId[above].ParentID.Value
                end
                if part ~= hit and above == hit.ID.Value then
                    table.insert(off, part)
                end
            end
            log(model, off)
        end)
    end
    SIM.mouths, SIM.fed = {}, {}
    local function mill(id, at, length, thick)
        local model = mk("Model", { Name = id })
        mk("StringValue", { Name = "ItemName", Value = id }, model)
        mk("StringValue", { Name = "Type", Value = "Structure" }, model)
        mk("ObjectValue", { Name = "Owner", Value = SIM.player }, model)
        local main = mk("Part", { Name = "Main", Size = Vector3.new(16, 0.2, 8), Position = at, Anchored = true }, model)
        local gui = mk("SurfaceGui", {}, mk("Part", { Name = "Info", Position = at, Anchored = true }, model))
        mk("TextLabel", { Name = "MaxLength", Text = tostring(length) }, gui)
        mk("TextLabel", { Name = "MaxThick", Text = tostring(thick) }, gui)
        local rollers = mk("Model", { Name = "Conveyor" }, model)
        for x = -7.7, 7.8, 0.5 do
            mk("Part", { Name = "Conveyor", Size = Vector3.new(0.4, 6.4, 0.4), Position = at + Vector3.new(x, 1.7, 0), Anchored = true }, rollers)
        end
        model.Parent = workspace.PlayerModels
        mk("StringValue", { Name = "ItemName", Value = id == "Sawmill2" and "Fair Sawmill" or "Sawmax 02" }, mk("Folder", { Name = id }, info))
        local inside, since = nil, 0
        local function mouth()
            local here = 0
            for _, plank in ipairs(workspace.PlayerModels:GetChildren()) do
                local part = plank.Name == "Plank" and plank:FindFirstChild("WoodSection")
                here += part and (part.Position - at - Vector3.new(11, 2, 0)).Magnitude < 4 and 1 or 0
            end
            return here
        end
        SIM.mouths[id] = mouth
        task.spawn(function()
            while model.Parent do
                task.wait(0.1)
                if mouth() > 1 then -- jammed
                    since = os.clock()
                    continue
                end
                for _, piece in ipairs(logs:GetChildren()) do
                    local real, number = nil, 0
                    for _, part in ipairs(piece:GetChildren()) do
                        if part:IsA("BasePart") and part.Size.Y > 0.5 then
                            real, number = part, number + 1
                        end
                    end
                    local off = real and real.Position - main.Position
                    if off and math.abs(off.X) < 7 and math.abs(off.Z) < 2 and math.abs(off.Y) < 5 then
                        if inside ~= piece then
                            wrong += inside and inside.Parent and 1 or 0
                            inside, since = piece, os.clock()
                        elseif math.abs(off.X + real.Size.Y / 2 - 5.2) < 0.6 then
                            if number == 1 and real.Size.Y <= length and real.Size.X <= thick and math.abs(real.CFrame.UpVector.X) > 0.99 then
                                made += 1
                                SIM.fed[id] = (SIM.fed[id] or 0) + 1
                                local plank = mk("Model", { Name = "Plank" })
                                mk("ObjectValue", { Name = "Owner", Value = SIM.player }, plank)
                                mk("Part", { Name = "WoodSection", Size = Vector3.new(2.4, real.Size.Y * 0.6, 1.6), CFrame = CFrame.new(at + Vector3.new(11, 2, 0)), Anchored = true }, plank)
                                plank.Parent = workspace.PlayerModels
                                piece:Destroy()
                            else
                                wrong += 1
                            end
                            inside = nil
                        end
                    end
                end
            end
        end)
        return model
    end
    mill("Sawmill4", Vector3.new(-200, 0, 60), 10, 2.6)
    mill("Sawmill2", Vector3.new(-200, 0, 100), 10, 1.6)
    local function cutTree(at) -- a trunk of 14 studs with three branches, one of them with two twigs
        local model = mk("Model", { Name = "Loose_Oak" })
        mk("StringValue", { Name = "TreeClass", Value = "Oak" }, model)
        mk("ObjectValue", { Name = "Owner", Value = SIM.player }, model)
        mk("BindableEvent", { Name = "CutEvent" }, model)
        section(model, 1, -1, Vector3.new(2, 14, 2), CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2))
        for index = 2, 4 do
            section(model, index, 1, Vector3.new(1.2, 8, 1.2), CFrame.new(at + Vector3.new(-11, 0, (index - 3) * 5)) * CFrame.Angles(0, 0, math.pi / 2))
        end
        for index = 5, 6 do
            section(model, index, 3, Vector3.new(0.8, 6, 0.8), CFrame.new(at + Vector3.new(-18, 0, (index - 5.5) * 5)) * CFrame.Angles(0, 0, math.pi / 2))
        end
        model.Parent = logs
        return model
    end
    local function own()
        local real, most, long = 0, 0, 0
        for _, model in ipairs(logs:GetChildren()) do
            if model.Owner.Value == SIM.player then
                local here = 0
                for _, part in ipairs(model:GetChildren()) do
                    if part:IsA("BasePart") and part.Size.Y > 0.5 then
                        here += 1
                        long = math.max(long, part.Size.Y)
                    end
                end
                real += here
                most = math.max(most, here)
            end
        end
        return real, most, long
    end
    local function wait()
        local began = os.clock()
        SIM.runUntil(function()
            return not hub.WoodWorker.running()
        end, 90)
        return os.clock() - began
    end
    for _, model in ipairs(logs:GetChildren()) do
        if model.Owner.Value == SIM.player then
            model:Destroy()
        end
    end
    SIM.run(5)
    SIM.check("all sawmills are chosen at first: " .. hub.Config.get("wood.mill"), hub.Config.get("wood.mill") == "All, by size" and label("2 sawmills, each piece goes to the smallest that takes it") ~= nil)
    set("wood.mill", "Fair Sawmill")
    SIM.run(0.5)
    SIM.check("one of them", label("Takes pieces up to 10 long and 1.6 thick") ~= nil)
    if PICTURE then
        SIM.snap("sawmill")
    end
    hub.TreeSelect.add({ cutTree(Vector3.new(60, 2, 0)) })
    set("wood.select", true)
    SIM.run(0.4)
    local panel = hub.Window.Hud:FindFirstChild("WoodPanel", true)
    if PICTURE then
        SIM.snap("woodpanel")
    end
    SIM.press(panel.Choose.Saw, TOUCH)
    SIM.run(1)
    wait()
    SIM.check("a whole tree does not go into the sawmill: " .. hub.WoodWorker.state.text, made == 0 and hub.WoodWorker.state.text:find("branches") ~= nil and (own()) == 6)
    SIM.press(panel.Choose.Dismember, TOUCH)
    SIM.run(1)
    SIM.check("dismembering, with a Stop: " .. panel.Title.Text, panel.Selling.Visible and hub.WoodWorker.running())
    SIM.runUntil(function() -- stopped the moment a cut goes out
        return count.cutAt and os.clock() - count.cutAt < 0.03
    end, 9)
    hub.WoodWorker.stop()
    wait()
    local loose = 0
    for _, model in ipairs(logs:GetChildren()) do
        loose += model.Owner.Value == SIM.player and 1 or 0
    end
    SIM.check(("stopped during a cut: all %d logs are selected (%d)"):format(loose, hub.TreeSelect.count()), loose > 1 and loose == hub.TreeSelect.count())
    SIM.press(panel.Choose.Dismember, TOUCH)
    SIM.run(1)
    local took = wait()
    local real, most, long = own()
    SIM.check(("dismembered in %.1f s: %d cuts, %d pieces, %d together at most, %.1f long at most; %s"):format(took, joints, real, most, long, hub.WoodWorker.state.text),
        joints == 5 and real == 6 and most == 1 and long == 14 and hub.WoodWorker.state.text == "Done" and hub.WoodWorker.state.done < 5)
    SIM.check("its pieces are selected (" .. hub.TreeSelect.count() .. ")", hub.TreeSelect.count() == 6)
    SIM.press(panel.Choose.Saw, TOUCH)
    SIM.run(0.5)
    took = wait()
    SIM.check(("sawn in %.1f s: %d pieces, the trunk stays: %s"):format(took, made, hub.WoodWorker.state.text), made == 5 and (own()) == 1 and hub.WoodWorker.state.text:find("1 too thick") ~= nil)
    set("wood.mill", "All, by size")
    hub.TreeSelect.add({ cutTree(Vector3.new(60, 2, 0)) })
    SIM.press(panel.Choose.Both, TOUCH)
    SIM.run(0.5)
    took = wait()
    SIM.check(("both at once in %.1f s: %d pieces, %s"):format(took, made, hub.WoodWorker.state.text), made == 14 and (own()) == 0 and hub.WoodWorker.state.text == "Done" and hub.WoodWorker.state.done == 9)
    SIM.check(("thin pieces in the small one (%d), the trunks in the big one (%d)"):format(SIM.fed.Sawmill2, SIM.fed.Sawmill4 or 0), SIM.fed.Sawmill2 == 10 and SIM.fed.Sawmill4 == 4)
    local boxes, near, crossing = {}, 0, 0
    for _, plank in ipairs(workspace.PlayerModels:GetChildren()) do
        if plank.Name == "Plank" then
            local part = plank.WoodSection
            near += (part.Position - root.Position).Magnitude < 45 and part.Position.Y < 9 and part.Position.Y > 0.7 and math.abs(part.CFrame.UpVector.Y) < 0.01 and 1 or 0
            for _, other in ipairs(boxes) do
                local off = other.CFrame:PointToObjectSpace(part.Position)
                crossing += math.abs(off.X) < 2.3 and math.abs(off.Z) < 1.5 and math.abs(off.Y) < (part.Size.Y + other.Size.Y) / 2 - 0.05 and 1 or 0
            end
            table.insert(boxes, part)
        end
    end
    SIM.check(("%d planks, %d stacked beside the player, %d in each other, mouths %d and %d"):format(#boxes, near, crossing, SIM.mouths.Sawmill2(), SIM.mouths.Sawmill4()),
        #boxes == 14 and near == 14 and crossing == 0 and SIM.mouths.Sawmill2() + SIM.mouths.Sawmill4() == 0)
    SIM.check("nothing wrong on the way (" .. wrong .. "), never faster than the axe (" .. count.fast .. ")", wrong == 0 and count.fast == 0)
    SIM.run(1.5) -- here the two bodies stand on each other for a moment
    SIM.check("the character is back at " .. tostring(root.Position) .. ", in its hands " .. tostring(SIM.player.Character:FindFirstChildOfClass("Tool")), (root.Position - Vector3.new(0, 3, 0)).Magnitude < 4 and not SIM.player.Character:FindFirstChildOfClass("Tool"))
    set("wood.select", false)
    hub.Window:SetVisible(true)
    tab:Select()
    SIM.run(1)
end
lumber()

-- stopping, and too little room
set("wood.tree", "Gold")
set("wood.amount", 5)
SIM.run(1)
SIM.press(button("Get Trees"), TOUCH)
SIM.run(0.3)
SIM.press(button("Stop"), TOUCH)
SIM.runUntil(function()
    return not cutter.running()
end, 10)
SIM.run(0.5)
SIM.check("Stop: " .. cutter.state.text, not cutter.running() and cutter.state.text == "Stopped" and (root.Position - Vector3.new(0, 3, 0)).Magnitude < 4)
SIM.press(button("Get Trees"), TOUCH)
SIM.runUntil(function()
    return not cutter.running()
end, 40)
SIM.check("one of five, then: " .. cutter.state.text, cutter.state.done == 1 and cutter.state.text == "No more of them are standing" and taken[gold])
set("wood.tree", "Oak")
set("wood.amount", 1)
mk("Part", { Name = "Roof", Size = Vector3.new(600, 1, 600), Position = Vector3.new(0, 8, 0), Anchored = true }, workspace)
SIM.run(1)
SIM.press(button("Get Tree"), TOUCH)
SIM.runUntil(function()
    return not cutter.running()
end, 40)
SIM.check("no room: " .. cutter.state.text, cutter.state.done == 0 and cutter.state.text:find("free ground", 1, true) ~= nil and not taken[small])
hub.Stop()
SIM.run(0.5)
SIM.check("closing leaves nothing", workspace:FindFirstChild("ToTPhantom") == nil and not SIM.guis():find("ToTLumber"))
SIM.report()
