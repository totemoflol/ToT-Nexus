--[[
    Game/Brain.lua
    AFK Clone Obby: decides what to buy, which room to run, and does it.

    local brain = Brain(settings)
        settings   the "auto.*" settings without that word (Configuration/ConfigManager.lua), read all the time
        brain.stop()
        brain.info   what the window shows. Plain numbers and texts only: calling the game's modules from a
                     thread that draws takes away its rights to draw

    A Tween run is never faster than the global times: it stays behind every time on the room's global board (the
    best 100) and behind the world record.

    How the game pays (its client-side modules, room manager and tech table):
        a finished run        base reward of the room
        every clone, per lap  base reward x clone multiplier x clone size; a lap takes the length of your best run
        upgrades              only sold in the room you are in, from any place in it
        a chest               costs the clones' income of 60 s (common) to 600 s (legendary)
    So everything has a price and a gain per second, and the shortest payback is bought first. Something cheaper is
    bought before a big goal only when that brings the goal closer.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Course = require("Game/Course")
local Logger = require("Core/Logger")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local OVERHEAD = 3.5 -- s between two runs
local TRIP = 5 -- s, to another room and back
local GUESS = 18 -- s, a run through a room that is not known yet
local LOBBY = "0"
local RECORD_MARGIN = 1.25 -- a Tween run takes at least this many times the world record
local BOARD_MARGIN = 1.1 -- and this many times the slowest time on its global board
local RECORD_GUESS = 6 -- s, the floor of a room whose record and board are not known

-- The game's names.
local BASE, SUPER, MULTIPLIER = "基础奖励", "超级基础奖励", "克隆体奖励倍数"
local CLONE, CLONE_SPEED, CLONE_SIZE = "克隆体", "克隆体速度", "克隆体尺寸"
local SPEED, TERRAIN = "移动速度", "改变地形"
local FINAL, PASS = "最终属性", "通行证"
local P_BASE, P_MULTIPLIER, P_SPEED, P_SIZE, P_WALK =
    "基础金币奖励百分比", "克隆体奖励百分比", "克隆体速度百分比", "克隆体大小百分比", "移动速度百分比"

return function(settings)
    local References = require(ReplicatedStorage:WaitForChild("Module").Base.Common.ReferenceManager)
    local Rooms = References.getModuleScript("客户端房间管理器")
    local Tracks = References.getModuleScript("房间轨迹压缩工具")
    local Rules = References.getModuleScript("科技规则工具")
    local Chests = References.getModuleScript("客户端宝箱管理器")
    local Gear = References.getModuleScript("客户端装备管理器")
    local TechTable = References.getData("科技表")
    local RoomTable = References.getData("房间表")
    local player = Players.LocalPlayer

    local brain = { Course = Course, info = {
        status = "Starting", kind = "load", runs = 0, failed = 0, earned = 0, perSecond = 0, coins = 0, rooms = {}, events = {},
        startedAt = os.clock(),
    } }
    local info = brain.info
    local running = true
    local connections = {}

    -- Something worth telling, newest first.
    local function note(text)
        table.insert(info.events, 1, { at = os.clock(), text = text })
        info.events[13] = nil
        Logger.info(text)
    end

    local function fire(folder, name, ...)
        References.getRemoteEvent(folder, name):FireServer(...)
    end
    local function number(folder, name)
        return tonumber(References.getPlayerValueObjectValue(folder, name)) or 0
    end
    local function owns(name)
        return References.getPlayerValueObjectValue(PASS, name) == true
    end
    local function coins()
        return number("货币", "金币")
    end

    local order = {} -- room numbers as text, first to last
    for _, room in pairs(RoomTable) do
        table.insert(order, room)
    end
    table.sort(order, function(a, b)
        return a["顺序"] < b["顺序"]
    end)
    local position = {}
    for place, room in ipairs(order) do
        order[place] = tostring(room.Index)
        position[order[place]] = place
    end
    local function title(room)
        return position[room] and "Room " .. position[room] or "the lobby"
    end

    local techs = {} -- room -> type -> its line in the tech table
    for _, tech in pairs(TechTable) do
        local room = tostring(tech["房间"])
        if position[room] and tech["类型"] then
            techs[room] = techs[room] or {}
            techs[room][tech["类型"]] = tech
        end
    end

    local function body()
        local character = player.Character
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        return humanoid and humanoid.RootPart and humanoid.Health > 0 and Course.body(humanoid) or nil, humanoid
    end

    -- Money --------------------------------------------------------------------------------------------

    local function levelOf(tech)
        return Rooms.getTechData()[tostring(tech.Index)] or 1
    end
    local function lineOf(tech, level)
        if tech["类型"] == SUPER then
            return (Rules.getSuperBaseRewardLevelData(level, tech["房间"]))
        end
        for _, line in ipairs(tech["等级数据"] or {}) do
            if line["等级"] == level then
                return line
            end
        end
        return nil
    end
    local function topLevel(tech)
        return tech["类型"] == SUPER and Rules.getSuperBaseRewardMaxLevel(tech["房间"]) or #(tech["等级数据"] or {})
    end
    -- `raised` is a tech that counts as one level higher
    local function value(room, kind, raised)
        local tech = techs[room] and techs[room][kind]
        if not tech then
            return 0
        end
        local line = lineOf(tech, levelOf(tech) + (raised == tech and 1 or 0))
        return line and tonumber(line["加成值"]) or 0
    end
    local function share(name, raised)
        local extra = 0
        if raised and raised["值对象"] == name then
            local now, later = lineOf(raised, levelOf(raised)), lineOf(raised, levelOf(raised) + 1)
            extra = (later and tonumber(later["加成值"]) or 0) - (now and tonumber(now["加成值"]) or 0)
        end
        return number(FINAL, name) + extra
    end

    local function reward(room, raised)
        return (value(room, BASE, raised) + value(room, SUPER, raised)) * (1 + share(P_BASE, raised))
            * (owns("2倍基础金币产量") and 2 or 1)
    end
    local function cloneIncome(room, raised)
        local track = Rooms.getBestTrack(room)
        if not track then
            return 0
        end
        local clones = Rooms.getRoomCloneCount(room)
        if raised and raised == techs[room][CLONE] then
            clones += 1
        end
        local each = reward(room, raised) * (value(room, MULTIPLIER, raised) + share(P_MULTIPLIER, raised))
            * (1 + value(room, CLONE_SIZE, raised) + share(P_SIZE, raised))
        local lap = math.max(Tracks.getTrackDuration(track), 0.1) / (1 + value(room, CLONE_SPEED, raised) + share(P_SPEED, raised))
        return math.ceil(each) / lap * clones * (owns("2倍克隆人产量") and 2 or 1)
    end

    local lapTimes, trouble = {}, {} -- room -> s of our last run; room -> { until, count }
    local plans = {}
    local function blocked(room)
        return trouble[room] and trouble[room].rest and os.clock() < trouble[room].rest
    end

    local function tweens()
        return settings.style == "Tween"
    end
    -- The least seconds a Tween run may take in a room.
    local boards = {} -- room -> the slowest time on its global board
    table.insert(connections, References.getRemoteEvent("房间", "同步房间排行榜").OnClientEvent:Connect(function(room, kind, list)
        if kind == "全局" and type(list) == "table" then
            local slowest = 0
            for _, entry in ipairs(list) do
                slowest = math.max(slowest, tonumber(entry["最佳时间"]) or 0)
            end
            boards[tostring(room)] = slowest
        end
    end))
    local asked = {}
    local function floorOf(room)
        if not asked[room] then
            asked[room] = true
            Rooms.requestWorldRecordSync(room)
            fire("房间", "请求同步房间排行榜", room, "全局")
            local limit = os.clock() + 3
            while (not boards[room] or not Rooms.getWorldBestTrack(room)) and os.clock() < limit do
                task.wait(0.1)
            end
        end
        local track = Rooms.getWorldBestTrack(room)
        if not track and not boards[room] then
            return RECORD_GUESS
        end
        return math.max(track and Tracks.getTrackDuration(track) * RECORD_MARGIN or 0, (boards[room] or 0) * BOARD_MARGIN)
    end

    -- The route through a room, planned again when the body or the course changed.
    local function routeOf(room)
        local able = body()
        if not able then
            return nil, "no character"
        end
        local terrain = techs[room] and techs[room][TERRAIN]
        local key = ("%s %.1f %.1f %.0f %s"):format(tweens() and "tween " .. settings.speed or "walk", able.speed, able.height, able.gravity, terrain and levelOf(terrain) or 0)
        local known = plans[room]
        if not known or known.key ~= key or (not known.route and os.clock() - known.at > 60) then
            local route, why = Course.plan(room, able)
            if tweens() then
                if not route then
                    route, why = Course.plan(room, Course.stride(able))
                end
                if route then
                    route.seconds = math.max(Course.length(route) / settings.speed, floorOf(room))
                end
            end
            known = { key = key, route = route, why = why, at = os.clock() }
            plans[room] = known
        end
        return known.route, known.why
    end

    local function runIncome(room, raised)
        if not settings.run or blocked(room) or not Rooms.isRoomUnlocked(room) then
            return 0
        end
        local known = plans[room]
        local seconds = lapTimes[room] or known and known.route and known.route.seconds
        return seconds and reward(room, raised) / (seconds + OVERHEAD) or 0
    end
    local function total(raised)
        local sum, best = 0, 0
        for _, room in ipairs(order) do
            if Rooms.isRoomUnlocked(room) then
                sum += cloneIncome(room, raised)
                best = math.max(best, runIncome(room, raised))
            end
        end
        return sum + best, best
    end

    local refused = {} -- what the server did not sell -> when to ask again
    local function offers()
        local list = {}
        local now, active = total()
        for _, room in ipairs(order) do
            if Rooms.isRoomUnlocked(room) and Rooms.getBestTime(room) then
                for kind, tech in pairs(techs[room]) do
                    local level = levelOf(tech)
                    local line = lineOf(tech, level)
                    local price = line and tonumber(line["价格"])
                    if price and price > 0 and level < topLevel(tech) and (refused[tech.Index] or 0) < os.clock() then
                        local gain
                        if kind == SPEED then
                            local walk = number(FINAL, P_WALK)
                            gain = now * 0.8 * (share(P_WALK, tech) - walk + 0.0001) / (1 + walk)
                        elseif kind == TERRAIN then
                            gain = settings.terrain and cloneIncome(room) * 0.03 or 0
                        else
                            gain = total(tech) - now
                            if gain <= 0 and price < now * 60 then
                                gain = price / 900 -- double jump, dash, chest luck: when it costs next to nothing
                            end
                        end
                        if gain > 0 then
                            table.insert(list, { room = room, tech = tech, price = price, gain = gain, name = kind == TERRAIN and "Change Terrain" or tostring(tech["名称"]):gsub("<.->", "") })
                        end
                    end
                end
            elseif not Rooms.isRoomUnlocked(room) then
                if settings.unlock and (refused[room] or 0) < os.clock() and (not settings.run or routeOf(room)) then
                    local first = value(room, BASE)
                    local lap = plans[room] and plans[room].route and plans[room].route.seconds or GUESS
                    local gain = math.max(first / (lap + OVERHEAD) - active, 0) + first * 0.2 * 5 / lap
                    table.insert(list, { room = room, unlock = true, price = RoomTable[room]["解锁价格"], gain = gain, name = title(room) })
                end
                break -- rooms open one after the other
            end
        end
        return list, now
    end

    -- What to buy now (nil: nothing yet) and what is being saved for.
    local function choose(only)
        local list, income = offers()
        local goal
        for _, offer in ipairs(list) do
            if not goal or offer.price / offer.gain < goal.price / goal.gain then
                goal = offer
            end
        end
        if not goal then
            return nil, nil, income
        end
        local have = coins()
        if goal.price <= have then
            if not only or goal.room == only or goal.unlock then
                return goal, goal, income
            end
            return nil, goal, income
        end
        local best
        local wait = (goal.price - have) / math.max(income, 0.01)
        for _, offer in ipairs(list) do
            if offer.price <= have and (not only or offer.room == only or offer.unlock)
                and (goal.price - have + offer.price) / (income + offer.gain) < wait
                and (not best or offer.price / offer.gain < best.price / best.gain) then
                best = offer
            end
        end
        return best, goal, income
    end
    brain.choose = choose

    local function waitFor(test, seconds)
        local limit = os.clock() + seconds
        while running and os.clock() < limit do
            if test() then
                return true
            end
            task.wait(0.05)
        end
        return test()
    end

    local function enter(room)
        if Rooms.getCurrentRoomIndex() == room then
            return true
        end
        info.status = "Going to " .. title(room)
        fire("房间", "请求进入", room)
        local there = waitFor(function()
            return Rooms.getCurrentRoomIndex() == room
        end, 5)
        task.wait(0.8)
        waitFor(function() -- the game drops the character in from above
            local _, humanoid = body()
            local model = Course.room(room)
            local middle = model and model:FindFirstChild("定位器")
            return humanoid ~= nil and humanoid.FloorMaterial ~= Enum.Material.Air
                and (not middle or (humanoid.RootPart.Position - middle.Position).Magnitude < 60)
        end, 3)
        return there
    end

    local buying = false
    local function buy(offer)
        if offer.unlock then
            Rooms.requestUnlockRoom(offer.room)
            if not waitFor(function()
                return Rooms.isRoomUnlocked(offer.room)
            end, 3) then
                refused[offer.room] = os.clock() + 60
                return false
            end
            note("Unlocked " .. offer.name)
            return true
        end
        local before = levelOf(offer.tech)
        local at
        if offer.tech["类型"] == CLONE then
            local _, humanoid = body()
            at = humanoid and humanoid.RootPart.Position
        end
        fire("玩家科技", "升级", offer.tech.Index, at)
        if not waitFor(function()
            return levelOf(offer.tech) > before
        end, 2) then
            refused[offer.tech.Index] = os.clock() + 30
            return false
        end
        note(("%s: %s %d"):format(title(offer.room), offer.name, before + 1))
        return true
    end

    -- Buys what is sold in the room we stand in.
    local function shop()
        if buying or not settings.upgrade then
            return
        end
        buying = true
        local ok, problem = pcall(function()
            for _ = 1, 30 do
                local here = Rooms.getCurrentRoomIndex()
                local offer, goal, income = choose(here)
                info.perSecond = income
                info.goal = goal
                if not running or not settings.upgrade or not offer or not buy(offer) then
                    break
                end
                task.wait(0.1)
            end
        end)
        buying = false
        if not ok then
            Logger.error("Shop: " .. tostring(problem))
        end
    end

    -- Chests and gear -----------------------------------------------------------------------------------

    local function openChest()
        local chest = Chests.getHeldChestData()
        if chest and (tonumber(chest["价格"]) or math.huge) <= coins() * settings.chestshare / 100 then
            Chests.requestOpenHeldChest()
            note("Opened " .. tostring(chest["表数据"]["名称"]))
            task.wait(3)
        end
    end
    local function wearBest()
        local best = {}
        for _, item in Gear.getBackpack() do
            local score = item["品质"] * 100
            for _, line in item["词条"] do
                score += 10 + line["系数"]
            end
            local slot = item["类型ID"]
            if not best[slot] or score > best[slot].score then
                best[slot] = { score = score, id = item["索引"] }
            end
        end
        for _, item in pairs(best) do
            if not Gear.isEquipped(item.id) then
                fire("玩家装备", "请求穿戴", item.id)
                task.wait(0.5)
            end
        end
    end

    local function claim()
        local offline = References.getUIObject("离线奖励界面")
        if offline and offline.Visible then
            fire("玩家离线奖励", "领取")
            note("Offline reward claimed")
        end
        local daily = References.getUIObject("7日奖励")
        if daily then
            local buttons = References.getModuleScript("UI基础").getSortedChildList(daily["背景"]["领取按钮列表"], "Frame")
            for day, frame in ipairs(buttons) do
                if frame["按钮"].Visible then
                    fire("7日奖励", "领取", day)
                    note("Daily reward " .. day .. " claimed")
                    task.wait(1)
                    if daily.Visible then
                        References.getSignal("UI", "关闭7日奖励界面"):Fire()
                    end
                    break
                end
            end
        end
    end

    -- Running --------------------------------------------------------------------------------------------

    local controls
    pcall(function()
        controls = require(player.PlayerScripts.PlayerModule):GetControls()
    end)
    local steering = 0 -- until when the player has the character
    local function mine()
        if controls then
            local ok, vector = pcall(controls.GetMoveVector, controls)
            if ok and vector and vector.Magnitude > 0.2 then
                steering = os.clock() + 4
            end
        end
        return os.clock() >= steering
    end
    local function alive()
        return running and settings.run and mine() and not Rooms.isClientDeathInProgress()
    end

    local function ground(humanoid)
        return humanoid.RootPart.Position - Vector3.new(0, 3, 0)
    end

    local function giveUp(room, why)
        local entry = trouble[room] or { count = 0 }
        trouble[room] = entry
        entry.count += 1
        info.failed += 1
        info.status = title(room) .. ": " .. why
        note(info.status)
        if entry.count >= 5 then
            entry.count = 0
            entry.rest = os.clock() + 300
        end
    end

    -- Walks or flies a route.
    local function follow(route, room)
        if tweens() then
            return Course.fly(route, settings.speed, room and floorOf(room), alive)
        end
        return Course.walk(route, alive)
    end

    -- One run. True when the game accepted it.
    local function run(room)
        if not enter(room) then
            giveUp(room, "could not get in")
            return false
        end
        local able, humanoid = body()
        if not able then
            task.wait(1)
            return false
        end
        if Course.onCourse(room, ground(humanoid)) and not Rooms.isRaceRunning() then
            fire("房间", "请求离开", room) -- back to the ready area
            waitFor(function()
                return Rooms.getCurrentRoomIndex() ~= room
            end, 4)
            task.wait(0.6)
            if not enter(room) then
                giveUp(room, "could not get back")
                return false
            end
            able, humanoid = body()
            if not able then
                return false
            end
        end

        info.status = "Finding a way through " .. title(room)
        local route, why = routeOf(room)
        if not route then
            giveUp(room, why or "no way through")
            trouble[room].rest = os.clock() + 300
            return false
        end
        local previous = Rooms.getLastFinishData()
        previous = previous and previous["比赛请求序号"]
        local done
        for try = 1, 4 do
            able, humanoid = body()
            if not able or not alive() then
                return false
            end
            local onCourse = Course.onCourse(room, ground(humanoid))
            if onCourse and Rooms.isRaceRunning() then
                -- a checkpoint put us back on the course
                route, why = Course.plan(room, able, ground(humanoid))
                if not route and tweens() then
                    route, why = Course.plan(room, Course.stride(able), ground(humanoid))
                end
                if not route then
                    break
                end
            elseif onCourse then
                break
            else
                route = routeOf(room)
                local way = route and Course.approach(room, able, ground(humanoid), route.entry)
                done, why = false, "cannot reach the start"
                if way then
                    done, why = follow(way)
                end
            end
            if onCourse or done then
                info.status = "Running " .. title(room) .. (try > 1 and " (again)" or "")
                done, why = follow(route, room)
                if not done and Rooms.isClientDeathInProgress() then
                    why = "fell"
                end
            end
            if done or not running or not settings.run or not mine() then
                break
            end
            -- fell: the game puts the character back
            waitFor(function()
                return not Rooms.isClientDeathInProgress()
            end, 4)
            task.wait(0.7)
        end
        if not mine() then
            info.status = "You are steering"
            return false
        end
        if not done then
            if running and settings.run then
                giveUp(room, why or "failed")
            end
            return false
        end
        local paid = waitFor(function()
            local data = Rooms.getLastFinishData()
            return data and data["比赛请求序号"] ~= previous
        end, 3)
        if not paid then
            giveUp(room, "the finish did not count")
            return false
        end
        local data = Rooms.getLastFinishData()
        local record = lapTimes[room]
        lapTimes[room] = tonumber(data["当前用时"])
        trouble[room] = nil
        info.runs += 1
        info.lap = lapTimes[room]
        if data["是否破纪录"] and (not record or lapTimes[room] < record - 0.1) then
            note(("New best in %s: %.1f s"):format(title(room), lapTimes[room]))
        end
        return true
    end

    -- Which room to run next.
    local function pick()
        local best, bestPay
        local wanted = order[tonumber(string.match(tostring(settings.room), "%d+")) or 0]
        if wanted and Rooms.isRoomUnlocked(wanted) and not blocked(wanted) and routeOf(wanted) then
            return wanted
        end
        for _, room in ipairs(order) do
            if Rooms.isRoomUnlocked(room) and not blocked(room) then
                local route = routeOf(room)
                if route then
                    local record = Rooms.getBestTime(room)
                    if not record then
                        return room -- the first run opens the room's shop and its clones
                    end
                    local pay = runIncome(room)
                    -- a better best run makes every clone of the room faster
                    local expected = (lapTimes[room] or route.seconds) * 0.99
                    if plans[room].tried ~= plans[room].key and route.seconds < record * 0.96 then
                        expected = route.seconds
                        pay += cloneIncome(room) * (record / expected - 1) * 600 / (expected + OVERHEAD)
                    end
                    if not bestPay or pay > bestPay then
                        best, bestPay = room, pay
                    end
                end
            end
        end
        return best
    end

    local function autopilot()
        -- something in another room is worth the trip
        if settings.upgrade then
            shop()
            local offer = choose()
            -- a trip costs about TRIP seconds of income
            if offer and not offer.unlock and offer.room ~= Rooms.getCurrentRoomIndex()
                and offer.gain * 600 > info.perSecond * TRIP and enter(offer.room) then
                buy(offer)
                shop()
            end
        end
        local room = pick()
        if not room then
            info.status = "No room I can run right now"
            for _, known in ipairs(order) do
                if Rooms.isRoomUnlocked(known) and plans[known] and plans[known].why then
                    info.status = title(known) .. ": " .. plans[known].why
                end
            end
            task.wait(3)
            return
        end
        if run(room) and plans[room] then
            plans[room].tried = plans[room].key
        else
            task.wait(0.5)
        end
    end

    -- Loops ----------------------------------------------------------------------------------------------

    local function loop(seconds, step)
        task.spawn(function()
            while running do
                local ok, problem = pcall(step)
                if not ok and running then
                    info.status = "Something went wrong, trying again"
                    Logger.error(tostring(problem))
                    task.wait(3)
                end
                task.wait(seconds)
            end
        end)
    end

    local lastCoins = coins()
    local wallet = References.getPlayerValueObject("货币", "金币")
    if wallet then
        table.insert(connections, wallet.Changed:Connect(function(now)
            info.earned += math.max(now - lastCoins, 0)
            lastCoins = now
        end))
    end

    loop(0.2, function()
        if not settings.run then
            info.status = settings.upgrade and "Buying upgrades in this room" or "Nothing is on"
            info.kind = settings.upgrade and "run" or "idle"
            task.wait(0.3)
        elseif not mine() then
            info.status, info.kind = "You are steering", "pause"
            task.wait(0.3)
        else
            info.kind = "run"
            autopilot()
        end
    end)
    loop(1, shop)
    loop(1, function()
        local rooms, income = {}, 0
        for place, room in ipairs(order) do
            local line = { name = "Room " .. place }
            if Rooms.isRoomUnlocked(room) then
                local record = Rooms.getBestTime(room)
                local each = cloneIncome(room)
                income += each
                line.best, line.clones, line.income, line.resting = record, Rooms.getRoomCloneCount(room), each, blocked(room)
                line.here = Rooms.getCurrentRoomIndex() == room
            else
                line.price = RoomTable[room]["解锁价格"]
            end
            rooms[place] = line
        end
        info.rooms, info.clones, info.coins = rooms, income, coins()
        if not settings.upgrade then
            info.perSecond, info.goal = total(), nil
        end
        local goal = info.goal
        info.goalText = goal and (goal.unlock and "Unlock " .. goal.name or ("%s, %s"):format(goal.name, title(goal.room))) or nil
        info.goalPrice = goal and goal.price or nil
    end)
    loop(5, function()
        if settings.chests then
            openChest()
        end
        if settings.gear then
            wearBest()
        end
        if settings.claims then
            claim()
        end
    end)
    table.insert(connections, player.Idled:Connect(function()
        if settings.afk then
            -- the game sends idle players to a new server after 15 minutes
            local user = game:GetService("VirtualUser")
            user:CaptureController()
            user:ClickButton2(Vector2.new())
        end
    end))

    function brain.stop()
        running = false
        for _, connection in ipairs(connections) do
            connection:Disconnect()
        end
    end
    brain.currentRoom = function()
        local room = Rooms.getCurrentRoomIndex()
        return room ~= LOBBY and room or nil
    end
    return brain
end
