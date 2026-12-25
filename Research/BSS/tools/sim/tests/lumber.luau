-- The Lumber Tycoon 2 script (Games/LT2/Main.lua): Home's numbers, and the item teleport against a stand-in server that does what was
-- measured in the game: one item at a time, near the character only, a move that has not arrived yet is lost when the next is asked for.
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
SIM.check("Home and Settings, nothing of the old script", home ~= nil and hub.Window.TabsByName.Settings ~= nil and hub.Window.TabsByName.Gifts == nil)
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
