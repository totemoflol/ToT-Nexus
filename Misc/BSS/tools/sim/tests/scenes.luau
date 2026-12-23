-- One situation per run, SCENE = its name: things that go wrong in the game, and what may not follow.
SIM.layoutEvery = 0
local world = SIM.w
local PINE = world.fields["Pine Tree Forest"] -- the far field most scenes are about
local pine = Vector3.new(PINE[1], PINE[2] + 3, PINE[3])
local runs, shares = {}, {} -- how often each job started, and its part of the time

local function play(seconds)
    local Runner = SIM.require("Features/Runner")
    local last = nil
    local stop = NOW + seconds
    while NOW < stop do
        SIM.step(1 / 30)
        local job = Runner.current()
        local name = job and job.Name or "none"
        shares[name] = (shares[name] or 0) + 1 / 30 / seconds
        if name ~= last then
            last = name
            runs[name] = (runs[name] or 0) + 1
        end
    end
    local list = {}
    for name, share in pairs(shares) do
        table.insert(list, ("%s %.0f%% (%d runs)"):format(name, share * 100, runs[name]))
    end
    table.sort(list)
    SIM.print("jobs: " .. table.concat(list, ", "))
end

local function lockPine()
    world.locked = { ["Pine Tree Forest"] = 50 } -- the player has 30 bees
end

local function checkSentBack(most)
    local count = world.sentBack or 0
    SIM.check(("sent back %d times, at most %d"):format(count, most), count <= most)
end

local SCENES = {}

-- a planter slot in a field behind a bee gate
function SCENES.planter()
    lockPine()
    local config = SIM.settings("planters.enabled=true")
    config.set("planters.slot1", { enabled = true, planter = "Paper Planter", field = "Pine Tree Forest", hours = 1 })
    play(240)
    checkSentBack(4)
    SIM.check("farming goes on", (shares.Autofarm or 0) > 0.4)
end

-- a puffshroom behind a bee gate
function SCENES.puffshroom()
    lockPine()
    local model = world.mk("Model", { Name = "Puffshroom" }, world.puffshrooms)
    local stem = world.mk("Part", {
        Name = "Puffball Stem",
        Position = pine,
        Size = Vector3.new(4, 6, 4),
        Anchored = true,
    }, model)
    local gui = world.mk("BillboardGui", {}, (world.mk("Attachment", { Name = "Gui" }, stem)))
    world.mk("TextLabel", { Text = "Rare Puffshroom" }, gui)
    world.mk("TextLabel", { Text = "Lvl 5" }, gui)
    SIM.settings("puffshrooms.enabled=true")
    play(240)
    checkSentBack(4)
    SIM.check("farming goes on", (shares.Autofarm or 0) > 0.4)
end

-- Vicious Bee behind a bee gate
function SCENES.vicious()
    lockPine()
    world.monster("Vicious Bee (Lvl 5)", pine, { hp = 9000, still = true })
    SIM.settings("combat.killvicious=true")
    play(60)
    checkSentBack(3)
    SIM.check("farming goes on", (shares.Autofarm or 0) > 0.4)
end

-- Vicious Bee wins every time
function SCENES.lostfight()
    world.monster("Vicious Bee (Lvl 5)", pine, { hp = 700 })
    SIM.settings("combat.killvicious=true;combat.autostinger=true;combat.stingers=true")
    play(60)
    SIM.check("gives up after 3 deaths", world.deaths <= 3)
    local arrived, used = SIM.logged("reached Vicious Bee"), SIM.logged("Used a Stinger")
    SIM.check("the Stinger is used on arrival", used ~= nil and arrived ~= nil and used.t >= arrived.t)
end

-- the followed player stands behind a bee gate
function SCENES.follow()
    lockPine()
    local friend, record = SIM.newInst("Player")
    record.p.Name = "Friend"
    friend.Parent = SIM.service("Players")
    local model = world.mk("Model", { Name = "Friend" }, workspace)
    world.mk("Part", {
        Name = "HumanoidRootPart",
        Position = pine,
        Size = Vector3.new(2, 2, 1),
        Anchored = true,
        CanCollide = false,
    }, model)
    world.mk("Humanoid", {}, model)
    record.p.Character = model
    SIM.settings("autofarm.enabled=false;follow.player=Friend;follow.enabled=true")
    play(60)
    checkSentBack(3)
end

-- the bag fills up on the way to a quest giver
function SCENES.quest()
    world.capacity.p.Value = 200000
    world.digRate = 60000
    SIM.settings("autoquest.enabled=true")
    play(120)
    SIM.check("a quest giver is visited", (runs.Quests or 0) > 0)
    SIM.check("honey is made", (runs.Converting or 0) > 0)
end

-- the wind shrine cannot be reached: nothing may be donated from afar
function SCENES.shrine()
    lockPine()
    local shrine = world.NPCs["Wind Shrine"]
    shrine.Platform.CFrame = CFrame.new(PINE[1], 70, PINE[3])
    SIM.settings("toys.windshrine=true")
    play(120)
    checkSentBack(4)
    SIM.check("nothing is donated", SIM.sent.WindShrineDonation == nil)
end

-- a finished Blender order while Auto Progression is off
function SCENES.blender()
    world.stats.BlenderState = { Recipe = "BlueExtract", Count = 1, StartTime = -9000 }
    SIM.badges = 20
    play(60)
    SIM.check("the order is left alone", #world.calls == 0)
end

-- toys while Auto Progression runs
function SCENES.toys()
    local config = SIM.settings("toys.enabled=true;progression.enabled=true")
    config.set("toys.list", { ["Free Robo Pass Dispenser"] = true, ["Wealth Clock"] = true })
    play(60)
    SIM.check("the Wealth Clock is used", SIM.logged("Used Wealth Clock") ~= nil)
end

-- the hive cannot be reached by the Hive builder
function SCENES.builder()
    world.digRate = 0 -- the bag stays empty: only the builder has a reason to go there
    local config = SIM.settings("hive.rjbudget=100;hive.protect=Nothing")
    config.set("hive.plancells", { ["1,1"] = "Precise", ["2,1"] = "Tadpole" })
    SIM.run(15)
    local worldStep = SIM.world
    SIM.world = function(dt)
        local position = world.charPos()
        if position and position.Z > 300 then
            SIM.ch.root.p.CFrame = CFrame.new(-115, 5.9, 200)
            world.sentBack = (world.sentBack or 0) + 1
        end
        worldStep(dt)
    end
    config.set("hive.autobuild", true)
    play(60)
    checkSentBack(4)
    SIM.check("farming goes on", (shares.Autofarm or 0) > 0.4)
end

-- a Werewolf that stops at the edge of its area, 28 studs from the middle, its Target going on and off (seen live)
function SCENES.standoff()
    local field = world.fields["Sunflower Field"]
    SIM.run(20) -- until the farmer is there
    local wolf = world.monster("Werewolf (Lvl 7)", Vector3.new(field[1] + 28, field[2] + 3, field[3]), { hp = 9000, still = true })
    local worldStep = SIM.world
    SIM.world = function(dt)
        worldStep(dt)
        if NOW % 2 < 1 then
            wolf.target.p.Value = nil
        end
    end
    local flights, digRate = 0, world.digRate
    world.digRate = 0 -- a full bag may not be what ends the fight
    world.stats.Pollen = 0
    SIM.settings("combat.avoidmobs=true")
    play(30)
    world.digRate = digRate
    SIM.check("the fight is given up", SIM.logged("cannot reach you") ~= nil)
    local bag = SIM.require("Game/Player").pollen()
    local Movement = SIM.require("Game/Movement")
    local to = Movement.to
    Movement.to = function(target, options)
        flights += options and options.mode == "Tween" and 1 or 0
        return to(target, options)
    end
    play(20)
    SIM.check(("%d flights to the middle, at most 4"):format(flights), flights <= 4)
    SIM.check("pollen is collected again", SIM.require("Game/Player").pollen() > bag)
end

SIM.boot()
SIM.run(3)
SIM.settings("autofarm.enabled=true;autofarm.field1=Sunflower Field")
SCENES[SCENE]()
SIM.printLogs(4, LOG_LINES or 40)
SIM.report()
