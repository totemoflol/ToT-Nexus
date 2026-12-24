-- The AFK Clone Obby script (Games/ACO/Main.lua) in a small copy of its game: two rooms, a shop and clones that pay.
-- STYLE = "Tween" or "Walk"; UPDATE = true: only what new versions on GitHub do to it. Says nothing about the real courses or what the real server accepts.
STYLE = STYLE or "Tween"
local mk = SIM.w.mk
local gameRec = recOf(game)
gameRec.p.PlaceId = 122834286334543

for _, name in ipairs({ "Map", "FlowerZones", "Flowers", "Honeycombs", "HivePlatforms", "Toys", "NPCs", "Gates", "MonsterSpawners", "Territories" }) do
    local object = workspace:FindFirstChild(name) -- nothing of Bee Swarm is needed, and every ray looks at every part
    if object then
        object:Destroy()
    end
end

local wallet, unlocked, levels = 6000, { ["1001"] = true }, {}
local best, clones, finishes = {}, {}, {}
local current, serial, race, died = "1001", 0, nil, 0
local fastest = math.huge

-- rooms: a ready area, a gap, a step up, a lower platform, the finish
local world = mk("Folder", { Name = "关卡" }, workspace)
local tags = game:GetService("CollectionService")
local rooms = {}
local function part(parent, name, x, y, z, sx, sy, sz, tag, solid)
    local made = mk("Part", { Name = name, Position = Vector3.new(x, y, z), Size = Vector3.new(sx, sy, sz), Anchored = true, CanCollide = solid ~= false }, parent)
    if tag then
        tags:AddTag(made, tag)
    end
    return made
end
for index = 1, 2 do
    local x = 3000 + index * 300
    local model = mk("Model", { Name = tostring(index) }, world)
    model:SetAttribute("RoomIndex", 1000 + index)
    local ground = mk("Folder", { Name = "地面" }, model)
    part(ground, "Ready", x, 98, 0, 60, 4, 60)
    part(ground, "A", x, 98, -45, 12, 4, 16) -- 7 studs of nothing before it
    part(ground, "B", x, 100, -62, 12, 10, 14) -- 5 up behind a narrow gap
    part(ground, "C", x, 98, -90, 12, 4, 26)
    local trap = mk("Model", { Name = "陷阱" }, model) -- a low bar right across C
    trap:SetAttribute("Kill", true)
    tags:AddTag(trap, "陷阱")
    local bar = part(trap, "Bar", x, 101, -84, 12, 2, 1, nil, false)
    local walls = mk("Folder", { Name = "围墙" }, model)
    part(walls, "Left", x - 50, 120, -40, 4, 60, 200)
    part(walls, "Right", x + 50, 120, -40, 4, 60, 200)
    part(walls, "Back", x, 120, 50, 100, 60, 4)
    part(walls, "Front", x, 120, -130, 100, 60, 4)
    local first = mk("Folder", { Name = "起点" }, model)
    local start = part(first, "起点检测", x, 110, -27, 40, 24, 1, "起点区域", false)
    part(first, "起点提示", x, 100, -26, 20, 0.1, 0.1, nil, false)
    local last = mk("Folder", { Name = "终点" }, model)
    local checkpoint = part(last, "终点检查点", x, 108, -92, 20, 16, 3, "终点检查点", false)
    local finish = part(last, "终点区域", x, 108, -99, 20, 16, 6, "终点区域", false)
    rooms[tostring(1000 + index)] = { x = x, start = start, checkpoint = checkpoint, finish = finish, bar = bar, spawn = Vector3.new(x, 103, 15) }
end

-- tables
local function ladder(prices, values)
    local list = {}
    for level, value in ipairs(values) do
        list[level] = { ["等级"] = level, ["价格"] = prices[level], ["加成值"] = value }
    end
    return list
end
local RoomTable, TechTable = {}, {}
for index = 1, 2 do
    local id = tostring(1000 + index)
    local many = index == 1 and 1 or 40
    RoomTable[id] = { Index = 1000 + index, ["顺序"] = index, ["解锁价格"] = index == 1 and 0 or 5700 }
    local function tech(number, kind, name, prices, values, object)
        local key = ("10%d-%d"):format(index, number)
        TechTable[key] = { Index = key, ["房间"] = 1000 + index, ["类型"] = kind, ["名称"] = name, ["等级数据"] = ladder(prices, values), ["值对象"] = object }
        levels[key] = 1
    end
    tech(1, "基础奖励", "Base Reward", { 65 * many, 100 * many, 160 * many }, { 100 * many, 150 * many, 200 * many, 250 * many })
    tech(2, "克隆体奖励倍数", "Clone Reward Multiplier", { 300 * many }, { 0.2, 0.3 })
    tech(3, "克隆体", "Clone", { 55 * many, 85 * many, 100 * many }, { 0, 1, 2, 3 })
    tech(5, "移动速度", "Speed", { 200 * many }, { 0, 0.05 }, "移动速度百分比")
    tech(8, "改变地形", "Change Terrain", { 18 }, { 1, 2 })
end

local watchers = {}
local walletEvent = {
    Connect = function(_, fn)
        table.insert(watchers, fn)
        return { Disconnect = function() table.clear(watchers) end }
    end,
}
local function change(value)
    wallet = value
    for _, fn in ipairs(watchers) do
        fn(value)
    end
end
local remotes = {}
local character = function()
    local model = SIM.player.Character
    return model and model:FindFirstChild("HumanoidRootPart"), model and model:FindFirstChildOfClass("Humanoid")
end
local function within(at, zone)
    local gap = at - zone.Position
    return math.abs(gap.X) <= zone.Size.X / 2 and math.abs(gap.Y) <= zone.Size.Y / 2 and math.abs(gap.Z) <= zone.Size.Z / 2
end
local function spawnIn(room)
    local root = character()
    root.CFrame = CFrame.new(rooms[room].spawn)
    root.AssemblyLinearVelocity = Vector3.zero
end
remotes["房间.请求进入"] = function(room)
    task.wait(0.1)
    current, race = room, nil
    spawnIn(room)
end
remotes["房间.请求离开"] = function()
    current = "0"
end
remotes["玩家科技.升级"] = function(key)
    task.wait(0.1)
    local tech = TechTable[key]
    local line = tech["等级数据"][levels[key]]
    if tostring(tech["房间"]) == current and best[current] and line["价格"] and wallet >= line["价格"] then
        levels[key] += 1
        change(wallet - line["价格"])
        if tech["类型"] == "克隆体" then
            clones[current] = (clones[current] or 0) + 1
        end
    end
end
local answers = {}
remotes["房间.请求同步房间排行榜"] = function(room, kind)
    task.wait(0.2)
    answers["同步房间排行榜"](room, kind, { { ["最佳时间"] = 4 }, { ["最佳时间"] = 5.5 } }, false)
end
local worn = {}
remotes["玩家装备.请求穿戴"] = function(id)
    worn[id] = true
end

local Rooms = {
    getTechData = function() return levels end,
    getBestTrack = function(room) return best[room] and { 3, best[room] * 1000 } end,
    getWorldBestTrack = function() return { 3, 4000 } end, -- the world record: 4 s
    requestWorldRecordSync = function() end,
    getBestTime = function(room) return best[room] end,
    getRoomCloneCount = function(room) return clones[room] or 0 end,
    getCurrentRoomIndex = function() return current end,
    isRoomUnlocked = function(room) return unlocked[room] == true end,
    requestUnlockRoom = function(room)
        task.delay(0.1, function()
            if wallet >= RoomTable[room]["解锁价格"] then
                change(wallet - RoomTable[room]["解锁价格"])
                unlocked[room] = true
            end
        end)
    end,
    isRaceRunning = function() return race ~= nil end,
    isClientDeathInProgress = function() return os.clock() < died end,
    getLastFinishData = function() return finishes[#finishes] end,
}
local modules = {
    ["客户端房间管理器"] = Rooms,
    ["房间轨迹压缩工具"] = { getTrackDuration = function(track) return track[2] / 1000 end },
    ["科技规则工具"] = { getSuperBaseRewardLevelData = function() return nil end, getSuperBaseRewardMaxLevel = function() return 1 end },
    ["客户端宝箱管理器"] = { getHeldChestData = function() return nil end, requestOpenHeldChest = function() end },
    ["客户端装备管理器"] = {
        getBackpack = function() return { { ["品质"] = 1, ["词条"] = {}, ["类型ID"] = 1, ["索引"] = "plain" }, { ["品质"] = 3, ["词条"] = {}, ["类型ID"] = 1, ["索引"] = "rare" } } end,
        isEquipped = function(id) return worn[id] == true end,
    },
}
local values = { ["最终属性.移动速度百分比"] = 0.05 }
local References = {
    getModuleScript = function(name) return modules[name] end,
    getData = function(name) return name == "房间表" and RoomTable or TechTable end,
    getRemoteEvent = function(folder, name)
        return {
            FireServer = function(_, ...) task.spawn(remotes[folder .. "." .. name] or function() end, ...) end,
            OnClientEvent = { Connect = function(_, fn)
                answers[name] = fn
                return { Disconnect = function() end }
            end },
        }
    end,
    getPlayerValueObjectValue = function(folder, name)
        return name == "金币" and wallet or values[folder .. "." .. name] or folder == "通行证" and false or 0
    end,
    getPlayerValueObject = function() return { Changed = walletEvent } end,
    getUIObject = function() return nil end,
}
local parent = game:GetService("ReplicatedStorage")
for _, name in ipairs({ "Module", "Base", "Common" }) do
    parent = mk("Folder", { Name = name }, parent)
end
SIM.module(parent, "ReferenceManager", References)

-- the race, checked every frame like the game does
local before, grounded
game:GetService("RunService").Heartbeat:Connect(function(dt)
    local root, humanoid = character()
    local room = rooms[current]
    if not root or not room then
        before = nil
        return
    end
    local at = root.Position
    if before and before.Z >= -27.5 and at.Z < -27.5 and math.abs(at.X - room.x) < 20 and (at - before).Magnitude < 10 then
        race = { began = os.clock() }
    elseif race and at.Z > -26.5 then
        race = nil
    end
    if before and race and dt > 0 then
        local moved = Vector3.new(at.X - before.X, 0, at.Z - before.Z).Magnitude / dt
        fastest = math.max(fastest == math.huge and 0 or fastest, moved < 400 and moved or 0)
    end
    before = at
    if humanoid.FloorMaterial ~= Enum.Material.Air then
        grounded = at
    end
    if race and within(at, room.checkpoint) then
        race.checked = true
    end
    if race and race.checked and within(at, room.finish) then
        local took = os.clock() - race.began
        race = nil
        serial += 1
        table.insert(finishes, { ["比赛请求序号"] = serial, ["当前用时"] = took, ["是否破纪录"] = not best[current] or took < best[current], ["房间"] = current })
        best[current] = math.min(best[current] or math.huge, took)
        change(wallet + TechTable["10" .. current:sub(4) .. "-1"]["等级数据"][levels["10" .. current:sub(4) .. "-1"]]["加成值"])
        spawnIn(current)
        before = nil
    elseif at.Y < 80 or math.abs(at.Z - room.bar.Position.Z) < 1 and at.Y - 3 < 102 then -- fell, or touched the bar
        SIM.print(("died at %.1f, last floor %s"):format(at.Z, tostring(grounded)))
        race, died = nil, os.clock() + 0.5
        spawnIn(current)
        before = nil
    end
end)

SIM.run(1)
spawnIn("1001")
local root, humanoid = character()
recOf(humanoid).p.RootPart, recOf(humanoid).p.HipHeight = root, 2 -- feet 3 studs under the root part's middle
root.Size = Vector3.new(2, 2, 1)
humanoid.WalkSpeed, humanoid.UseJumpPower, humanoid.JumpPower = 16.8, true, 53

local chunk = assert(loadstring(SIM.http["https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/ACO/Main.lua"], "=ACO"))
task.spawn(chunk)
SIM.runUntil(function()
    return getgenv().ToTCloneObby ~= nil or #ERRORS > 0
end, 30)
local hub = getgenv().ToTCloneObby
SIM.check("it starts", hub ~= nil)
if not hub then
    SIM.printLogs(1, 30)
    SIM.report()
    return
end
local config, info = hub.Config, hub.Brain.info
if UPDATE then
    local BUILD, VERSION, OTHER = "Games/ACO/Main.lua", "Games/ACO/Version.lua", "Games/BSS/Test/Version.lua"
    local current = SIM.fileAt(SIM.commit, BUILD)
    local number = current:match("^%-%- ToT Hub ([%d%.]+),")
    local function release(version, build)
        SIM.push({ [VERSION] = 'return "' .. version .. '"', [BUILD] = build or (current:gsub(number:gsub("%.", "%%."), version)) }, 300)
    end
    local function windows()
        return select(2, SIM.guis():gsub("ToTCloneObby%f[^%w]", ""))
    end
    SIM.check("it knows its number", hub.Version == number and tostring(hub.Window.Version):find(number, 1, true) ~= nil)
    config.set("auto.speed", 45)
    config.set("auto.run", true)
    config.set("ui.buttonspot", { 0.25, 0, 0.5, 0 })
    hub.Window:SetVisible(false)
    SIM.push({ [OTHER] = 'return "99.0.1"', ["Games/BSS/Test/ToTHub.lua"] = "-- ToT Hub 99.0.1, test build" })
    SIM.run(60, 1 / 30)
    SIM.check("another game's push is not ours", getgenv().ToTCloneObby == hub and SIM.asked[SIM.RAW .. SIM.commit .. "/" .. BUILD] == nil)
    release("99.0.1")
    local at, runs = NOW, #finishes
    SIM.runUntil(function()
        return getgenv().ToTCloneObby ~= hub and getgenv().ToTCloneObby ~= nil
    end, 90)
    local new = getgenv().ToTCloneObby
    SIM.print(("it runs %.0f s after the push, %d runs were finished meanwhile"):format(NOW - at, #finishes - runs))
    SIM.check("the new version runs, after the end of a run", new and new ~= hub and new.Version == "99.0.1" and #finishes > runs)
    SIM.run(20, 1 / 30)
    SIM.check("one window, hidden as before", windows() == 1 and not new.Window.Visible)
    SIM.check("the same settings, and at work", new.Config.get("auto.speed") == 45 and new.Config.get("auto.run") == true and new.Brain.info.runs > 0
        and new.Config.get("ui.buttonspot")[1] == 0.25)
    SIM.check("it says so", SIM.logged("Updated from version " .. number .. " to 99.0.1") ~= nil)
    release("99.0.2", "-- ToT Hub 99.0.2, AFK Clone Obby\nif true then\ngetgenv().ToTCloneObby.Stop() error('it breaks')\nend")
    SIM.run(90, 1 / 30)
    local back = getgenv().ToTCloneObby
    SIM.check("one that breaks: the one before goes on", back and back ~= new and back.Version == "99.0.1" and windows() == 1 and SIM.logged("Version 99.0.2 did not start") ~= nil)
    SIM.check("it is not tried again", SIM.asked[SIM.RAW .. SIM.commit .. "/" .. BUILD] == 1)
    back.Window:SetVisible(true)
    back.Window.TabsByName.Settings:Select()
    SIM.run(6)
    SIM.check("Settings says why", SIM.find(back.Window.Gui, function(object)
        return object:IsA("TextLabel") and object.Text:find("99.0.2 does not start here", 1, true) ~= nil
    end) ~= nil)
    back.Stop()
    SIM.run(60, 1 / 10)
    SIM.check("closed is closed", windows() == 0)
    SIM.printLogs(1, 30)
    SIM.report()
    return
end
SIM.run(3)
SIM.check("nothing runs by itself", #finishes == 0 and wallet == 6000)
config.set("auto.style", STYLE)
config.set("auto.upgrade", true)
config.set("auto.run", true)
SIM.run(75, 1 / 60)
SIM.print(("%d runs, %d failed, best %.1f and %.1f s, %.0f studs/s at most, %.0f a second"):format(
    info.runs, info.failed, best["1001"] or 0, best["1002"] or 0, fastest, info.perSecond))
for _, event in ipairs(info.events) do
    SIM.print(("%6.1f %s"):format(event.at - 100, event.text))
end
SIM.print("status: " .. info.status)
SIM.check("it finishes runs", info.runs >= 3 and info.runs == #finishes)
SIM.check("none fails", info.failed == 0)
SIM.check("room 2 is bought and run", best["1002"] ~= nil)
SIM.check("upgrades are bought", levels["102-1"] > 1 and (clones["1002"] or 0) > 0)
SIM.check("the best piece is worn", worn.rare and not worn.plain)
if STYLE == "Tween" then
    local quick = math.min(best["1001"] or 99, best["1002"] or 99)
    SIM.check("no run beats a time on the global board", quick > 5.5)
    config.set("auto.speed", 80)
    SIM.run(15, 1 / 30)
    SIM.check("not at the highest speed either", math.min(best["1001"] or 99, best["1002"] or 99) > 5.5)
    local ran, failed = info.runs, info.failed
    SIM.run(30, 1 / 10)
    SIM.check("10 frames a second are enough", info.runs > ran and info.failed == failed)
end

for _, name in ipairs({ "Home", "Autopilot", "Settings" }) do
    hub.Window.TabsByName[name]:Select()
    SIM.run(1.5)
    SIM.snap("obby-" .. name)
end
hub.Window:SetVisible(false)
SIM.run(3)
SIM.snap("obby-hidden")
hub.Window:SetVisible(true)
config.set("auto.run", false)
SIM.run(3)
local ran = info.runs
SIM.run(10)
SIM.check("switching off stops it", info.runs == ran)
hub.Stop()
SIM.run(1)
SIM.check("closing leaves no window", not SIM.guis():find("ToTCloneObby"))
SIM.check("the settings are saved", (FILESYS["ToTHub/clone-obby.json"] or ""):find('"auto.speed"') ~= nil)
if #ERRORS > 0 or SIM.logged("[Error]") then
    SIM.printLogs(1, 40)
end
SIM.check("nothing was logged as an error", not SIM.logged("[Error]"))
SIM.report()
