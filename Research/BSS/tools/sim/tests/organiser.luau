-- The Items tab of the Lumber Tycoon 2 script: selecting with a mouse or a finger, rows on the ground, filling a truck. The truck is the game's pickup, part
-- for part as read live on 2026-12-26; the server hands over one thing at a time, near the character only, as measured there.
--   TOUCH = true     a finger: the panel's buttons, and a press to say where
--   PICTURE = true   snapshots
local mk = SIM.w.mk
SIM.lens = true
recOf(game).p.PlaceId = 13822889
recOf(game:GetService("Lighting")).p.ClockTime = 14.5
for _, object in ipairs(workspace:GetChildren()) do -- the bees' map is hilly
    if (object:IsA("Folder") or object:IsA("Model") or object:IsA("BasePart")) and object ~= SIM.player.Character and not object:IsA("Terrain") then
        object:Destroy()
    end
end
mk("Part", { Name = "Flat", Size = Vector3.new(1000, 4, 1000), Position = Vector3.new(0, -2, 0), Anchored = true }, workspace)
local models = mk("Folder", { Name = "PlayerModels" }, workspace)
local interaction = mk("Folder", { Name = "Interaction" }, game:GetService("ReplicatedStorage"))
mk("RemoteEvent", { Name = "ClientIsDragging" }, interaction)
local stats = SIM.player:FindFirstChild("leaderstats") or mk("Folder", { Name = "leaderstats" }, SIM.player)
mk("IntValue", { Name = "Money", Value = 20 }, stats)

local PICKUP = { -- size, place and turn (degrees) of its solid parts, round its main part
    { 2, 1, 2, 1.9, 1, 0.1, 0, 0, 0 }, { 8.2, 1, 5, 0, 0, 0, 0, 0, 0 }, { 2, 1, 2, -1.9, 1, 0.1, 0, 0, 0 }, { 2.6, 3.2, 3.2, -4.3, -0.2, 14.9, 0, 0, -179 }, { 2.6, 3.2, 3.2, 4.3, -0.2, 14.9, 0, 179, 179 },
    { 5.4, 1.2, 1, 0, 1.1, -6.8, 0, 0, 0 }, { 8.2, 2.2, 0.2, 0, 0.6, -7.4, 0, 0, 0 }, { 0.4, 2.2, 0.2, 3.9, 0.6, -7.6, 0, 0, 0 }, { 0.4, 2.2, 0.2, -3.9, 0.6, -7.6, 0, 0, 0 }, { 7.4, 0.4, 0.2, 0, -0.3, -7.6, 0, 0, 0 },
    { 7.4, 0.4, 0.2, 0, 1.5, -7.6, 0, 0, 0 }, { 0.2, 1.4, 0.2, 1.8, 0.6, -7.6, 0, 0, 0 }, { 0.2, 1.4, 0.2, -2, 0.6, -7.6, 0, 0, 0 }, { 3.6, 0.4, 2.4, 4.9, 1.7, 14.9, -90, 89, 0 }, { 8.2, 0.4, 0.6, 0, 2.3, -2, 0, 0, 0 },
    { 0.2, 0.4, 5, -4.2, 0.3, 0, 0, 0, 0 }, { 0.2, 0.4, 5, 4.2, 0.3, 0, 0, 0, 0 }, { 8.2, 5.4, 0.4, 0, 3.2, 2.3, 0, 0, 0 }, { 2, 1.4, 5.4, -3.4, 1.5, -5, 0, 179, 90 }, { 5.4, 0.8, 5.4, 0, 2.1, -5, 0, 0, 0 },
    { 2, 1.4, 5.4, 3.4, 1.5, -5, 0, 179, 90 }, { 0.2, 2.4, 11, -4.8, 1.7, 7.6, 0, 0, 0 }, { 0.4, 5.4, 0.4, 3.9, 3.2, 1.9, 0, 0, 0 }, { 0.2, 1.6, 0.6, -4, 1.3, -2, 0, 0, 0 }, { 0.2, 1.6, 0.6, 4, 1.3, -2, 0, 0, 0 },
    { 0.4, 5.4, 0.4, -3.9, 3.2, 1.9, 0, 0, 0 }, { 0.6, 2.4, 0.4, -4.4, 1.7, 2.3, 0, 0, 0 }, { 0.2, 2.4, 3.6, -4.8, 1.7, 18.5, 0, 0, 0 }, { 0.2, 2.4, 11, 4.8, 1.7, 7.6, 0, 0, 0 }, { 0.2, 2.4, 3.6, 4.8, 1.7, 18.5, 0, 0, 0 },
    { 11, 0.2, 2.4, -5, 1.7, 7.6, -90, 89, 0 }, { 3.6, 0.2, 2.4, -5, 1.7, 18.5, -90, 89, 0 }, { 3.6, 0.2, 2.4, 5, 1.7, 18.5, -90, -90, 0 }, { 11, 0.2, 2.4, 5, 1.7, 7.6, -90, -90, 0 }, { 0.6, 2.4, 0.4, 4.4, 1.7, 2.3, 0, 0, 0 },
    { 2, 0.2, 3.4, 4, 1.5, 0, 0, 0, -90 }, { 3, 0.2, 3.4, 4, 4, 0, 0, 179, 90 }, { 3.6, 0.4, 2.4, -4.9, 1.7, 14.9, -90, -90, 0 }, { 9.4, 2.2, 0.2, 0, 1.6, 20.4, 0, 0, 0 }, { 9.4, 0.2, 0.2, 0, 2.8, 20.4, 0, 0, 0 },
    { 2, 0.2, 3.4, -5.7, 1.5, -1.7, 0, -89, -90 }, { 3, 0.2, 3.4, -5.7, 4, -1.7, 0, 90, 90 }, { 0.4, 0.4, 2.4, 4.9, 1.7, 20.5, -90, -90, 0 }, { 0.4, 0.4, 2.4, -4.9, 1.7, 20.5, -90, 179, 0 }, { 0.5, 0.5, 0.5, 0, -0.2, 21.1, 0, 0, 0 },
    { 1.6, 3.2, 3.2, 4.3, -0.3, -4.4, 0, 179, 179 }, { 1.6, 3.2, 3.2, -4.3, -0.3, -4.4, 0, 0, -179 }, { 0.3, 0.2, 0.3, 0, -0.4, 21.1, 0, 0, 0 }, { 0.6, 1.2, 0.4, 0, -0.7, 20.7, -90, 179, 0 }, { 5.4, 1.2, 17.6, 0, 0.1, 11.3, 0, 0, 0 },
    { 2, 0.2, 10.6, 3.7, 0.6, 7.8, 0, 0, 0 }, { 5.4, 0.2, 0.2, 0, 0.6, 20.2, 0, 0, 0 }, { 1, 0.2, 1, 2.8, 0.6, -7.6, -90, 0, 0 }, { 8.2, 1, 1, 0, 0, -6.8, 0, 179, 0 }, { 1.2, 0.2, 1, -2.9, 0.6, -7.6, -90, 0, 0 },
    { 2, 0.2, 10.6, -3.7, 0.6, 7.8, 0, 0, 0 }, { 2, 0.2, 3.6, -3.7, 0.6, 18.5, 0, 0, 0 }, { 2, 0.2, 3.6, 3.7, 0.6, 18.5, 0, 0, 0 }, { 3.8, 2.3, 1.3, 3.8, 1.4, 14.9, -90, 89, 0 }, { 9.4, 0.2, 1.2, 0, 0.4, 19.7, 0, 0, 0 },
    { 3.6, 1.4, 0.2, -0.1, 0.6, -7.6, 0, 0, 0 }, { 3.8, 2.3, 1.3, -3.7, 1.4, 14.9, -90, -90, 0 }, { 3.4, 0.4, 1, 0, -0.7, 19.6, 0, 0, 0 }, { 9.4, 0.2, 0.2, 0, 0.4, 20.4, -90, 179, 0 },
}
local function owned(model, owner)
    mk("ObjectValue", { Name = "Owner", Value = owner }, model)
end
local function truck(name, at)
    local model = mk("Model", { Name = name })
    for index, row in ipairs(PICKUP) do
        local main = row[1] == 8.2 and row[2] == 1 and row[3] == 5
        local part = mk("Part", { Name = main and "Main" or "Part" .. index, Size = Vector3.new(row[1], row[2], row[3]), Anchored = false }, model)
        part.CFrame = at * CFrame.new(row[4], row[5], row[6]) * CFrame.fromOrientation(math.rad(row[7]), math.rad(row[8]), math.rad(row[9]))
        if main then
            model.PrimaryPart = part
        end
    end
    mk("VehicleSeat", { Name = "DriveSeat", Size = Vector3.new(2, 1, 2), CFrame = at * CFrame.new(-1.9, 1, 0.1) }, model)
    mk("StringValue", { Name = "Type", Value = "Vehicle" }, model)
    owned(model, SIM.player)
    model.Parent = models
    return model
end
local real = {} -- where the server has it
local function item(name, size, frame, owner)
    local model = mk("Model", { Name = name })
    model.PrimaryPart = mk("Part", { Name = "Main", CFrame = frame, Size = size, Anchored = false }, model)
    mk("StringValue", { Name = "Type", Value = "Gift" }, model)
    mk("StringValue", { Name = "ItemName", Value = name }, model)
    owned(model, owner or SIM.player)
    model.Parent = models
    real[model] = frame
    return model
end
local SMALL, BIG, AXE = Vector3.one * 1.5, Vector3.one * 3, Vector3.new(0.8, 2.6, 1.4)
local dice = Random.new(7)
local function messy(name, size, from, to, many) -- here and there, each turned its own way, but none inside another
    local list, step = {}, math.max(size.X, size.Z) * 1.5
    local columns = math.max(math.floor((to.X - from.X) / step), 1)
    for index = 0, many - 1 do
        local x, z = from.X + (index % columns + 0.5) * step, from.Z + (index // columns + 0.5) * step
        list[index + 1] = item(name, size, CFrame.new(x + dice:NextNumber(-0.05, 0.05) * step, size.Y / 2 + 0.05, z + dice:NextNumber(-0.05, 0.05) * step) * CFrame.Angles(0, dice:NextNumber(0, 3), 0))
    end
    return list
end
local A = truck("Pickup1_Vehicle", CFrame.new(60, 2, 0))
local B = truck("Pickup1_Vehicle", CFrame.new(75, 2, 0))
local C = truck("Pickup1_Vehicle", CFrame.new(90, 2, 0) * CFrame.Angles(0, math.rad(30), 0))
local inA, inB, ballsA = {}, {}, {}
for index = 0, 9 do
    table.insert(inA, item("White", SMALL, A.Main.CFrame * CFrame.new(-3 + index % 5 * 1.55, 1.5, 4 + index // 5 * 1.6)))
    table.insert(inB, item("White", SMALL, B.Main.CFrame * CFrame.new(-3 + index % 5 * 1.55, 1.5, 4 + index // 5 * 1.6)))
end
for index = 0, 3 do
    table.insert(ballsA, item("Ball", Vector3.one * 1.4, A.Main.CFrame * CFrame.new(-3 + index * 1.55, 1.5, 9)))
end
local whites = messy("White", SMALL, Vector3.new(-14, 0, -60), Vector3.new(14, 0, -36), 30)
local greens = messy("Green", BIG, Vector3.new(20, 0, -60), Vector3.new(34, 0, -40), 6)
local axes = messy("Axe", AXE, Vector3.new(-34, 0, -60), Vector3.new(-24, 0, -40), 3)
local theirs = item("White", SMALL, CFrame.new(0, 0.8, -30), nil)
theirs.Owner.Value = nil

-- the server
if LAG then
    local trail = {}
    game:GetService("RunService").Heartbeat:Connect(function()
        table.insert(trail, { os.clock(), SIM.player.Character.HumanoidRootPart.Position })
        if #trail > 400 then
            table.remove(trail, 1)
        end
    end)
    function SIM.wasAt(when)
        for index = #trail, 1, -1 do
            if trail[index][1] <= when then
                return trail[index][2]
            end
        end
        return trail[1] and trail[1][2]
    end
end
local holder, asked, refused = nil, 0, 0
SIM.invoke.ClientIsDragging = function(model)
    asked += 1
    local deaf = LOSE and asked % LOSE == 0 -- the move of this one never arrives: it jumps back
    local wait, from = 0.04, nil
    if LAG then -- a slow server: answers after LAG on average, in order, one of twelve never; it knows the character from LAG x 1.8 ago (0.64 s live)
        local now = os.clock()
        SIM.answer = math.max((SIM.answer or 0) + 0.001, now + LAG * dice:NextNumber(0.5, 1.5))
        wait, from = SIM.answer - now, SIM.wasAt and SIM.wasAt(now - LAG * 1.8)
        if dice:NextNumber() < 1 / 12 then
            return
        end
    end
    task.delay(wait, function()
        if holder and holder ~= model then -- handed back: only what had arrived counts
            holder:PivotTo(real[holder])
        end
        local root = SIM.player.Character.HumanoidRootPart
        local near = ((from or root.Position) - real[model].Position).Magnitude < 17
        refused += near and 0 or 1
        holder = near and model or nil
        local mine = holder
        task.spawn(function()
            while mine and holder == mine do
                local at = mine.Main.CFrame
                task.delay(0.05, function()
                    if holder == mine and not deaf then
                        real[mine] = at
                    end
                end)
                task.wait()
            end
        end)
    end)
end
isnetworkowner = function(part) -- a global here, else the script does not see it and works blind
    return holder ~= nil and part:IsDescendantOf(holder)
end
getgenv().isnetworkowner = isnetworkowner

FILESYS["ToTHub/lumber-tycoon.json"] = game:GetService("HttpService"):JSONEncode({ ["ui.autoupdate"] = false, ["items.select"] = true, ["items.fast"] = false, ["items.wide"] = 1, ["items.long"] = 1 })
SIM.run(1)
SIM.player.Character.HumanoidRootPart.CFrame = CFrame.new(0, 3, 10)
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
local selection, view, organiser, get, set = hub.Selection, hub.ArrangeView, hub.Organiser, hub.Config.get, hub.Config.set
SIM.check("selecting is off at the start", not get("items.select"))
if HAUL then -- only this: a pile to an empty place with a truck: the one the player sits in, with AUTO = true one it gets into by itself
    hub.Window:SetVisible(false)
    local function hauling()
        local mine, human = truck("Pickup1_Vehicle", CFrame.new(60, 2, 60)), SIM.player.Character:FindFirstChildOfClass("Humanoid")
        local seat = mine.DriveSeat
        local parked = truck("Pickup1_Vehicle", CFrame.new(72, 2, 60)) -- close beside it
        for _, one in ipairs({ mine, parked, A, B, C }) do
            for _, part in ipairs(one:GetDescendants()) do -- one body in the game
                if part:IsA("BasePart") then
                    recOf(part).p.AssemblyRootPart = one.Main
                end
            end
        end
        if AUTO then -- the lone one is the one to take
            mine = truck("Pickup1_Vehicle", CFrame.new(60, 2, 130))
            seat = mine.DriveSeat
            for _, part in ipairs(mine:GetDescendants()) do
                if part:IsA("BasePart") then
                    recOf(part).p.AssemblyRootPart = mine.Main
                end
            end
            C:PivotTo(CFrame.new(0, 2, 400))
            item("White", SMALL, CFrame.new(0, 3.6, 407)) -- loaded
        end
        local far = messy("White", SMALL, Vector3.new(-90, 0, -60), Vector3.new(-80, 0, -50), 6)
        local by = item("White", SMALL, CFrame.new(82, 0.8, 5)) -- between the parked ones
        local list = { by }
        for _, group in ipairs({ whites, greens, axes, far }) do
            table.move(group, 1, #group, #list + 1, list)
        end
        local home, since, last, corners, low, was = mine:GetPivot(), {}, {}, 0, 0, mine:GetPivot().Position
        local loose = {}
        for model in pairs(real) do
            loose[model] = true
        end
        game:GetService("RunService").Heartbeat:Connect(function()
            local root = SIM.player.Character.HumanoidRootPart
            if recOf(human).p.SeatPart == seat then
                root.CFrame = seat.CFrame * CFrame.new(0, 2, 0)
            end
            local now = mine:GetPivot().Position
            if ((now - was) * Vector3.new(1, 0, 1)).Magnitude > 1 then
                corners += 1
                local beside = false
                for _, other in ipairs({ A, B, C, parked }) do
                    local gap = ((other:GetPivot().Position - now) * Vector3.new(1, 0, 1)).Magnitude
                    beside = beside or gap < 18
                end
                low += math.min(now.Y, was.Y) < 60 and beside and 1 or 0
            end
            was = now
            local middle = mine:GetPivot() * Vector3.new(0, 0, 8)
            for model in pairs(loose) do
                local part = model:FindFirstChild("Main")
                if part then
                    local gap = part.Position - middle
                    if recOf(human).p.SeatPart ~= seat then -- got out: the game takes everything back at once
                        since[model], last[model] = nil, nil
                    elseif (gap * Vector3.new(1, 0, 1)).Magnitude < 13 and math.abs(gap.Y) < 11 then
                        since[model], last[model] = since[model] or os.clock(), os.clock()
                    elseif last[model] and os.clock() - last[model] > 1.7 then
                        since[model], last[model] = nil, nil
                    end
                    if since[model] and os.clock() - since[model] > 0.28 then
                        real[model] = part.CFrame
                    end
                end
            end
        end)
        isnetworkowner = function(part)
            local model = part.Parent
            return part == mine.Main and recOf(human).p.SeatPart == seat or since[model] ~= nil and os.clock() - since[model] > 0.28 or holder ~= nil and holder == model
        end
        getgenv().isnetworkowner = isnetworkowner
        set("items.fast", true)
        SIM.run(0.2)
        local stood = SIM.player.Character.HumanoidRootPart.Position
        local ok, why
        if not AUTO then
            recOf(human).p.SeatPart = seat
        end
        if STOPIT then -- hundreds of things that the truck cannot come down to: Stop has to work in the middle of looking for a way
            local many = messy("White", SMALL, Vector3.new(-160, 0, -160), Vector3.new(-110, 0, -110), 250)
            local lid = SIM.w.mk("Model", { Name = "Theirs" }, workspace.PlayerModels)
            SIM.w.mk("Part", { Name = "Main", Position = Vector3.new(-135, 30, -135), Size = Vector3.new(120, 1, 120) }, lid)
            SIM.w.mk("VehicleSeat", { Name = "DriveSeat", Position = Vector3.new(-135, 32, -135), Size = Vector3.new(2, 1, 2) }, lid)
            SIM.check("it starts", organiser.place(organiser.plan(many), CFrame.new(0, 0, 160)))
            SIM.runUntil(function()
                return recOf(human).p.SeatPart == seat
            end, 10)
            for _ = 1, 8 do -- a look round takes longer than a frame in the game: the clock here does not count the work, so the frames are long
                SIM.step(0.15)
            end
            SIM.check("it is looking for a way", organiser.running() and recOf(human).p.SeatPart == seat)
            local pressed = os.clock()
            organiser.stop()
            repeat
                SIM.step(0.15)
            until not organiser.running() or os.clock() - pressed > 45
            SIM.check(("stopped after %.1f s"):format(os.clock() - pressed), not organiser.running() and os.clock() - pressed < 5)
            SIM.check("the truck is back exactly, nobody in it", (mine:GetPivot().Position - home.Position).Magnitude < 0.001 and recOf(human).p.SeatPart == nil)
            return
        end
        local fixed = { [parked] = parked:GetPivot(), [A] = A:GetPivot(), [B] = B:GetPivot() }
        local began, brought = os.clock(), nil
        ok, why = organiser.place(organiser.plan(list), CFrame.new(0, 0, 160))
        SIM.check("it goes " .. tostring(why or ""), ok)
        SIM.runUntil(function()
            brought = brought or organiser.state.done >= #list - 1 and os.clock() - began or nil
            return not organiser.running()
        end, 60)
        local took, there = os.clock() - began, 0
        SIM.run(0.5)
        for _, model in ipairs(list) do
            there += model ~= by and (real[model].Position - Vector3.new(0, 0, 160)).Magnitude < 22 and 1 or 0
        end
        SIM.print("RESULT", ("%d of %d, brought in %.1f s, done in %.1f s, %d ways across, %s"):format(there, #list, brought or -1, took, corners, organiser.state.text))
        if AUTO then
            there += (real[by].Position - Vector3.new(0, 0, 160)).Magnitude < 22 and 1 or 0
            SIM.check("all, the one between parked trucks by hand", there == #list and organiser.state.text == "Done")
            SIM.check("got out, standing where the player is", recOf(human).p.SeatPart == nil and (SIM.player.Character.HumanoidRootPart.Position - stood).Magnitude < 8)
        else
            SIM.check("all but the one between parked trucks", there == #list - 1 and (by.Main.Position - Vector3.new(82, 0.8, 5)).Magnitude < 0.1)
        end
        SIM.check("across only high up (" .. low .. " low)", low == 0 and corners > 1)
        SIM.check("the truck is back exactly", (mine:GetPivot().Position - home.Position).Magnitude < 0.001 and mine:GetPivot().UpVector.Y > 0.9999)
        for model, frame in pairs(fixed) do
            SIM.check("a parked one did not move", (model:GetPivot().Position - frame.Position).Magnitude < 0.001)
        end
        SIM.check("no phantom is left", workspace:FindFirstChild("ToTPhantom") == nil)
    end
    hauling()
    SIM.report()
    return
end
if LAG then -- only this: a heap of loose things to an empty place, on a slow server
    hub.Window:SetVisible(false)
    local plan, began = organiser.plan(whites), os.clock()
    local was, seen, masked = {}, {}, 0
    for _, model in ipairs(whites) do
        was[model] = model.Main.Position
    end
    local link = game:GetService("RunService").Heartbeat:Connect(function() -- seen at the old place again after it had been at the new one
        task.defer(function()
            for _, model in ipairs(whites) do
                local home = (model.Main.Position - was[model]).Magnitude < 1
                if home and seen[model] and model.Main.LocalTransparencyModifier < 1 then
                    seen[model] += 1
                elseif not home then
                    seen[model] = seen[model] or 0
                end
                masked += model.Main.LocalTransparencyModifier >= 1 and 1 or 0
            end
        end)
    end)
    SIM.check("it goes", organiser.place(plan, CFrame.new(0, 0, 160)))
    SIM.runUntil(function()
        return not organiser.running()
    end, 90)
    local took, there = os.clock() - began, 0
    link:Disconnect()
    local back, clear = 0, workspace:FindFirstChild("ToTCarried") == nil
    for _, model in ipairs(whites) do
        back += seen[model] or 0
        clear = clear and model.Main.LocalTransparencyModifier == 0
    end
    SIM.check(("seen back at the old place in %d frames, hidden there in %d"):format(back, masked), back < 60 and (not LOSE or masked > 0))
    SIM.check("no stand-in is left, everything is drawn", clear)
    SIM.run(1)
    for _, model in ipairs(whites) do
        there += (real[model].Position - Vector3.new(0, 0, 160)).Magnitude < 15 and (real[model].Position - model.Main.Position).Magnitude < 0.1 and 1 or 0
    end
    SIM.print("RESULT", ("%d of %d in %.1f s, %.2f s each, %d asks, %d refused"):format(there, #whites, took, took / #whites, asked, refused))
    SIM.check("all there, quickly", there == #whites and took / #whites < (LOSE and 0.6 or 0.5))
    SIM.report()
    return
end
local tab = hub.Window.TabsByName.Items
tab:Select()
SIM.run(0.6)
if PICTURE then
    SIM.snap("tab")
end
for _, object in ipairs(tab.Frame:GetDescendants()) do
    if object:IsA("TextLabel") and object.Text ~= "" and not object.TextFits and not object.TextWrapped then
        SIM.check("cut off: " .. object.Text, false)
    end
end
local function button(root, wanted)
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("TextButton") and (object.Name == wanted or object:FindFirstChild("Label") and object.Label.Text == wanted) then
            return object
        end
    end
    error("no button " .. wanted)
end
local camera = workspace.CurrentCamera
camera.CameraType = Enum.CameraType.Scriptable
local function look(from, to)
    camera.CFrame = CFrame.lookAt(from, to)
    SIM.run(0.1)
end
set("items.select", true)
SIM.run(0.5)
local panel = hub.Window.Hud:FindFirstChild("ItemsPanel", true)
SIM.check("the window makes room, the panel is there", not hub.Window.Visible and panel.Visible)
SIM.check("the game's own dragging is off meanwhile", SIM.player:GetMouse().TargetFilter == models)
local function mode(name)
    SIM.press(panel.Choose[name], TOUCH)
    SIM.run(0.2)
    return get("items.mode") == name
end
local function onScreen(position)
    local at, seen = camera:WorldToScreenPoint(position)
    if not seen then
        error("not on the screen: " .. tostring(position))
    end
    return at.X, at.Y
end
local function press(position)
    local x, y = onScreen(position)
    SIM.click(x, y, TOUCH)
    SIM.run(0.3)
end
local function picked(list)
    local set_, n = {}, 0
    for _, model in ipairs(selection.list()) do
        set_[model] = true
    end
    for _, model in ipairs(list) do
        n += set_[model] and 1 or 0
    end
    return n
end

-- one by one
look(Vector3.new(TOUCH and 16 or 0, TOUCH and 62 or 45, TOUCH and -12 or -5), Vector3.new(TOUCH and 16 or 0, 0, -44))
if PICTURE then
    SIM.snap("panel")
end
press(greens[1].Main.Position)
press(axes[1].Main.Position)
SIM.check("Single: two pressed, two chosen", selection.count() == 2 and picked({ greens[1], axes[1] }) == 2 and panel.Title.Text == "2 selected")
press(greens[1].Main.Position)
SIM.check("pressed again: not any more", selection.count() == 1 and picked({ axes[1] }) == 1)
press(theirs.Main.Position)
SIM.check("nobody else's", selection.count() == 1)
SIM.press(panel.Choose.Deselect, TOUCH)
SIM.run(0.2)
SIM.check("Deselect All", selection.count() == 0 and panel.Title.Text == "Nothing selected")

-- a group
SIM.check("Group", mode("Group"))
press(whites[1].Main.Position)
SIM.check(("Group: all of that kind on the ground (%d of 30), none from the trucks"):format(picked(whites)), picked(whites) == 30 and selection.count() == 30)
selection.clear()

-- a truck's load
mode("Smart")
press(whites[1].Main.Position)
SIM.check("Smart wants a truck", selection.count() == 0)
look(Vector3.new(60, 40, 7), Vector3.new(60, 0, 6))
press(inA[3].Main.Position)
SIM.check(("Smart: that kind in that truck only (%d)"):format(selection.count()), picked(inA) == 10 and selection.count() == 10)
if PICTURE then
    SIM.snap("smart")
end
selection.clear()

-- a frame
SIM.check("Drag", mode("Drag"))
look(Vector3.new(0, 60, -47), Vector3.new(0, 0, -48))
do
    local x1, y1 = onScreen(Vector3.new(-16, 0, -62))
    local x2, y2 = onScreen(Vector3.new(16, 0, -34))
    if PICTURE then
        SIM.down(x1, y1, TOUCH)
        SIM.step()
        SIM.move((x1 + x2) / 2, (y1 + y2) / 2)
        SIM.run(0.1)
        SIM.move(x2, y2)
        SIM.run(0.2)
        SIM.snap("frame")
        SIM.up()
    else
        SIM.drag(x1, y1, x2, y2, 10, TOUCH)
    end
    SIM.run(0.3)
end
SIM.check(("Drag: what was in the frame (%d of 30)"):format(picked(whites)), picked(whites) == 30 and selection.count() == 30)
SIM.check("the frame has gone", not hub.Window.Hud:FindFirstChild("SelectFrame", true).Visible)
look(Vector3.new(68, 70, 7), Vector3.new(68, 0, 6))
SIM.drag(260, 40, VIEWX and VIEWX - 290 or 950, (VIEWY or 720) - 30, 10, TOUCH)
SIM.run(0.3)
SIM.check("Drag over loaded trucks adds nothing", selection.count() == 30)
set("items.skiptrucks", false)
SIM.drag(260, 40, VIEWX and VIEWX - 290 or 950, (VIEWY or 720) - 30, 10, TOUCH)
SIM.run(0.3)
SIM.check(("unless that is wanted (%d)"):format(selection.count()), selection.count() > 40)
set("items.skiptrucks", true)
if not TOUCH then
    SIM.key("V")
    SIM.run(0.2)
    SIM.check("the key deselects", selection.count() == 0)
end
selection.clear()

-- rows on the ground
look(Vector3.new(TOUCH and 16 or 0, TOUCH and 62 or 45, TOUCH and -12 or -5), Vector3.new(TOUCH and 16 or 0, 0, -44))
mode("Group")
press(whites[2].Main.Position)
SIM.press(panel.Choose.Organise, TOUCH)
SIM.run(0.4)
SIM.check("Organise shows where they go: " .. panel.Title.Text, view.mode == "grid" and panel.Grid.Visible and #workspace.ToTGhosts:GetChildren() == 30 and view.info.wide == 1 and view.info.long == 1)
local function more(key, name)
    if TOUCH then
        SIM.press(panel.Grid[name], true)
    else
        SIM.key(key)
    end
    SIM.run(0.15)
end
more("Z", "LongMore")
SIM.check("X 1, Z 2: " .. panel.Title.Text, view.info.wide == 1 and view.info.long == 2 and panel.Title.Text:find("1 x 15 x 2", 1, true) == 1)
more("Z", "LongMore")
SIM.check("again: 1 x 3", view.info.wide == 1 and view.info.long == 3)
for _ = 1, 4 do
    more("X", "WideMore")
end
more("Z", "LongMore")
more("Z", "LongMore")
SIM.check("5 x 5, two high: " .. panel.Title.Text, view.info.wide == 5 and view.info.long == 5 and view.info.high == 2)
more("Y", "HighMore")
SIM.check("Y one more, Z follows: " .. panel.Title.Text, view.info.high == 3 and view.info.wide == 5 and view.info.long == 2)
SIM.press(panel.Grid.HighLess, TOUCH)
SIM.run(0.2)
SIM.check("and one less: " .. panel.Title.Text, view.info.high == 2 and view.info.long == 3)
more("Z", "LongMore")
more("Z", "LongMore")
SIM.press(panel.Grid.LongLess, TOUCH)
SIM.run(0.2)
SIM.check("one less with the button", view.info.long == 4)
SIM.press(panel.Grid.LongMore, TOUCH)
SIM.run(0.2)
local function aim(position)
    local x, y = onScreen(position)
    SIM.click(x, y, TOUCH)
    SIM.run(0.4)
end
local function middleOf() -- of the ghosts
    local sum = Vector3.zero
    local list = workspace.ToTGhosts:GetChildren()
    for _, part in ipairs(list) do
        sum += part.Position / #list
    end
    return sum
end
aim(greens[1].Main.Position)
SIM.check("not where something lies", not view.info.free)
local spot = Vector3.new(0, 0, -22)
aim(spot)
SIM.check("free ground", view.info.free)
if PICTURE then
    SIM.snap("ghosts")
end
SIM.check("a press alone does not start it", not organiser.running() and (middleOf() * Vector3.new(1, 0, 1) - spot).Magnitude < 1)
if not TOUCH then
    SIM.move(200, 300)
    SIM.run(0.3)
    SIM.check("and the ghosts stay when the mouse goes away", (middleOf() * Vector3.new(1, 0, 1) - spot).Magnitude < 1)
end
-- the stick
do
    local stick = hub.Window.Hud:FindFirstChild("MoveStick", true)
    local center = stick.AbsolutePosition + stick.AbsoluteSize / 2
    SIM.check("the stick is on the right", stick.Visible and center.X > hub.Window.Hud.AbsoluteSize.X * 0.8)
    local cameraWas, from = camera.CFrame, middleOf()
    SIM.down(center.X, center.Y, TOUCH)
    SIM.step()
    SIM.move(center.X + 12, center.Y)
    SIM.run(0.5)
    local little = middleOf() - from
    SIM.move(center.X, center.Y - 60)
    SIM.run(0.25)
    local far = middleOf() - from - little
    SIM.up()
    SIM.run(0.2)
    local rest = middleOf()
    SIM.run(0.3)
    local right = camera.CFrame.RightVector
    SIM.check(("a small push moves them a little to the right (%.2f), a big one a lot forward (%.1f)"):format(little:Dot(right), -far.Z * (camera.CFrame.UpVector.Z < 0 and 1 or -1)),
        little:Dot(right) > 0.1 and little:Dot(right) < 1.5 and far.Magnitude > 3 and far:Dot(camera.CFrame.UpVector) > 0 and (middleOf() - rest).Magnitude < 0.001)
    SIM.check("the camera stays, nothing gets chosen or started", camera.CFrame == cameraWas and not organiser.running() and view.mode == "grid")
    aim(spot)
    if PICTURE then
        SIM.snap("stick")
    end
    if TOUCH then
        SIM.press(panel.Grid.Done, true)
    else
        SIM.key("G")
    end
    SIM.run(0.3)
    SIM.check("no stick any more", not stick.Visible)
end
SIM.check("they are being moved: " .. panel.Title.Text, organiser.running() and panel.Moving.Visible and view.mode == nil and workspace:FindFirstChild("ToTGhosts") == nil)
local began = os.clock()
SIM.runUntil(function()
    return not organiser.running()
end, 60)
local took = os.clock() - began
SIM.run(1)
local function at(model)
    return real[model].Position
end
do
    local spots, level, straight = {}, {}, 0
    for _, model in ipairs(whites) do
        local p = at(model)
        spots[("%.1f %.1f %.1f"):format(p.X, p.Y, p.Z)] = true
        level[math.floor(p.Y * 2 + 0.5)] = (level[math.floor(p.Y * 2 + 0.5)] or 0) + 1
        straight += math.abs(real[model].LookVector.Z) > 0.99 and 1 or 0
    end
    local n = 0
    for _ in pairs(spots) do
        n += 1
    end
    SIM.check(("rows: %d places of their own, %d straight, in %.1f s, %d asks refused"):format(n, straight, took, refused), n == 30 and straight == 30)
    local low, high = 0, 0
    for _, model in ipairs(whites) do
        low += at(model).Y < 1 and 1 or 0
        high += at(model).Y > 2 and at(model).Y < 2.6 and 1 or 0
    end
    SIM.check(("25 below, 5 on them (%d, %d)"):format(low, high), low == 25 and high == 5)
end
SIM.check("nothing else was touched", (function()
    for _, list in ipairs({ greens, axes, inA, inB, ballsA }) do
        for _, model in ipairs(list) do
            if (model.Main.CFrame.Position - at(model)).Magnitude > 0.01 then
                return false
            end
        end
    end
    return true
end)())

-- teleport: a heap where the ghosts are, then one next to the player
do
    selection.clear()
    look(Vector3.new(TOUCH and 16 or 0, 70, -40), Vector3.new(TOUCH and 16 or 0, 0, -42))
    mode("Single")
    for index = 1, 6 do
        press(greens[index].Main.Position)
    end
    SIM.check("six chosen to teleport", selection.count() == 6)
    SIM.press(panel.Choose.Teleport, TOUCH)
    SIM.run(0.4)
    SIM.check("Teleport shows a shadow: " .. panel.Title.Text, view.mode == "teleport" and panel.Teleport.Visible and #workspace.ToTGhosts:GetChildren() == 6 and not organiser.running())
    aim(Vector3.new(TOUCH and 10 or -10, 0, -30))
    if PICTURE then
        SIM.snap("teleport")
    end
    local aimed = middleOf()
    SIM.press(panel.Teleport.Done, TOUCH)
    local began = os.clock()
    SIM.runUntil(function()
        return organiser.running()
    end, 2)
    SIM.runUntil(function()
        return not organiser.running()
    end, 30)
    local seconds = os.clock() - began
    SIM.run(0.6)
    local worst, sum = 0, Vector3.zero
    for _, model in ipairs(greens) do
        sum += at(model) / 6
        worst = math.max(worst, (at(model) - aimed).Magnitude)
    end
    SIM.check(("there in %.1f s, %.2f from the shadow, none more than %.1f from its middle"):format(seconds, (sum - aimed).Magnitude, worst), (sum - aimed).Magnitude < 0.2 and worst < 5)
    set("items.tome", true)
    local me = SIM.player.Character.HumanoidRootPart.Position
    SIM.press(panel.Choose.Teleport, TOUCH)
    SIM.run(0.2)
    SIM.check("Teleport To Me asks nothing", organiser.running() and workspace:FindFirstChild("ToTGhosts") == nil)
    SIM.runUntil(function()
        return not organiser.running()
    end, 30)
    SIM.run(0.6)
    local least, most = 99, 0
    for _, model in ipairs(greens) do
        local away = ((at(model) - me) * Vector3.new(1, 0, 1)).Magnitude
        least, most = math.min(least, away), math.max(most, away)
    end
    SIM.check(("they lie next to the player: %.1f to %.1f studs"):format(least, most), least > 2.5 and most < 14)
    -- back, for what follows
    mode("Group")
    set("items.tome", false)
    organiser.place(organiser.plan(greens, 3, 2), CFrame.new(TOUCH and 14 or 12, 0, -42))
    SIM.runUntil(function()
        return not organiser.running()
    end, 30)
    SIM.run(0.6)
end

-- a truck
local before = {}
for _, list in ipairs({ inA, inB, ballsA }) do
    for _, model in ipairs(list) do
        before[model] = at(model)
    end
end
selection.clear()
look(Vector3.new(TOUCH and 16 or 0, 70, -40), Vector3.new(TOUCH and 16 or 0, 0, -42))
;(function() -- one that nothing lies on, and not under the panel: which one lies where depends on the order they were carried in
    local free, most = whites[3], -1
    for _, white in ipairs(whites) do
        local x, room = onScreen(white.Main.Position), 9
        for _, green in ipairs(greens) do
            room = math.min(room, ((green.Main.Position - white.Main.Position) * Vector3.new(1, 0, 1)).Magnitude)
        end
        if room > most and x > 60 and x < (VIEWX or 1280) * 0.6 then
            free, most = white, room
        end
    end
    press(free.Main.Position)
end)()
SIM.check(("chosen for the truck: %d"):format(selection.count()), selection.count() == 30)
mode("Single")
press(greens[2].Main.Position)
press(axes[2].Main.Position)
SIM.press(panel.Choose.Load, TOUCH)
SIM.run(0.3)
SIM.check("Load Truck asks for the truck: " .. panel.Title.Text, view.mode == "truck" and panel.Truck.Visible)
SIM.check("Double Layer is on at first", get("items.double") and panel.Truck.Double.Label.Text == "Double Layer: On")
if PICTURE then
    SIM.snap("truck")
end
SIM.press(panel.Truck.Double, TOUCH)
SIM.run(0.3)
SIM.check("off with a press, still asking", not get("items.double") and panel.Truck.Double.Label.Text == "Double Layer: Off" and view.mode == "truck" and panel.Truck.Double.Label.TextFits)
SIM.press(panel.Truck.Double, TOUCH)
SIM.run(0.3)
SIM.check("and on again", get("items.double") and view.mode == "truck")
look(Vector3.new(90, 50, 7), Vector3.new(90, 0, 6))
press((C.Main.CFrame * CFrame.new(0, 1, 10)).Position)
SIM.check("it is being loaded", organiser.running())
local nearest = 1e9 -- to any seat, as the server sees it
local watching = game:GetService("RunService").Heartbeat:Connect(function()
    for _, vehicle in ipairs({ A, B, C }) do
        nearest = math.min(nearest, (vehicle.DriveSeat.Position - SIM.player.Character.HumanoidRootPart.Position).Magnitude)
    end
end)
SIM.run(0.3)
local touchedOnce = SIM.player.Character.HumanoidRootPart.CanTouch or SIM.player.Character:FindFirstChildOfClass("Humanoid"):GetStateEnabled(Enum.HumanoidStateType.Seated)
began = os.clock()
SIM.runUntil(function()
    return not organiser.running()
end, 60)
took = os.clock() - began
SIM.run(1)
SIM.check("while it carries the character cannot touch a seat, afterwards it can", touchedOnce == false and SIM.player.Character.HumanoidRootPart.CanTouch
    and SIM.player.Character:FindFirstChildOfClass("Humanoid"):GetStateEnabled(Enum.HumanoidStateType.Seated))
local bed = C.Main.CFrame
local function boxesApart(list)
    local worst = 9
    for i, a in ipairs(list) do
        for j = i + 1, #list do
            local b = list[j]
            local p, q = bed:PointToObjectSpace(at(a)), bed:PointToObjectSpace(at(b))
            local sa, sb = a.Main.Size, b.Main.Size
            if a.Name ~= "Axe" and b.Name ~= "Axe" then
                local gap = math.max(math.abs(p.X - q.X) - (sa.X + sb.X) / 2, math.abs(p.Y - q.Y) - (sa.Y + sb.Y) / 2, math.abs(p.Z - q.Z) - (sa.Z + sb.Z) / 2)
                worst = math.min(worst, gap)
            end
        end
    end
    return worst
end
local load = { greens[2], axes[2] }
for _, model in ipairs(whites) do
    table.insert(load, model)
end
local inside = 0
for _, model in ipairs(load) do
    local p = bed:PointToObjectSpace(at(model))
    inside += math.abs(p.X) < 4.7 and p.Z > 2.5 and p.Z < 20.2 and p.Y > 0.7 and p.Y < 5 and 1 or 0
end
SIM.check(("in the truck: %d of 32, closest %.2f apart, in %.1f s"):format(inside, boxesApart(load), took), inside == 32 and boxesApart(load) > -0.01)
local same = true
for model, position in pairs(before) do
    same = same and (at(model) - position).Magnitude < 0.01
end
SIM.check("the other trucks still have theirs", same)
SIM.check("nothing is selected any more", selection.count() == 0)
SIM.check("unloading begins", organiser.place(organiser.plan(load, 5, 5), CFrame.new(0, 0, -90)))
SIM.runUntil(function()
    return not organiser.running()
end, 60)
SIM.run(1)
local out = 0
for _, model in ipairs(load) do
    out += at(model).Z < -75 and 1 or 0
end
SIM.check(("unloaded again: %d of 32, and never nearer to a seat than %.1f studs"):format(out, nearest), out == 32 and nearest > 6)
watching:Disconnect()

-- how much goes in, and what happens with a full one
local packed = 0
local function full() -- a function of its own: the whole program shares 200 local names
    local many = {}
    for index = 1, 170 do
        many[index] = item("Extra", SMALL, CFrame.new(-60 - index % 13 * 2, 0.8, index // 13 * 2))
    end
    set("items.select", true)
    selection.clear()
    local ok, why = organiser.load(many, A)
    SIM.check("more than fits: " .. tostring(why), ok and why ~= nil and why:find("fit", 1, true) ~= nil)
    packed = organiser.state.total
    SIM.run(4)
    organiser.stop()
    SIM.runUntil(function()
        return not organiser.running()
    end, 10)
    SIM.check(("stopped after %d of %d"):format(organiser.state.done, packed), not organiser.running() and organiser.state.done > 5 and organiser.state.done < packed)
    SIM.check("the load that was there stayed", (at(inA[1]) - before[inA[1]]).Magnitude < 0.01)
    -- one layer or two: how high they stand, and what the message says with a full floor
    local function layers(list, vehicle, seconds)
        local fine = organiser.load(list, vehicle)
        SIM.runUntil(function()
            return not organiser.running()
        end, seconds)
        SIM.run(0.5)
        local floor, second, above = 0, 0, 0
        for _, model in ipairs(list) do
            local p = vehicle.Main.CFrame:PointToObjectSpace(at(model))
            if math.abs(p.X) < 4.7 and p.Z > 2.5 and p.Z < 20.3 then
                floor += p.Y < 4 and 1 or 0
                second += p.Y > 4 and p.Y < 6 and 1 or 0
                above += p.Y > 6 and 1 or 0
            end
        end
        return fine, floor, second, above
    end
    local empty = truck("Pickup1_Vehicle", CFrame.new(-60, 2, 60))
    local bigs = messy("Big", BIG, Vector3.new(-30, 0, 40), Vector3.new(10, 0, 70), 30)
    set("items.double", false)
    local fine, floor, second, above = layers(bigs, empty, 30)
    SIM.check(("one layer: %d on the floor, %d and %d on them"):format(floor, second, above), fine and floor >= 12 and second == 0 and above == 0)
    local rest = {}
    for _, model in ipairs(bigs) do
        if (at(model) - empty.Main.Position).Magnitude > 25 then
            table.insert(rest, model)
        end
    end
    local no, full = organiser.load(rest, empty)
    SIM.check("a full floor: " .. tostring(full), not no and full:find("Double Layer", 1, true) ~= nil)
    set("items.double", true)
    fine, floor, second, above = layers(rest, empty, 30)
    SIM.check(("two layers on what is there: %d more below, %d on them, %d higher"):format(floor, second, above), fine and floor == 0 and second >= 12 and above == 0)
    no, full = organiser.load({ item("Big", BIG, CFrame.new(-20, 1.6, 90)) }, empty)
    SIM.check("two layers full: " .. tostring(full), not no and full == "That truck is full")
end
full()
SIM.run(1)
-- what keeps a new version waiting
local function waits()
    local pill = hub.Window.Pill
    local function says(what, more)
        SIM.run(0.7)
        local good = pill.Frame.Visible and pill.Title.Text == what and pill.Numbers.Text == more and pill.Title.TextFits and pill.Numbers.TextFits
        SIM.check(("the round button says: %s | %s"):format(pill.Title.Text, pill.Numbers.Text), good)
    end
    set("items.select", false)
    says("Idle", "Last: " .. organiser.state.done .. " items moved")
    set("player.walk", true)
    set("player.noclip", true)
    says("Idle", "Noclip, Walk Speed 40")
    if PICTURE then
        SIM.snap("pill")
    end
    set("player.walk", false)
    set("player.noclip", false)
    set("fly.enabled", true)
    says("Flying", "Speed 60")
    set("fly.enabled", false)
    set("opener.enabled", true)
    says("Waiting for gifts", "0 opened")
    set("opener.enabled", false)
    set("items.mode", "Smart")
    set("items.select", true)
    says("Selecting items", "Nothing yet, Smart")
    set("items.select", true)
    selection.clear()
    SIM.run(0.3)
    SIM.check("the panel alone keeps no update away", panel.Visible and hub.Busy() == nil)
    look(Vector3.new(60, 40, 7), Vector3.new(60, 0, 6))
    mode("Smart")
    press(inA[3].Main.Position)
    SIM.check("things just chosen do: " .. tostring(hub.Busy()), selection.count() > 0 and hub.Busy() ~= nil)
    SIM.run(125)
    SIM.check("but not for ever", selection.count() > 0 and hub.Busy() == nil)
end
waits()
selection.clear()
set("items.select", false)
SIM.run(0.3)
SIM.check("off: no panel, the game may drag again", not panel.Visible and SIM.player:GetMouse().TargetFilter == nil)
hub.Stop()
SIM.run(0.5)
SIM.check("closing leaves nothing", workspace:FindFirstChild("ToTSelection") == nil and workspace:FindFirstChild("ToTGhosts") == nil and workspace:FindFirstChild("ToTPhantom") == nil)
SIM.print("RESULT", ("asks %d, refused %d, a pickup with 14 things in it takes %d more"):format(asked, refused, packed))
SIM.report()
