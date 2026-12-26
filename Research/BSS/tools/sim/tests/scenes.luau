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

-- What the game's shops and its Blender ask, read live on 2026-12-24 (honey first).
local SHOP = {
    Accessory = {
        ["Elite Blue Guard"] = { 5e6, { "BlueExtract", 3 }, { "Blueberry", 50 }, { "RoyalJelly", 5 }, { "MoonCharm", 15 } },
        ["Beekeeper's Boots"] = { 15e6, { "Oil", 5 }, { "BlueExtract", 3 }, { "RedExtract", 3 } },
        ["Beekeeper's Mask"] = { 20e6, { "Enzymes", 5 }, { "Glue", 3 }, { "Glitter", 1 } },
        ["Honeycomb Belt"] = { 75e6, { "Enzymes", 50 }, { "Glue", 50 }, { "Oil", 25 } },
        ["Bubble Mask"] = { 100e6, { "Blueberry", 500 }, { "BlueExtract", 50 }, { "Oil", 25 }, { "Glitter", 15 } },
        ["Cobalt Guard"] = { 200e6, { "BlueExtract", 100 }, { "Stinger", 100 }, { "Enzymes", 50 }, { "Glitter", 25 } },
        ["Porcelain Port-O-Hive"] = { 250e6, { "Glitter", 3 }, { "SoftWax", 3 }, { "MoonCharm", 10 } },
        ["Diamond Mask"] = { 5e9, { "BlueExtract", 250 }, { "Oil", 150 }, { "Glitter", 100 }, { "Comforting Vial", 1 } },
        ["Coconut Clogs"] = { 10e9, { "Coconut", 150 } },
        ["Petal Belt"] = { 15e9, { "SpiritPetal", 1 } },
        ["Coconut Canister"] = { 25e9, { "Coconut", 150 } },
    },
    Collector = {
        ["Porcelain Dipper"] = { 150e6 },
        ["Tide Popper"] = { 2.5e12, { "BlueExtract", 1500 }, { "Stinger", 150 } },
    },
    Sprinkler = {
        ["Silver Soakers"] = { 22222222 },
        ["Golden Gushers"] = { 333333333 },
        ["Diamond Drenchers"] = { 4444444444 },
        ["The Supreme Saturator"] = { 55555555555 },
    },
}
local BLENDER = {
    Enzymes = { { "Pineapple", 50 }, { "RoyalJelly", 10 } },
    Glue = { { "Gumdrops", 50 }, { "RoyalJelly", 10 } },
    Oil = { { "SunflowerSeed", 50 }, { "RoyalJelly", 10 } },
    BlueExtract = { { "Blueberry", 50 }, { "RoyalJelly", 10 } },
    RedExtract = { { "Strawberry", 50 }, { "RoyalJelly", 10 } },
    Gumdrops = { { "Blueberry", 3 }, { "Strawberry", 3 }, { "Pineapple", 3 } },
    MoonCharm = { { "Pineapple", 5 }, { "Gumdrops", 5 }, { "RoyalJelly", 1 } },
    Glitter = { { "MoonCharm", 25 }, { "MagicBean", 1 } },
    SoftWax = { { "Honeysuckle", 5 }, { "Oil", 1 }, { "Enzymes", 1 }, { "RoyalJelly", 10 } },
}
local function openShop()
    local function materials(items, list)
        for _, item in ipairs(items) do
            if type(item) == "table" then
                table.insert(list, { Type = item[1], Category = "Eggs", Amount = item[2] })
            end
        end
        return list
    end
    for category, items in pairs(SHOP) do
        world.prices[category] = world.prices[category] or {}
        for name, item in pairs(items) do
            world.prices[category][name] = materials(item, { { Category = "Honey", Amount = item[1] } })
        end
    end
    for name, items in pairs(BLENDER) do
        world.recipes[name] = { Ingredients = materials(items, {}), Time = 300 }
    end
    SIM.invoke.ItemPackageEvent = function(action, package)
        local price = action == "Purchase" and SHOP[package.Category] and SHOP[package.Category][package.Type]
        if price then
            if world.honey.p.Value < price[1] then
                return false
            end
            world.honey.p.Value -= price[1]
            for index = 2, #price do
                world.stats.Eggs[price[index][1]] -= price[index][2]
            end
            table.insert(world.stats.Accessories, package.Type)
        end
        return true
    end
end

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
    world.monster("Vicious Bee (Lvl 5)", pine + Vector3.new(0, 10, 0), { hp = 60000, still = true, thorns = 1, dps = 20 })
    world.noCircles, world.hidden = true, world.mk("Folder", { Name = "Hidden" }, workspace) -- no circle is seen: every thorn hits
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
    world.stats.Badges = { Old = 20 }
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
    SIM.settings("combat.avoidmobs=true;combat.unstickmobs=false") -- the old rule; the trips out and back in: scene stuckmob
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

-- Experimental (owner 2026-12-26): a mob that has not died after 20 s and takes no hits is stuck: out of the field and back in;
-- one that is being hit, however slowly, is fought on; after a kill the drops are picked up. Test build only: the normal build
-- (run without BETA) has to behave as before.
function SCENES.stuckmob()
    local beta = SIM.require("Configuration/Beta").isBeta()
    local field = world.fields["Sunflower Field"]
    local middle = Vector3.new(field[1], field[2] + 3, field[3])
    SIM.run(20) -- until the farmer is there
    world.digRate = 0 -- a full bag may not be what ends a fight
    world.stats.Pollen = 0
    SIM.settings("combat.avoidmobs=true")
    -- stuck: stands at the edge, out of reach, and the bees never hit it
    local wolf = world.monster("Werewolf (Lvl 7)", middle + Vector3.new(28, 0, 0), { hp = 9000, still = true })
    local farthest = 0
    local worldStep = SIM.world
    SIM.world = function(dt)
        worldStep(dt)
        local at = world.charPos()
        if at then
            farthest = math.max(farthest, Vector3.new(at.X - middle.X, 0, at.Z - middle.Z).Magnitude)
        end
    end
    play(95)
    local out1, out2 = SIM.logged("back in (1 of 2)"), SIM.logged("back in (2 of 2)")
    if beta then
        SIM.check("a stuck mob: out of the field and back in, twice", out1 ~= nil and out2 ~= nil)
        SIM.check(("the character really left the field (%.0f studs from the middle)"):format(farthest), farthest > 60)
        SIM.check("then it is left alone as before", SIM.logged("cannot reach you") ~= nil)
        SIM.check("not before the 20 s", out1 == nil or out1.t - 120 >= 19)
        local trips = 0
        for _, entry in ipairs(LOGS) do
            if tostring(entry.text):find("back in (", 1, true) then
                trips += 1
            end
        end
        SIM.check(("two trips in all for the stuck one, not two a fight (%d)"):format(trips), trips == 2)
    else
        SIM.check("the normal build does not go out and back in", out1 == nil)
        SIM.check("and leaves it alone as before", SIM.logged("cannot reach you") ~= nil)
    end
    -- slow but being hit: a weak hive's kill that takes most of a minute (the bees take 25 a second); the stuck one wanders off first
    wolf.root.p.CFrame = CFrame.new(5000, 5, 5000)
    play(5)
    local kills = world.kills or 0
    world.monster("Ladybug (Lvl 1)", middle + Vector3.new(-12, 0, 6), { hp = 1200, speed = 6, hit = 2 }) -- about 50 s: under the 60 s after which a chaser counts as winning
    play(90)
    SIM.check("the slow kill is done", (world.kills or 0) > kills)
    local again = false
    for _, entry in ipairs(LOGS) do
        if entry.t > 120 + 95 and tostring(entry.text):find("back in (", 1, true) then
            again = true
        end
    end
    SIM.check("a mob that is being hit is never left for the trip out", not again)
    local picked = SIM.logged("drops after")
    if beta then
        SIM.check("the drops are picked up after the kill", picked ~= nil)
    else
        SIM.check("the normal build does not stay for them", picked == nil)
    end
    SIM.check("no death", (world.deaths or 0) == 0)
end

-- Experimental (owner 2026-12-26): the hive drawn by ToT Hub. Red = a slot that is not unlocked, blue = a bee planned on one
-- (built when the slot is), yellow = a planned bee not there yet. Farming goes on. The normal build keeps the old editor.
function SCENES.hivedesigner()
    local beta = SIM.require("Configuration/Beta").isBeta()
    local HivePlans = SIM.require("Features/Hive/HivePlans")
    local Designer = SIM.require("UI/HiveDesigner")
    local Runner = SIM.require("Features/Runner")
    SIM.settings("ui.animations=false;ui.theme=ToT")
    local window = SIM.window()
    SIM.layoutEvery = 1
    SIM.run(8)
    window.TabsByName.Hive:Select()
    SIM.run(1)
    local function label(root, text)
        return SIM.find(root, function(object)
            return object.Name == "Label" and object.Text == text
        end)
    end
    local tab = window.TabsByName.Hive.Frame
    if not beta then
        SIM.check("the normal build has no designer", label(tab, "Design My Hive (EXP)") == nil and label(tab, "Design My Hive") == nil)
        SIM.check("and keeps the editor on the real hive", label(tab, "Edit On My Hive") ~= nil)
        return
    end
    SIM.check("the test build has no editor on the real hive", label(tab, "Edit On My Hive") == nil)
    local open = label(tab, "Design My Hive (EXP)")
    SIM.check("the button is marked (EXP)", open ~= nil)
    SIM.press(open.Parent)
    SIM.run(2)
    local gui
    for _, child in ipairs(gethui():GetChildren()) do
        gui = child.Name == "AtlasXHiveDesigner" and child or gui
    end
    SIM.check("open, the window is away", Designer.isOpen() and gui ~= nil and not window.Visible)
    local cells = 0
    for _, object in ipairs(gui:GetDescendants()) do
        cells += object.Name:match("^Cell_%d,%d+$") and 1 or 0
    end
    SIM.check(("all 50 slots (%d)"):format(cells), cells == 50)
    local function cell(key)
        return SIM.named(gui, "Cell_" .. key)
    end
    local function rim(key)
        local color = cell(key).Rim:FindFirstChild("Part").BackgroundColor3
        return math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5)
    end
    local function is(key, r, g, b)
        local cr, cg, cb = rim(key)
        return cr == r and cg == g and cb == b
    end
    local panel, hive = SIM.named(gui, "Panel"), SIM.named(gui, "Hive")
    local screen = gui.AbsoluteSize
    SIM.check("hive and panel do not overlap", hive.AbsolutePosition.X + hive.AbsoluteSize.X <= panel.AbsolutePosition.X)
    SIM.check("all on the screen", hive.AbsolutePosition.X >= 0 and hive.AbsolutePosition.Y >= -40 and hive.AbsolutePosition.Y + hive.AbsoluteSize.Y <= screen.Y)
    -- slots 36 to 50 are not unlocked (SIM.slots 35), 30 bees
    SIM.check("a slot that is not unlocked is red", is("1,8", 220, 38, 38) and is("5,10", 220, 38, 38))
    SIM.check("the hive as it is: its bees are there, no colour", cell("1,1").Bee.Text ~= "" and is("1,1", 120, 78, 20))
    SIM.check("it says how many are unlocked", SIM.named(hive, "Foot").Text:find("35 of 50", 1, true) ~= nil)
    local function bee(name)
        return SIM.find(panel, function(object)
            return object.Name == "Label" and object.Text == name and object.Parent.Name == "Choice"
        end).Parent
    end
    local function tap(object)
        SIM.press(object, TOUCH)
        SIM.run(0.3)
    end
    tap(cell("1,8"))
    tap(bee("Hasty"))
    tap(cell("1,7")) -- an empty cell that is unlocked
    tap(bee("Rad"))
    tap(cell("1,1")) -- the chosen cell has a white edge: choose another
    local plan = HivePlans.current()
    SIM.check("both are in the plan", plan["1,8"] == "HastyBee" and plan["1,7"] == "RadBee")
    SIM.check("a bee on a slot that is not unlocked is blue: it waits", is("1,8", 59, 130, 246) and cell("1,8").Bee.Text:find("Hasty", 1, true) ~= nil)
    SIM.check("a planned bee that is not there yet is yellow", is("1,7", 250, 204, 21))
    SIM.check("the waiting one is counted", SIM.named(hive, "Foot").Text:find("1 bees wait", 1, true) ~= nil)
    SIM.check("farming went on meanwhile", Runner.current() ~= nil and Runner.current().Name ~= "Hive Editor")
    tap(label(panel, "Clear").Parent)
    SIM.check("Clear: an empty hive and an empty plan", next((HivePlans.current())) == nil and cell("1,1").Bee.Text == "" and is("1,8", 220, 38, 38))
    tap(label(panel, "Undo").Parent)
    plan = HivePlans.current()
    SIM.check("Undo: all back", plan["1,8"] == "HastyBee" and cell("1,1").Bee.Text ~= "" and is("1,8", 59, 130, 246))
    -- the slot is unlocked meanwhile: the planned bee is to be built now
    workspace.Honeycombs.Hive3.Cells["C1,8"].CellLocked.Value = false
    SIM.run(2.5)
    SIM.check("unlocked: the waiting bee is to be built (yellow)", is("1,8", 250, 204, 21))
    if SNAP then SIM.snap("designer") end
    tap(label(panel, "Done").Parent)
    SIM.check("Done: closed, the window is back", not Designer.isOpen() and window.Visible)
    SIM.check("nothing of it is left", gui.Parent == nil)
end

-- Experimental (owner 2026-12-26): reads the hive, measures the best fields and writes a whole config.
function SCENES.accountcheck()
    local beta = SIM.require("Configuration/Beta").isBeta()
    local AccountCheck = SIM.require("Features/Misc/AccountCheck")
    local Config = SIM.require("Configuration/ConfigManager")
    -- the rules alone
    local function advice(bees, level, colors, measured)
        local values = Config.snapshot()
        local groups = AccountCheck.advise({ bees = bees, level = level, top = level, gifted = 0, colors = colors, open = { "Sunflower Field" },
            fps = 40, planters = 0, measured = measured or {} }, values)
        return values, groups
    end
    local weak = advice(12, 3, { Blue = 4, Red = 4, White = 0 })
    SIM.check("a weak hive hunts nothing", not weak.combat.bugtypes.Ladybug and not weak.combat.killvicious and not weak.combat.killcrab)
    SIM.check("it farms and does quests", weak.autofarm.enabled and weak.autoquest.enabled and weak.autoquest.farm and weak.progression.enabled)
    local middle = advice(28, 7, { Blue = 8, Red = 9, White = 0 })
    SIM.check("28 bees at level 7: up to Mantis, no Werewolf", middle.combat.bugtypes.Mantis and not middle.combat.bugtypes.Werewolf and middle.progression.preset == "Balanced")
    local strong, groups = advice(50, 15, { Blue = 2, Red = 40, White = 0 }, { { field = "Rose Field", rate = 5000 }, { field = "Pepper Patch", rate = 4000 }, { field = "Clover Field", why = "a mob was there" } })
    SIM.check("50 red bees at 15: every mob, the Vicious Bee, bosses", strong.combat.bugtypes.Werewolf and strong.combat.killvicious and strong.combat.killcrab and strong.combat.crabmethod == "Tween")
    SIM.check("the red route, its boosters", strong.progression.preset:find("^Red") ~= nil and strong.toys.usebooster and strong.toys.boosters["Red Field Booster"])
    SIM.check("the best measured field is the one above, the choice keeps testing", strong.autofarm.field1 == "Rose Field" and strong.autofarm.fieldchoice == "Best For My Bees")
    SIM.check("nothing that spends Royal Jelly on bees, tickets or rolls", strong.hive.autobuild ~= true and strong.hive.roller ~= true and not strong.amulet.moon and not strong.ant.antpass)
    local said = {}
    for _, group in ipairs(groups) do
        for _, item in ipairs(group.Items) do
            table.insert(said, item)
        end
    end
    SIM.check("it says why a field was not measured", table.concat(said, "\n"):find("Clover Field was not measured", 1, true) ~= nil)
    local white = advice(30, 8, { Blue = 2, Red = 2, White = 20 })
    SIM.check("a white hive gets the white booster only", white.toys.usebooster and white.toys.boosters["Field Booster"] and not white.toys.boosters["White Field Booster"])

    if not beta then
        local window = SIM.window()
        SIM.run(4)
        local row = SIM.find(window.TabsByName.Config.Frame, function(object)
            return object:IsA("TextLabel") and object.Text:find("Check My Account", 1, true) ~= nil
        end)
        SIM.check("the normal build has no account check", row == nil)
        return
    end

    -- the whole run through its mini window, on a hive of 30 bees
    local types = SIM.require("Game/GameModules").get("BeeTypes").GetTypes()
    local comb, index = {}, 0
    for _, name in ipairs({ "Basic", "Bomber", "Rage", "Precise", "Tadpole" }) do
        for _ = 1, 6 do
            local x, y = "x" .. index % 5 + 1, "y" .. index // 5 + 1
            comb[x] = comb[x] or {}
            comb[x][y] = { Type = name, Lvl = 5, Traits = {} }
            index += 1
        end
    end
    world.stats.Honeycomb = comb
    SIM.check("the world knows the bees", types.Basic ~= nil)
    local window = SIM.window()
    SIM.layoutEvery = 1
    SIM.run(10)
    local panel
    for _, each in ipairs(SIM.panels("Config")) do
        panel = each.Title:find("Check My Account", 1, true) and each or panel
    end
    SIM.check("the row is in Settings, marked (EXP)", panel ~= nil and panel.Title:find("(EXP)", 1, true) ~= nil)
    SIM.panel("Config", panel.Title)
    local start = SIM.find(panel.Frame, function(object)
        return object.Name == "Label" and object.Text == "Start The Check"
    end)
    SIM.press(start.Parent)
    local stop = NOW + 400
    local dialog = nil
    local fields = {}
    while NOW < stop and not dialog do
        SIM.run(1)
        local now = AccountCheck.state()
        if now.step == 3 then
            fields[SIM.require("Features/Runner").status()] = true
        end
        dialog = SIM.find(window.Gui or gethui(), function(object)
            return object:IsA("TextLabel") and object.Text == "A config for this account"
        end)
    end
    local took = 400 - (stop - NOW)
    SIM.check(("a result after %.0f s"):format(took), dialog ~= nil and took < 300)
    local measured = 0
    for status in pairs(fields) do
        measured += status:find("^Account check: ") and 1 or 0
    end
    SIM.check(("fields were measured (%d steps seen)"):format(measured), measured >= 2)
    local before = Config.currentName()
    local save = SIM.find(dialog.Parent.Parent, function(object)
        return object.Name == "Label" and object.Text == "Save And Use"
    end) or SIM.find(gethui(), function(object)
        return object.Name == "Label" and object.Text == "Save And Use"
    end)
    SIM.press(save.Parent)
    SIM.run(2)
    SIM.check(("a new config is in use (%s, was %s)"):format(Config.currentName(), before), Config.currentName() ~= before and Config.currentName():find("^Checked") ~= nil)
    SIM.check("it farms the best field for the bees", Config.get("autofarm.enabled") == true and Config.get("autofarm.fieldchoice") == "Best For My Bees")
    SIM.check("30 bees at level 5: Ladybug, no Mantis", Config.get("combat.bugtypes.Ladybug") == true and Config.get("combat.bugtypes.Mantis") == false)
    SIM.check("no death meanwhile", (world.deaths or 0) == 0)
end

-- The features that stood in the tabs as " !" until 2026-12-23. The game's side of each is a
-- stand-in written from its decompiled scripts: these scenes test Atlas X's rules, not the game.

local Storage = SIM.service("ReplicatedStorage")

local function remote(name, handler)
    if not Storage.Events:FindFirstChild(name) then
        world.mk("RemoteEvent", { Name = name }, Storage.Events)
    end
    SIM.invoke[name] = handler
end

local function screenGui()
    return SIM.playerGui:FindFirstChild("ScreenGui")
end

function SCENES.natro()
    local Natro = SIM.require("Features/Farming/NatroPatterns")
    local v1 = Natro.parse([[
; a comment {
loop, %reps% {
  send {%TCFBKey% down}
  walk(4*size)
  send {%TCFBKey% up}{%TCLRKey% down}
  walk(2)
  send {%TCLRKey% up}
  loop 2
  {
    nm_Walk(1 + A_Index, AFCFBKey, AFCLRKey)
  }
}]])
    SIM.check("the old notation is read", v1 ~= nil and #v1 == 5)
    SIM.check("it starts at the bottom and goes up", v1[1][2] == 1 and v1[2][2] == -1 and v1[1][1] == v1[2][1])
    local v2 = Natro.parse('send "{" FwdKey " down}"\nWalk(9 * size / 3)\nsend "{" FwdKey " up}{" RightKey " down}"\nWalk((2 + 1) * width)')
    SIM.check("the new notation is read", v2 ~= nil and #v2 == 3 and v2[3][1] == 1 and v2[3][2] == -1)
    SIM.check("a file without walking is refused", Natro.parse("MsgBox hello") == nil)
    SIM.check("an endless loop ends", Natro.parse(("loop 100 {\n"):rep(5) .. "walk(1)\n" .. ("}\n"):rep(5)) == nil)
    local FileSystem = SIM.require("Core/FileSystem")
    FileSystem.write(Natro.FOLDER .. "/My Lines.ahk", "nm_Walk(3, FwdKey)\nnm_Walk(2, RightKey)", false)
    local loaded = Natro.loadFolder()
    SIM.check("a file is loaded", loaded[1] == "My Lines")
    SIM.settings("autofarm.pattern=My Lines")
    play(10)
    SIM.check("the farmer walks it", (shares.Autofarm or 0) > 0.7)
end

function SCENES.boosted()
    local function boost(field, seconds, amount)
        world.stats.Modifiers.PollenBonus = world.stats.Modifiers.PollenBonus or {}
        world.stats.Modifiers.PollenBonus["Zone:" .. field .. ","] = {
            Mods = { { Src = field .. " Boost", Value = amount, Start = workspace:GetServerTimeNow(), Dur = seconds } },
        }
    end
    local config = SIM.settings("toys.farmboosted=true")
    config.set("toys.boosterblacklist", { ["Clover Field"] = true })
    boost("Clover Field", 900, 4)
    boost("Dandelion Field", 40, 1)
    local FarmState = SIM.require("Features/Farming/FarmState")
    FarmState.setOverride("a quest", "Rose Field", 20, "a quest or badge can wait")
    play(12)
    local Autofarm = SIM.require("Features/Farming/Autofarm")
    SIM.check("the boosted field, not the blacklisted one", Autofarm.currentField() == "Dandelion Field")
    FarmState.clearOverride("a quest")
    play(40)
    SIM.check("back when the boost is over", Autofarm.currentField() == "Sunflower Field")
end

function SCENES.stars()
    world.capacity.p.Value = 100000
    world.digRate = 60000
    local config = SIM.settings("autofarm.autopopstar=true;autofarm.autogummystar=true;autofarm.autoguidingstar=true")
    play(12)
    SIM.check("no Gumdrops without the ability", (world.used or {}).Gumdrops == nil)
    local tile = world.tile("5101328809", "", 0.5)
    play(25)
    SIM.check("the full bag waits for the Pop Star", world.capacity.p.Value == SIM.require("Game/Player").pollen())
    tile:Destroy()
    play(25)
    SIM.check("then honey is made", (runs.Converting or 0) > 0)
    world.stats.Amulets = { Star = { Type = "Gold Star Amulet", Mods = { { Type = "PlayerAbility", Params = { Ability = "Gummy Star" } } } } }
    world.digRate = 0
    play(20)
    SIM.check("Gumdrops call the Gummy Star", ((world.used or {}).Gumdrops or 0) >= 3)
    local used = world.used.Gumdrops
    world.tile("5101329457", "", 0.5)
    play(15)
    SIM.check("none while it runs", world.used.Gumdrops <= used + 1)
    local field = world.fields["Dandelion Field"]
    world.mk("Part", { Name = "Guiding Star", Position = Vector3.new(field[1], field[2] + 12, field[3]), Anchored = true, CanCollide = false }, workspace.Particles)
    play(5)
    SIM.check("the Guiding Star's field", SIM.require("Features/Farming/Autofarm").currentField() == "Dandelion Field")
    config.set("autofarm.autoguidingstar", false)
    config.set("autofarm.autopopstar", false)
    config.set("autofarm.autogummystar", false)
    play(2)
    SIM.check("everything let go", SIM.require("Features/Farming/Autofarm").currentField() == "Sunflower Field"
        and not SIM.require("Features/Farming/FarmState").noConvert())
end

function SCENES.nectar()
    world.toy("Nectar Condenser", 60, 4, 260)
    local left = { ["Comforting Nectar"] = 80000, ["Refreshing Nectar"] = 86000 }
    world.module("Gui/TileDisplay/BuffTile", {
        GetBuffTile = function(name)
            return left[name] and { TimerStart = workspace:GetServerTimeNow(), TimerDur = left[name] } or nil
        end,
    })
    remote("NectarCondenser", function(kind)
        left[kind .. " Nectar"] -= 43200
        world.stats.Eggs[kind .. "Vial"] = (world.stats.Eggs[kind .. "Vial"] or 0) + 1
    end)
    local config = SIM.settings("toys.nectarcondenser=true")
    play(15)
    SIM.check("nothing without a ticked nectar", SIM.sent.NectarCondenser == nil)
    config.set("toys.nectars", { Comforting = true })
    play(120)
    SIM.check("one vial of the ticked one", world.stats.Eggs.ComfortingVial == 1 and world.stats.Eggs.RefreshingVial == nil)
    SIM.check("no more below 12 hours", SIM.sent.NectarCondenser == 1)
end

-- the generator's offers: three rolls, the third has the wanted stat
function SCENES.amulet()
    world.digRate = 0 -- no trip to the hive in between
    world.toy("Moon Amulet Generator", 60, 4, 260)
    local gui = screenGui()
    local frame = world.mk("Frame", { Name = "RewardsPopUp", Visible = false, Size = UDim2.fromOffset(300, 200) }, gui)
    local amulet = world.mk("Frame", { Name = "AmuletFrame", Size = UDim2.fromOffset(300, 150) }, frame)
    local title = world.mk("TextLabel", { Name = "Title", Text = "" }, amulet)
    local stats = world.mk("TextLabel", { Name = "InfoNew", Text = "" }, amulet)
    local no = world.mk("TextButton", { Name = "NoButton", Size = UDim2.fromOffset(80, 30) }, frame)
    local refused, rolls = 0, 0
    no.MouseButton1Click:Connect(function()
        refused += 1
        frame.Visible = false
    end)
    local offers = {
        "\n+125,000 Capacity\n+4% Pollen",
        "\n+125,000 Capacity\n+30% White Pollen",
        "\n+25,000 Capacity\n+3% Instant Conversion\n+20% White Pollen",
    }
    local onKey = SIM.onKey
    SIM.onKey = function(key, down)
        onKey(key, down)
        if key == "E" and down and (world.toyDone["Moon Amulet Generator"] or 0) > rolls then
            rolls += 1
            title.Text, stats.Text = "Moon Amulet", offers[rolls] or offers[1]
            frame.Visible = true
        end
    end
    local config = SIM.settings("amulet.moon=true")
    play(10)
    SIM.check("no roll with nothing ticked", rolls == 0 and config.get("amulet.moon") == false)
    config.set("amulet.moonstats", { ["White Pollen"] = true, ["Instant Conversion"] = true })
    SIM.settings("amulet.moonneed=2;amulet.maxrolls=5;amulet.moon=true")
    play(40)
    SIM.check(("rolled %d, refused %d"):format(rolls, refused), rolls == 3 and refused == 2)
    SIM.check("the match stays on screen, the switch is off", frame.Visible and config.get("amulet.moon") == false)
    SIM.settings("amulet.moon=true")
    play(10)
    SIM.check("an open offer is left alone", rolls == 3 and refused == 2 and config.get("amulet.moon") == false)
    frame.Visible = false
    SIM.settings("amulet.maxrolls=2;amulet.moon=true")
    play(40)
    SIM.check("Max Rolls ends it", rolls == 5 and config.get("amulet.moon") == false)
end

local function sticker(name, kind, placed)
    return {
        GetTypeName = function()
            return name
        end,
        GetTypeDef = function()
            return { CosmeticType = kind or "Sticker" }
        end,
        IsPlaced = function()
            return placed == true
        end,
    }
end

function SCENES.stickers()
    local placed = sticker("Rake", nil, true)
    local book = { sticker("Rake"), sticker("Rake"), placed, sticker("Rake"), sticker("Moai"), sticker("Moai"),
        sticker("Leo Star Sign"), sticker("Leo Star Sign"), sticker("Ticket Voucher", "Voucher"), sticker("Ticket Voucher", "Voucher") }
    world.stats.Stickers = { Book = book, Inbox = {} }
    local stacked = {}
    world.module("StickerStack", {
        IsOffCooldown = function()
            return true
        end,
        GetDonatableStickerFiles = function()
            return book
        end,
    })
    remote("StickerDiscard", function(file)
        table.remove(book, table.find(book, file))
    end)
    remote("StickerStackActivate", function(item)
        table.insert(stacked, item)
    end)
    local config = SIM.settings("toys.autodelete=true;toys.stackselect=Stickers")
    local Stacker = SIM.require("Features/Toys/StickerStacker")
    play(5)
    SIM.check("nothing ticked: nothing deleted, switch off", #book == 10 and config.get("toys.autodelete") == false)
    SIM.check("nothing ticked: nothing stacked", Stacker.activate() == false and #stacked == 0)
    config.set("toys.stackstickers", { Moai = true })
    Stacker.activate()
    SIM.check("a ticked sticker is stacked", #stacked == 1 and stacked[1]:GetTypeName() == "Moai")
    config.set("toys.deletestickers", { Rake = true, ["Leo Star Sign"] = true, ["Ticket Voucher"] = true })
    config.set("toys.autodelete", true)
    play(30)
    SIM.check(("%d stickers left"):format(#book), #book == 8 and table.find(book, placed) ~= nil)
    config.set("toys.stackselect", "Tickets")
    world.stats.Eggs.Ticket = 10
    SIM.check("no boost without 25 tickets", Stacker.activate() == false)
end

function SCENES.beequips()
    local function file(kind, potential, id, waxed)
        return { T = kind, Q = potential, IDs = { 1, 2, id, 4 }, W = waxed and { 1 } or nil }
    end
    local storage = { file("Beret", 0.1, 1), file("Beret", 0.9, 2), file("Beret", 0.2, 3, true), file("Kazoo", 0.1, 4) }
    local worn = file("Beret", 0.1, 9)
    world.stats.Beequips = { Storage = storage, Inbox = {}, Case = { worn } }
    world.module("Beequips/BeequipTypes", {
        Get = function()
            return {}
        end,
    })
    remote("BeequipEvent", function(action, data)
        for index, entry in ipairs(storage) do
            if action == "Discard" and entry.IDs[3] == data.BeequipIDs[3] then
                table.remove(storage, index)
                return
            end
        end
    end)
    local config = SIM.settings("hive.bqdelete=true;hive.bqdeletebelow=50")
    play(6)
    SIM.check("nothing ticked: nothing deleted", #storage == 4 and config.get("hive.bqdelete") == false)
    config.set("hive.bqdeletetypes", { Beret = true })
    config.set("hive.bqdelete", true)
    play(25)
    SIM.check("only the weak, unwaxed Beret is gone", #storage == 3 and storage[1].Q == 0.9 and SIM.sent.BeequipEvent == 1)
end

function SCENES.mutations()
    world.stats.Honeycomb = { x1 = { y1 = { Type = "Basic", Mutas = {} } } }
    world.stats.Eggs.Bitterberry = 10
    local fed = 0
    SIM.invoke.ConstructHiveCellFromEgg = function(x, y, item)
        fed += 1
        world.stats.Eggs[item] -= 1
        local comb = { x1 = { y1 = { Type = "Basic", Mutas = fed == 2 and { Energy = 5 } or fed >= 4 and { AttackMul = 1.1 } or {} } } }
        return world.stats.Eggs[item], true, comb
    end
    play(10)
    local config = SIM.settings("hive.mutate=true")
    play(3)
    SIM.check("nothing ticked: nothing fed", fed == 0 and config.get("hive.mutate") == false)
    config.set("hive.mutations", { Attack = true })
    config.set("hive.mutate", true)
    play(15)
    SIM.check(("fed %d times, until Attack"):format(fed), fed == 4 and config.get("hive.mutate") == false)
end

function SCENES.dapper()
    local shops = world.mk("Folder", { Name = "Shops" }, workspace)
    for index, name in ipairs({ "DapperItemShop", "DapperPlanterShop" }) do
        local shop = world.mk("Folder", { Name = name }, shops)
        world.mk("Part", { Name = "Terrain", Position = Vector3.new(60 + index * 10, 14, 260), Size = Vector3.new(20, 26, 20), Anchored = true, CanCollide = false }, shop)
    end
    local function offer(kind, potential, tickets)
        return {
            Packs = { { Type = kind, Category = "Beequip", Quality = potential } },
            Cost = { { Category = "Honey", Amount = 1000 }, { Type = "Ticket", Category = "Eggs", Amount = tickets } },
            CycleLimit = 1, CycleCount = 0, NextUpdate = 5,
        }
    end
    world.module("ShopTools/CyclingShopTools", {
        GetShops = function()
            return {}
        end,
        GetCache = function()
            return { ["Dapper Bundle 1"] = offer("Beret", 0.9, 5), ["Dapper Bundle 2"] = offer("Kazoo", 0.2, 5),
                ["Dapper Bundle 3"] = offer("Kazoo", 0.9, 5000), ["Bee Bundle 1"] = offer("Beret", 1, 1) }
        end,
    })
    local storage, bought = {}, {}
    world.stats.Honey = 1e6
    world.stats.Beequips = { Storage = storage }
    SIM.invoke.ItemPackageEvent = function(action, package)
        if action == "Purchase" then
            table.insert(bought, package.Type)
            table.insert(storage, {})
        end
        return true
    end
    SIM.bees = 30
    local config = SIM.settings("hive.bqbuy=true")
    play(10)
    SIM.check("nothing ticked: nothing bought", #bought == 0)
    config.set("hive.bqbuytypes", { Beret = true, Kazoo = true })
    play(20)
    SIM.check("the shut door is respected", #bought == 0 and SIM.require("Features/Toys/DapperShop").status():find("shop is") ~= nil)
    SIM.bees = 50
    play(60)
    SIM.check("bought: " .. table.concat(bought, ", "), #bought == 1 and bought[1] == "Dapper Bundle 1")
end

function SCENES.stickbug()
    local platform = world.mk("Part", { Name = "Platform", Position = Vector3.new(60, 4, 260), Size = Vector3.new(8, 1, 8), Anchored = true },
        world.NPCs:FindFirstChild("Stick Bug") or world.mk("Model", { Name = "Stick Bug" }, world.NPCs))
    local info = world.mk("Frame", { Name = "SBChallengeInfo", Position = UDim2.new(1, 0, 0, 0) }, world.mk("Frame", { Name = "ChallengeInfo" }, screenGui()))
    local target = world.mk("TextLabel", { Name = "TargetValue", Text = "(At the Pinapple Patch)" }, info)
    local answers = {}
    remote("SelectNPCOption", function(tag)
        table.insert(answers, tag)
        info.Position, target.Text = UDim2.new(0, 0, 0, 0), "Lvl 1 at Dandelion Field"
    end)
    world.stats.Flags, world.stats.SystemTimes = {}, {}
    world.capacity.p.Value = 100000 -- a full bag may not end the fight
    SIM.settings("stickbug.enabled=true")
    play(10)
    SIM.check("not before Stick Bug was met", #answers == 0 and platform ~= nil)
    world.stats.Flags = { StickBugTranslated = true }
    play(20)
    SIM.check("the free entry, once", #answers == 1 and answers[1] == "StartFreeStickBugEvent")
    local field = world.fields["Dandelion Field"]
    play(8)
    local at = world.charPos()
    SIM.check("above the field", math.abs(at.X - field[1]) < 20 and at.Y > field[2] + 18)
    target.Text = "Lvl 2 at Clover Field"
    play(25)
    SIM.check("follows to the next field", math.abs(world.charPos().X - world.fields["Clover Field"][1]) < 20)
    world.stats.SystemTimes.StickBugFreeEntry = workspace:GetServerTimeNow()
    info.Visible = false
    play(15)
    SIM.check("back to farm and hive, the platform is gone", SIM.require("Features/Runner").current().Name ~= "Stick Bug"
        and workspace:FindFirstChild("AtlasXPlatform") == nil and #answers == 1)
end

-- another player's Commando Chick, on the platform, hiding in its shell
function SCENES.commando()
    local den = Vector3.new(530, 50, 160)
    world.spawners["Commando Chick"].readyAt = NOW + 9000
    local chick = world.monster("Commando Chick (Lvl 3)", den, { hp = 9000, still = true })
    local emote = world.mk("StringValue", { Name = "Emote", Value = "" }, chick.model.i)
    local config = SIM.settings("combat.commandohelp=true;combat.commandomethod=Tween;combat.commandoshell=true")
    play(25)
    local at = world.charPos()
    SIM.check(("on the platform (%d, %d)"):format(at.X, at.Y), math.abs(at.X - 530) < 8 and at.Y > 68)
    emote.Value = "Hide"
    play(6)
    SIM.check("stands aside while it hides", world.charPos().X < 470)
    emote.Value = ""
    play(6)
    SIM.check("and comes back", math.abs(world.charPos().X - 530) < 8)
    config.set("combat.commandohelp", false)
    play(20)
    SIM.check("farming again", SIM.require("Features/Runner").current().Name == "Autofarm")
end

function SCENES.cycles()
    local config = SIM.require("Configuration/ConfigManager")
    config.set("planters.slot1", { enabled = true, planter = "Paper Planter", field = "Sunflower Field", hours = 0.01,
        planter2 = "Plastic Planter", field2 = "Dandelion Field", planter3 = "Same", field3 = "Same" })
    SIM.settings("planters.cycles=2;planters.enabled=true")
    world.stats.Pollen, world.digRate = 0, 0
    local clock = os.time
    play(20)
    SIM.require("Features/Planters/AutoPlanters") -- 0.1 h is the shortest wait
    play(420)
    local planted = world.plantedLog
    SIM.check(table.concat(planted, "; "), planted[1] == "Paper Planter in Sunflower Field" and planted[2] == "Plastic Planter in Dandelion Field")
    SIM.check("the clock is untouched", clock == os.time)
end

-- a planter that stands already, one that is grown before its time, one the game does not let the player plant
function SCENES.standing()
    local AutoPlanters = SIM.require("Features/Planters/AutoPlanters")
    local config = SIM.require("Configuration/ConfigManager")
    world.noMonsters = true
    local at = world.fields["Strawberry Field"]
    world.plant("Pesticide", Vector3.new(at[1] + 7, at[2], at[3]), 1)
    table.clear(world.plantedLog)
    world.noPlanting = { ["Candy Planter"] = true }
    config.set("planters.slot1", { enabled = true, planter = "Pesticide Planter", field = "Spider Field", hours = 10 })
    config.set("planters.slot2", { enabled = true, planter = "Candy Planter", field = "Pineapple Patch", hours = 4 })
    config.set("planters.slot3", { enabled = false })
    SIM.settings("planters.enabled=true")
    play(45)
    SIM.check("the ripe one of the last session is harvested where it stands", world.collectedPlanters == 1 and SIM.logged("Pesticide Planter stands in Strawberry Field") ~= nil)
    SIM.check("...and planted anew in the slot's field", table.concat(world.plantedLog, "; ") == "Pesticide Planter in Spider Field")
    SIM.check("one that was not planted does not count as planted", SIM.logged("Candy Planter was not planted") ~= nil and AutoPlanters.slots()[2].Text == "not planted" and AutoPlanters.slots()[2].Grown == nil)
    local tried = world.used["Candy Planter"]
    play(60)
    SIM.check(("nor is it tried again and again (%d)"):format(world.used["Candy Planter"]), world.used["Candy Planter"] == tried)
    world.planted[1].GrowthPercent = 1
    play(40)
    SIM.check("grown before its 10 h: harvested at once", world.collectedPlanters == 2 and #world.plantedLog == 2)
    SIM.check("farming goes on", (shares.Autofarm or 0) > 0.4)
end

function SCENES.questtool()
    local equipped = {}
    SIM.invoke.ItemPackageEvent = function(action, package)
        if action == "Equip" and package.Category == "Collector" then
            table.insert(equipped, package.Type)
            world.stats.EquippedCollector = package.Type
        end
        return true
    end
    local FarmState = SIM.require("Features/Farming/FarmState")
    SIM.settings("autoquest.oldtool=true;autoquest.questtool=Scooper")
    play(10)
    SIM.check("not without a quest", #equipped == 0)
    FarmState.setOverride("quest", "Dandelion Field", 20, "test")
    play(15)
    SIM.check("worn for the quest", equipped[1] == "Scooper" and #equipped == 1)
    FarmState.clearOverride("quest")
    play(5)
    SIM.check("the usual one is back", equipped[2] == "Vacuum" and #equipped == 2)
end

-- Fast Tween with Autofarm off
function SCENES.alone()
    SIM.run(15) -- the farmer walks into the field first
    SIM.settings("autofarm.enabled=false;detected.fastshowertween=true")
    local field = world.fields["Sunflower Field"]
    local function disk()
        return world.mk("Part", { Name = "WarningDisk", Position = Vector3.new(field[1] + 20, field[2] + 1, field[3]),
            Size = Vector3.new(6, 0.5, 6), BrickColor = BrickColor.new("Bright green"), Anchored = true, CanCollide = false }, workspace.Particles)
    end
    local first = disk()
    play(5)
    SIM.check("nothing without the switch", (runs["Fast Tween"] or 0) == 0)
    first:Destroy()
    SIM.settings("detected.alone=true")
    disk()
    play(3)
    SIM.check("flies there", math.abs(world.charPos().X - field[1] - 20) < 4)
end

-- one jump every two seconds in a fight; a spawner whose mob is gone does not hold the farmer
function SCENES.mobs()
    world.monster("Ladybug (Lvl 1)", Vector3.new(world.fields["Sunflower Field"][1], world.fields["Sunflower Field"][2] + 3, world.fields["Sunflower Field"][3]), { hp = 9000, still = true })
    local Input = SIM.require("Game/Input")
    local jump, jumps = Input.jump, 0
    Input.jump = function()
        jumps += 1
        return jump()
    end
    play(5)
    jumps = 0
    play(10)
    SIM.check(("%d jumps in 10 s"):format(jumps), jumps >= 4 and jumps <= 6)
    Input.jump = jump
end

-- a mob that chases: the character stands still in the middle and only jumps
function SCENES.centre()
    local field = world.fields["Sunflower Field"]
    play(8)
    world.beeDps = 0
    world.monster("Scorpion (Lvl 5)", Vector3.new(field[1] + 30, field[2] + 3, field[3]), { hp = 9000, speed = CHASE or 24, hit = 1 })
    play(4)
    local worst, sum, count, close, hits, health = 0, 0, 0, 0, 0, 100
    local gap, moved, before = 0, 0, nil
    local flat, flatFrom = 0, nil -- studs covered on the ground plane
    local stop = NOW + 40
    while NOW < stop do
        SIM.step(1 / 30)
        local at = world.charPos()
        local mob = world.monsters[1]
        if at and mob then
            local mobAt = mob.root.p.CFrame.Position
            local away = Vector3.new(at.X - field[1], 0, at.Z - field[3]).Magnitude
            worst, sum, count = math.max(worst, away), sum + away, count + 1
            gap, moved = gap + Vector3.new(at.X - mobAt.X, 0, at.Z - mobAt.Z).Magnitude, moved + (at - (before or at)).Magnitude
            flat += flatFrom and Vector3.new(at.X - flatFrom.X, 0, at.Z - flatFrom.Z).Magnitude or 0
            before, flatFrom = at, at
            if Vector3.new(at.X - mobAt.X, 0, at.Z - mobAt.Z).Magnitude < 6 then
                close += 1
            end
        end
        local now = SIM.ch.hum.p.Health or 100
        if now < health - 5 then
            hits += 1
        end
        health = now
    end
    SIM.print(("from the middle: mean %.0f, most %.0f; from the mob: mean %.0f, within 6 studs %.1f%%; %d hits, %.0f studs/s"):format(
        sum / count, worst, gap / count, close / count * 100, hits, moved / 40))
    SIM.check("stands in the middle", worst <= 8)
    SIM.check("stands still", flat <= 5)
end

function SCENES.noshow()
    world.noMonsters = true
    SIM.settings("combat.bugtypes.Ladybug=true")
    play(100)
    SIM.check("gives the empty spawner up", SIM.logged("no Ladybug came out") ~= nil)
end

function SCENES.robo()
    local Robo = SIM.require("Features/Combat/RoboChallenge")
    SIM.settings("rbc.mask=Honey Mask;rbc.tool=Vacuum")
    local mask, tool = Robo.gear()
    SIM.check("general gear", mask == "Honey Mask" and tool == "Vacuum")
    SIM.settings("rbc.preset=Red;rbc.redmask=Demon Mask")
    mask, tool = Robo.gear()
    SIM.check("the preset's mask, the general collector", mask == "Demon Mask" and tool == "Vacuum")
    world.mk("TextLabel", { Name = "RoundLabel", Text = "ROUND:1", Size = UDim2.fromOffset(50, 20) }, screenGui()) -- always there
    local field = world.fields["Sunflower Field"]
    local part = world.mk("Part", { Name = "FlyingEntity", Position = Vector3.new(field[1] + 25, field[2] + 3, field[3] + 10), Anchored = true, CanCollide = false }, workspace)
    world.module("LocalFlyingEntity", {
        GetEntities = function()
            return { { TypeName = "Bee", Part = part, Alive = true }, { TypeName = "Cogmower", Part = part, Alive = true } }
        end,
    })
    SIM.settings("rbc.enabled=true;rbc.trackmobs=true")
    play(12)
    SIM.check("nothing while no challenge runs", runs["Robo Bear Challenge"] == nil)
    world.stats.RoboChallenges = { ActiveChallenge = { Round = 2 } }
    play(8)
    local closest = math.huge -- it may be picking up a token at any one moment
    for _ = 1, 40 do
        SIM.run(0.1)
        closest = math.min(closest, (world.charPos() - part.Position).Magnitude)
    end
    SIM.check("goes after the Cogmower", closest < 10)
end

-- the route presets, the editor, the grinder and a hive stage of Auto Progression
function SCENES.route()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local Route = SIM.require("Features/Progression/Route")
    local RoutePresets = SIM.require("Game/RoutePresets")
    local HiveComps = SIM.require("Game/HiveComps")
    local Data = SIM.require("Game/Data")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local Builder = SIM.require("Features/Hive/HiveBuilder")
    local config = SIM.settings("hive.rjbudget=0")
    table.clear(world.badges) -- they would take the field from the grinder
    local names = {}
    for _, color in ipairs({ "Blue", "Red", "White" }) do
        for _, goal in ipairs(RoutePresets.goals(color)) do
            table.insert(names, RoutePresets.nameOf(color, goal))
        end
    end
    for _, name in ipairs(names) do
        local route = RoutePresets.get(name)
        SIM.check(name .. " is valid", Route.validate(route) == nil)
        local goal = select(2, RoutePresets.parse(name))
        local last = route[#route].Data
        SIM.check(name .. " ends at its goal", goal == "Everything" or last[#last] == goal)
        for _, step in ipairs(route) do
            if step.Type == "Hive" then
                SIM.check(step.Data .. " exists", HiveComps.get(step.Data) ~= nil)
            elseif step.Type == "Purchase" then
                for _, item in ipairs(step.Data) do
                    SIM.check(item .. " has a category", Data.progressionCategory(item) ~= nil)
                end
            elseif step.Type == "Field" then
                for _, field in ipairs(step.Data) do
                    SIM.check(field .. " is a field", Data.FieldInfo[field] ~= nil)
                end
            end
        end
    end

    -- the editor
    AP.loadPreset("Red - Dark Scythe")
    local count = #AP.route()
    SIM.check("its grinder is on", config.get("progression.grind") == true)
    SIM.settings("progression.grind=false")
    SIM.check("the preset is shown", AP.presetLabel() == "Red - Dark Scythe")
    AP.editRoute(function(route)
        table.insert(route, 2, Route.newStep("Purchase"))
    end)
    SIM.check("a step more, marked changed", #AP.route() == count + 1 and AP.presetLabel():find("changed") ~= nil)
    SIM.check("an empty step is not called done", select(2, AP.stepState(AP.route()[2])) == false)
    SIM.check("an empty step is valid", Route.validate(AP.route()) == nil)
    SIM.check("undo", AP.undoEdit() and #AP.route() == count and AP.presetLabel() == "Red - Dark Scythe")
    SIM.check("the last step stays", AP.editRoute(function(route)
        table.clear(route)
    end) == false and #AP.route() == count)
    SIM.check("no overwriting a preset", AP.savePreset("Red - Dark Scythe") == false)
    AP.savePreset("Mine")
    AP.loadPreset("Balanced")
    SIM.check("balanced is the built-in route", AP.route() == Data.DefaultRoute)
    AP.loadPreset("Mine")
    SIM.check("the saved route comes back", #AP.route() == count and AP.presetLabel() == "Mine")
    local text = AP.exportRoute()
    SIM.check("export and import", (AP.importRoute(text)) == true and #AP.route() == count)
    AP.loadPreset("Mine")
    SIM.check("deleted", AP.deletePreset("Mine") and not table.find(AP.savedNames(), "Mine"))

    -- materials: what a step lacks does not hold up the next, and the field that drops it is farmed
    local honey = function(n)
        return { Category = "Honey", Amount = n }
    end
    world.prices.Accessory["Fire Mask"] = { honey(100), { Type = "SpiritPetal", Category = "Eggs", Amount = 1 } }
    world.prices.Collector["Dark Scythe"] = { honey(1e13), { Type = "Strawberry", Category = "Eggs", Amount = 99999 } }
    world.prices.Eggs.PlasticPlanter = 10
    config.set("progression.route", {
        { Type = "Purchase", Data = { "Fire Mask" }, Craft = true, Continue = true },
        { Type = "Purchase", Data = { "Dark Scythe" }, Continue = true },
        { Type = "Purchase", Data = { "PlasticPlanter" } },
        { Type = "Hive", Data = "Test", Bees = 5, Cells = { ["1,1"] = "PreciseBee", ["2,1"] = "PreciseBee" } },
        { Type = "Hive", Data = "Red - Starter", Bees = 49 },
    })
    SIM.settings("progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;hive.protect=Mythic;toys.enabled=true;progression.enabled=true")
    play(40)
    SIM.check("the item after the missing ones is bought", SIM.logged("Purchasing PlasticPlanter") ~= nil)
    SIM.check("no override while the grinder is off", FarmState.override() == nil)
    SIM.check("no Royal Jelly without a budget", (world.rolls or 0) == 0 and Builder.status():find("Budget") ~= nil)
    SIM.check("no trip to the hive for it", runs["Hive builder"] == nil)
    SIM.settings("progression.grind=true")
    play(25)
    local field, source = FarmState.override()
    SIM.check("Strawberry Field is farmed", field == "Strawberry Field" and source == "grind")
    SIM.check("its tokens go first", FarmState.grindTokens.Strawberry == true)
    SIM.check("its dispenser is claimed", SIM.require("Features/Progression/Grind").dispensers["Strawberry Dispenser"] == true)
    world.stats.Eggs.Strawberry = 99999
    play(25)
    SIM.check("enough: back to the chosen field", FarmState.override() == nil)

    -- an empty cell of the stage without an egg to be had: no trip, the bees that are there are rolled
    SIM.settings("progression.keephoney=1000000000000000")
    world.stats.Eggs.Basic = 0
    local empty
    for _, cell in ipairs(SIM.require("Game/Hive").emptyCells()) do
        empty = ("%d,%d"):format(cell.x, cell.y)
        break
    end
    if empty then
        AP.editRoute(function(route)
            route[4].Cells[empty] = "PreciseBee"
        end)
    end
    SIM.check("an egg that cannot be paid is known at once", empty ~= nil and Builder.noEgg() ~= nil and Builder.nextAction().kind == "roll")

    -- the stage the bee count has reached is rolled, the Hive tab's plan is left alone
    config.set("hive.plancells", { ["5,1"] = "TadpoleBee" })
    SIM.settings("hive.rjbudget=12")
    play(90)
    local cells = SIM.require("Game/Hive")
    SIM.check("rolled within the budget", (world.rolls or 0) > 0 and world.rolls <= 12)
    SIM.check("towards the stage", cells.cellAt(1, 1).type == "PreciseBee" or cells.cellAt(2, 1).type == "PreciseBee")
    SIM.check("the Hive tab's plan is untouched", config.get("hive.plancells")["5,1"] == "TadpoleBee")
end

-- event bees: no step, got alongside any route, and never in its way
function SCENES.events()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local config = SIM.settings("hive.rjbudget=0")
    for _, name in ipairs({ "Tabby", "Cobalt", "Festive" }) do
        world.prices.Eggs[name .. "Bee"] = { Type = "Ticket", Category = "Eggs", Amount = name == "Cobalt" and 250 or 500 }
    end
    world.prices.Eggs.PlasticPlanter = 10
    local hatch = SIM.invoke.ConstructHiveCellFromEgg
    SIM.invoke.ConstructHiveCellFromEgg = function(x, y, egg)
        return (world.stats.Eggs[egg] or 0) > 0 and hatch(x, y, egg) or nil
    end
    local bought, refuse = {}, true
    SIM.invoke.ItemPackageEvent = function(action, package)
        if action == "Purchase" then
            table.insert(bought, package.Type)
            if package.Type == "CobaltBee" and not refuse then
                world.stats.Eggs.Ticket -= 250
                world.stats.Eggs.CobaltBee = 1
                world.stats.Purchases.Eggs.CobaltBee = 1
            end
        end
        return true
    end
    world.stats.Eggs.Ticket = 144
    config.set("progression.route", {
        { Type = "Event Bee", Data = { "Photon" } },
        { Type = "Purchase", Data = { "PlasticPlanter" } },
    })
    SIM.check("an old event step is left out", #AP.route() == 1 and AP.route()[1].Type == "Purchase")
    SIM.settings("progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.enabled=true")
    local Runner = SIM.require("Features/Runner")
    local visited = false
    for _ = 1, 50 do
        SIM.run(0.5)
        local job = Runner.current()
        if job and job.Name == "Event Bee" and (world.charPos() - Vector3.new(-150, 7, 250)).Magnitude < 12 then
            visited = true -- the server gives the egg on the claimer's platform
            world.stats.Eggs.TabbyBee = 1
            world.stats.Purchases.Eggs.TabbyBee = 1
        end
    end
    SIM.check("the claimer is visited as a job of its own", visited)
    SIM.check("too few tickets: nothing tried, the route goes on", not table.find(bought, "CobaltBee") and table.find(bought, "PlasticPlanter") ~= nil)
    local function nextBee()
        return tostring(select(2, AP.eventStatus()))
    end
    SIM.print(AP.eventStatus())
    SIM.check("the tab says what is next", nextBee():find("Cobalt (144 / 250 tickets)", 1, true) ~= nil)
    world.stats.Eggs.Ticket = 300
    play(40)
    local tries = 0
    for _, name in ipairs(bought) do
        tries += name == "CobaltBee" and 1 or 0
    end
    SIM.check("a refused purchase is not tried in every pass", tries == 1)
    refuse = false
    play(50)
    SIM.check("bought and hatched later", world.stats.Purchases.Eggs.CobaltBee == 1 and SIM.logged("hatched the Cobalt Bee") ~= nil)
    SIM.check("counted", AP.eventStatus() == "2 of 3")
    AP.loadPreset("Red - Dark Scythe")
    SIM.check("Red looks for the Crimson Bee", nextBee():find("Crimson", 1, true) ~= nil)
end

-- the Mondo Chick on the Mountain Top Field, a badge that does not count, and the stump nobody may delete
-- A Vicious Bee in the field of a weak hive that hunts nothing (seen in the game: dead twice within a minute)
function SCENES.viciousfield()
    local Autofarm = SIM.require("Features/Farming/Autofarm")
    local Runner = SIM.require("Features/Runner")
    local TOP = "Mountain Top Field"
    local config = SIM.settings("autofarm.field1=Mountain Top Field;autofarm.leavedanger=true;combat.avoidmobs=true;combat.killvicious=false;autofarm.farmtokens=true;vars.walkspeedenabled=true;vars.walkspeed=70")
    table.clear(world.badges)
    world.noMonsters = true
    SIM.runUntil(function()
        return Runner.status() == "Farming " .. TOP
    end, 60)
    local field = world.fields[TOP]
    local function bee()
        return world.monster("Vicious Bee (Lvl 8)", Vector3.new(field[1] + 20, field[2] + 3, field[3] + 10), { hp = 33527, speed = 0, hit = 0, still = true })
    end
    local function gone()
        for _, model in ipairs(workspace.Monsters:GetChildren()) do
            model:Destroy()
        end
        table.clear(world.monsters)
    end
    local first = bee()
    SIM.run(6)
    SIM.check("one that does no harm: it farms on", Autofarm.currentField() == TOP and Runner.status() == "Farming " .. TOP)
    SIM.ch.hum.i.Health = 67 -- a thorn
    local at = NOW
    local left = SIM.runUntil(function()
        return Runner.status():find("^Travelling to") ~= nil
    end, 10)
    SIM.check(("hurt: away after %.1f s, before the next thorn"):format(NOW - at), left and NOW - at < 2.5 and Autofarm.currentField() ~= TOP)
    SIM.ch.hum.i.Health = 100
    SIM.run(100)
    SIM.check("not back while it is there, also with full health", Autofarm.currentField() ~= TOP)
    config.set("combat.killvicious", true)
    SIM.check("unless it is hunted", Autofarm.currentField() == TOP)
    config.set("combat.viciousmax", 7)
    SIM.check("a level that is left out is not hunted", Autofarm.currentField() ~= TOP)
    config.set("combat.killvicious", false)
    config.set("combat.viciousmax", 12)
    gone()
    SIM.run(3)
    SIM.check("gone: back again", Autofarm.currentField() == TOP)
    bee()
    SIM.run(20)
    SIM.check("the next one has to hurt first", Autofarm.currentField() == TOP and first ~= nil)
    gone()
end

function SCENES.mondo()
    local Autofarm = SIM.require("Features/Farming/Autofarm")
    local Badges = SIM.require("Features/Farming/Badges")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local config = SIM.settings("autofarm.field1=Mountain Top Field;autofarm.leavedanger=true;combat.avoidmobs=false")
    table.clear(world.badges)
    world.noMonsters = true
    play(6)
    SIM.check("farming the Mountain Top", Autofarm.currentField() == "Mountain Top Field")
    local field = world.fields["Mountain Top Field"]
    world.monster("Mondo Chick (Lvl 8)", Vector3.new(field[1] + 20, field[2] + 3, field[3]), { hp = 900000, speed = 0, hit = 0 })
    play(6)
    SIM.check("the chick is up: the next best field at once", Autofarm.currentField() == "Cactus Field" and world.deaths == 0)
    SIM.check("hunting it: it stays", config.set("combat.killmondochick", true) == nil and Autofarm.currentField() == "Mountain Top Field")
    config.set("combat.killmondochick", false)
    for _, model in ipairs(workspace.Monsters:GetChildren()) do
        model:Destroy()
    end
    table.clear(world.monsters)
    play(6)
    SIM.check("gone: back again", Autofarm.currentField() == "Mountain Top Field")
    for _ = 1, 4 do -- hurt by a mob, then dead, four times within a minute
        SIM.ch.hum.i.Health = 30
        play(1)
        world.die()
        play(12)
    end
    SIM.check("dying does not close a field", world.deaths == 4 and Autofarm.currentField() == "Mountain Top Field")
    local Safety = SIM.require("Features/Farming/Safety")
    Safety.flee("Mountain Top Field")
    SIM.check("a lost fight: away...", Autofarm.currentField() ~= "Mountain Top Field")
    play(65)
    SIM.check("...for a minute", Autofarm.currentField() == "Mountain Top Field")

    -- a badge whose count stands still
    world.stats.Badges = { Old = 20 }
    world.badges.Clover = { "Clover Field", 0, { 1000 } }
    SIM.settings("autofarm.farmbadges=true")
    play(15)
    SIM.check("its field is farmed", (FarmState.override()) == "Clover Field")
    play(170)
    SIM.check("nothing counted: dropped, and not tried again and again", FarmState.override() == nil and SIM.logged("gives next to nothing towards its badge") ~= nil)

    -- Hide Decorations
    local decorations = workspace.Decorations
    local stump = world.mk("Model", { Name = "Stump" }, decorations)
    local floor = world.mk("Part", { Name = "Top", Anchored = true, CanCollide = true }, stump)
    local fern = world.mk("Part", { Name = "Fern", Anchored = true, CanCollide = false }, decorations)
    SIM.settings("antilag.hidedecorations=true")
    play(5)
    SIM.check("invisible, not deleted: the stump is still something to stand on", fern.Parent == decorations and floor.Parent == stump and stump.Parent == decorations
        and floor.CanCollide and floor.LocalTransparencyModifier == 1 and fern.LocalTransparencyModifier == 1)
    SIM.settings("antilag.hidedecorations=false")
    SIM.check("...and back", floor.LocalTransparencyModifier == 0 and fern.LocalTransparencyModifier == 0)
end

-- A slow client: Roblox simulates 1/15 s per frame at most, so at 5 frames a second everything takes three
-- times as long. Trips arrive all the same, flights as fast as ever; one that gets nowhere still ends.
function SCENES.slow()
    local Movement, Player = SIM.require("Game/Movement"), SIM.require("Game/Player")
    SIM.settings("autofarm.enabled=false;combat.avoidmobs=false")
    world.noMonsters = true
    SIM.run(2)
    local field = world.fields["Pine Tree Forest"]
    local there = Vector3.new(field[1], field[2] + 3, field[3])
    local home = Vector3.new(world.hiveX, 5.9, 331)
    local function trip(target, mode, fps)
        local from = Player.position()
        local result, startedAt = nil, NOW
        task.spawn(function()
            local ok, why = Movement.to(target, { mode = mode, label = "test" })
            result = { ok, why }
        end)
        while not result and NOW - startedAt < 200 do
            SIM.step(1 / fps)
        end
        return result ~= nil and result[1] == true, NOW - startedAt, (from - target).Magnitude, tostring(result and result[2])
    end
    local _, usual = trip(there, "Tween", 30)
    trip(home, "Tween", 30)
    for _, fps in ipairs({ 10, 5, 3 }) do
        local ok, seconds, _, why = trip(there, "Tween", fps)
        SIM.check(("flight at %d frames a second: %s, %.1f s (%.1f s at 30)"):format(fps, why, seconds, usual), ok and seconds < usual * 1.5 + 2)
        ok, seconds, _, why = trip(home, "Tween", fps)
        SIM.check(("and back: %s, %.1f s"):format(why, seconds), ok)
    end
    for _, fps in ipairs({ 30, 10, 5 }) do
        local near = Vector3.new(world.hiveX - 40, 5.9, 200)
        local ok, seconds, studs, why = trip(near, "Walk", fps)
        SIM.check(("walk of %d studs at %d frames a second: %s, %.1f s"):format(studs, fps, why, seconds), ok)
        ok, seconds, studs, why = trip(home, "Walk", fps)
        SIM.check(("and back, %d studs: %s, %.1f s"):format(studs, why, seconds), ok)
    end

    -- a client that hangs for 12 s in the middle of a flight
    local result, startedAt = nil, NOW
    task.spawn(function()
        local ok, why = Movement.to(there, { mode = "Tween", label = "test" })
        result = { ok, why }
    end)
    for _ = 1, 40 do
        SIM.step(1 / 10)
    end
    SIM.step(12)
    while not result and NOW - startedAt < 100 do
        SIM.step(1 / 10)
    end
    SIM.check("a client that hangs for 12 s arrives all the same: " .. tostring(result and result[2]), result ~= nil and result[1] == true)

    -- held fast: over after a few seconds, not after minutes
    local root = SIM.ch.root
    local at = root.p.CFrame
    result, startedAt = nil, NOW
    task.spawn(function()
        local ok, why = Movement.to(home, { mode = "Tween", label = "test" })
        result = { ok, why }
    end)
    while not result and NOW - startedAt < 100 do
        SIM.step(1 / 30)
        root.p.CFrame = at
    end
    SIM.check(("held fast: given up after %.1f s (%s)"):format(NOW - startedAt, tostring(result and result[2])), result ~= nil and not result[1] and NOW - startedAt < 9)
end

-- Lite Mode with the game's own client code around it, as it was read from the game (2026-12-24): bees and
-- their frames, mark towers, countdowns, planters, tokens; other players; the server behind Hide Other Bees.
function SCENES.lite()
    local RS, Players = SIM.service("ReplicatedStorage"), SIM.service("Players")
    local RunService = SIM.service("RunService")
    local mk, me = world.mk, Players.LocalPlayer
    local config = SIM.settings("autofarm.enabled=false;combat.avoidmobs=false")
    world.noMonsters, world.noTokens = true, true
    world.stats.Settings = { PollenPopUps = true, HideOtherBees = false }
    local work = {} -- how often the game's client did what

    local function did(what)
        work[what] = (work[what] or 0) + 1
    end

    -- the game's flying entities and bees
    local events = RS.Events
    for _, name in ipairs({ "FlyingEntityDestroy" }) do
        mk("RemoteEvent", { Name = name }, events)
    end
    local entities, drawn, owners = {}, {}, {}
    local Entity = {}
    Entity.__index = Entity
    function Entity.GetEntities()
        return entities
    end
    function Entity:Destroy()
        if self.Alive then
            entities[self.ID] = nil
            self.Alive = nil
        end
    end
    world.module("LocalFlyingEntity", Entity)
    local Bees = {
        GetByFEID = function(id)
            return drawn[id]
        end,
        GetOwnerBeeArrays = function()
            return owners
        end,
    }
    UPVALUES[Bees.GetByFEID] = setmetatable({}, { __index = function(_, index)
        return index == 1 and drawn or nil
    end })
    world.module("LocalAnimation/LocalBees", Bees)
    local nextBee = 0
    local function bee(ownerId)
        nextBee += 1
        local entity = setmetatable({ ID = nextBee, Alive = true }, Entity)
        entities[nextBee] = entity
        local record = { FlyingEntity = entity, OwnerID = ownerId, File = { Type = nextBee % 2 == 0 and "Precise" or "Spicy" }, Body = mk("Part", { Name = "Bee" .. nextBee, Anchored = true, CanCollide = false }, workspace.Bees) }
        drawn[nextBee] = record
        owners[ownerId] = owners[ownerId] or {}
        table.insert(owners[ownerId], record)
        return record
    end
    RunService.RenderStepped:Connect(function()
        for _ in pairs(entities) do
            did("flown")
        end
        local next_ = {}
        for id, record in pairs(drawn) do
            if record.FlyingEntity.Alive then
                next_[id] = record
                did("drawn")
            else
                record.Body:Destroy()
                record.Body = nil
                local list = owners[record.OwnerID]
                table.remove(list, table.find(list, record))
                if #list == 0 then
                    owners[record.OwnerID] = nil
                end
            end
        end
        drawn = next_
    end)

    -- other players, and the server that sends their bees or not
    local others = {}
    local function character(player, record)
        local model = mk("Model", { Name = player.Name }, workspace)
        mk("Part", { Name = "HumanoidRootPart", Position = Vector3.new(30, 6, 200), Anchored = true, CanCollide = false }, model)
        mk("Humanoid", {}, model)
        record.p.Character = model
        return model
    end
    local function join(name, id)
        local player, record = SIM.newInst("Player")
        record.p.Name, record.p.UserId = name, id
        player.Parent = Players
        others[name] = { player = player, record = record, id = id, model = character(player, record) }
        if not world.stats.Settings.HideOtherBees then
            for _ = 1, 4 do
                bee(id)
            end
        end
    end
    local sent = {}
    SIM.invoke.PlayerSettingsEvent = function(name, value)
        sent[name] = value
        if name == "HideOtherBees" and value == false then
            for _, other in pairs(others) do
                for _ = 1, 4 do
                    bee(other.id)
                end
            end
        end
    end
    join("Alt1", 501)
    join("Alt2", 502)
    for _ = 1, 3 do
        bee(me.UserId)
    end

    -- the rest of what it moves
    local actions = { Spawn = SIM.hookable(function() end), AnimDestroy = SIM.hookable(function() end), Destroy = SIM.hookable(function() end),
        AnimCreate = function()
            did("tower turns")
        end }
    world.module("ClientScripts/Listeners/StationsListener", { Actions = actions })
    local Timer = {}
    Timer.__index = Timer
    function Timer:Update()
        did("countdown")
    end
    world.module("Gui/RadialTimer", Timer)
    local Planters = { CheckForNearbyHarvestablePlanters = RS.LocalPlanters and SIM.require("Game/GameModules").get("LocalPlanters").CheckForNearbyHarvestablePlanters }
    function Planters.SetPlanterGrowthPercent(planter, percent)
        planter.GrowthPercent = percent
        did("planter")
    end
    world.module("LocalPlanters", Planters)
    SIM.require("Game/GameModules").reset() -- they were looked for at the start
    local tokens, turning = {}, 0
    local Animator = {}
    function Animator.Update() end
    UPVALUES[Animator.Update] = { tokens }
    function Animator.Spawn(data)
        did(data.SilentSpawn and "silent token" or "token")
        did(data.Sparkles and "sparkles" or "no sparkles")
        turning += 1
        tokens[data.ID] = { Tweens = { { Cancel = function()
            turning -= 1
        end } } }
    end
    world.module("CollectiblesAnimator", Animator)
    local lampParts = {}
    local Rainbow = {}
    function Rainbow.Update() end
    UPVALUES[Rainbow.Update] = { lampParts }
    function Rainbow.AddPart(part, how)
        lampParts[part] = how or {}
    end
    function Rainbow.RemovePart(part)
        lampParts[part] = nil
    end
    world.module("RainbowPartAnimator", Rainbow)
    local lamp = mk("Part", { Name = "LightBallOn", Anchored = true }, workspace.Gadgets)
    Rainbow.AddPart(lamp)
    local step = world.module("NumberTween", { new = function(how)
        return how
    end })
    SIM.check("the game's modules are there", step ~= nil)

    -- a bear that dances, a monster that walks, a lamp, footsteps, a loose piece of ground, a cactus, a score board
    local function track(looped)
        local self = { Looped = looped, playing = true }
        function self:Stop()
            self.playing = false
        end
        function self:Play()
            self.playing = true
        end
        return self
    end
    local bear = workspace.NPCs["Black Bear"]
    local bearHead = mk("Part", { Name = "Head", Anchored = true }, bear)
    local dance, wave = track(true), track(false)
    local _, animator = mk("Animator", {}, (mk("Humanoid", {}, bear)))
    animator.tracks = { dance, wave }
    local scripts = me:FindFirstChild("PlayerScripts") or mk("Folder", { Name = "PlayerScripts" }, me)
    local sounds = mk("LocalScript", { Name = "RbxCharacterSounds", Disabled = false }, scripts)
    local popper = { Update = function()
        did("camera")
    end }
    SIM.module(mk("LocalScript", { Name = "CameraScript" }, scripts), "PopperCam", popper)
    local street = mk("Part", { Name = "Part", Position = Vector3.new(500, 1, 500), Size = Vector3.new(20, 1, 20), Anchored = true, CanCollide = true }, workspace)
    local decos = mk("Folder", { Name = "FieldDecos" }, workspace)
    local cactus = mk("Part", { Name = "Cactus", Position = Vector3.new(-600, 8, 0), Size = Vector3.new(4, 12, 4), Anchored = true, CanCollide = true }, decos)
    local picture = mk("Decal", { Name = "Decal" }, cactus)
    local light = mk("PointLight", { Enabled = true }, cactus)
    local room = mk("Folder", { Name = "GummyBox" }, workspace)
    local wall = mk("Part", { Name = "Wall", Anchored = true }, room)
    local gummy = mk("Model", { Name = "Gummy Bear" }, room)
    local gummyHead = mk("Part", { Name = "Head", Anchored = true }, gummy)
    mk("Humanoid", {}, gummy)
    local board = mk("SurfaceGui", { Name = "Gui", Enabled = true }, (mk("Part", { Name = "Board", Anchored = true, CanCollide = true }, workspace.Leaderboards)))
    for index = 1, 40 do
        mk("TextLabel", { Name = "Row" .. index }, board)
    end
    local ground = workspace.Map.Ground.Baseplate
    local machine = workspace.Toys["Ant Challenge"].Platform
    local flowers = workspace.Flowers
    local grid = world.screenGui.TileGrid
    local zone = workspace.FlowerZones["Pine Tree Forest"]
    local otherHive, myHive = workspace.Honeycombs.Hive5, workspace.Honeycombs.Hive3
    local otherLabel, myPlate = otherHive.Display.Gui, myHive.Cells["C1,1"].Backplate
    SIM.run(2)

    -- everything of the world as it is, to compare with later
    local PROPERTIES = { "Parent", "LocalTransparencyModifier", "Transparency", "Enabled", "Visible", "Color", "Material", "Disabled", "CanCollide" }
    local function picture_()
        local list = {}
        for _, object in ipairs({ workspace, world.screenGui, scripts }) do
            for _, d in ipairs(object:GetDescendants()) do
                if not d:IsDescendantOf(workspace.Bees) and not d:IsDescendantOf(me.Character) then
                    local values = {}
                    for _, property in ipairs(PROPERTIES) do
                        local ok, value = pcall(function()
                            return d[property]
                        end)
                        values[property] = ok and value or nil
                    end
                    list[d] = values
                end
            end
        end
        return list
    end
    local before = picture_()
    local function perSecond(what, seconds)
        table.clear(work)
        SIM.run(seconds)
        return (work[what] or 0) / seconds
    end
    SIM.check("before: the game works on 11 bees each frame", perSecond("drawn", 1) > 11 * 25)

    SIM.settings("special.lite=true")
    SIM.run(6)
    SIM.check("bees: none is worked out or drawn", perSecond("drawn", 1) == 0 and work.flown == nil and #workspace.Bees:GetChildren() == 0)
    SIM.check("others' bees: the game's own setting, here and on the server", sent.HideOtherBees == true and world.stats.Settings.HideOtherBees == true and owners[501] == nil)
    SIM.check("mine still exist", #owners[me.UserId] == 3 and owners[me.UserId][1].FlyingEntity.Alive == true)
    SIM.check("other players are out of the world", others.Alt1.model.Parent == nil and others.Alt2.model.Parent == nil and me.Character.Parent == workspace)
    SIM.check("no pollen numbers, here and on the server", world.stats.Settings.PollenPopUps == false and sent.PollenPopUps == false)
    SIM.check("the ground is not drawn, but solid and in its place", ground.LocalTransparencyModifier == 1 and ground.CanCollide and ground.Parent == workspace.Map.Ground
        and street.LocalTransparencyModifier == 1 and street.CanCollide)
    SIM.check("the cactus and its picture too", cactus.LocalTransparencyModifier == 1 and cactus.CanCollide and picture.LocalTransparencyModifier == 1 and light.Enabled == false)
    SIM.check("flowers are out of the world", workspace:FindFirstChild("Flowers") == nil and flowers.Parent == nil)
    SIM.check("bears and machines stay in sight", bearHead.LocalTransparencyModifier == 0 and machine.LocalTransparencyModifier == 0 and gummyHead.LocalTransparencyModifier == 0)
    SIM.check("the room of the bear goes", wall.LocalTransparencyModifier == 1)
    SIM.check("score boards are off", board.Enabled == false)
    SIM.check("other hives are gone, mine stays", otherLabel.Enabled == false and myPlate.LocalTransparencyModifier == 0)
    local plate = workspace.CurrentCamera.FieldPlates["Pine Tree Forest"]
    SIM.check("a field is a flat plate on the ground, nothing to run into", zone.Transparency == 1 and plate.Size.X == zone.Size.X and not plate.CanCollide and not plate.CanQuery
        and math.abs((plate.Position.Y - plate.Size.Y / 2) - (zone.Position.Y - zone.Size.Y / 2)) < 0.01)
    SIM.check("the bear stands still, what it does once goes on", dance.playing == false and wave.playing)
    SIM.check("no footsteps, no buff bar", sounds.Disabled == true and grid.Visible == false)
    table.clear(work)
    popper:Update()
    SIM.check("the camera is not pushed about by walls nobody sees", work.camera == nil)
    actions.AnimCreate({})
    SIM.check("a new mark tower does not turn", work["tower turns"] == nil)
    local timer = setmetatable({}, Timer)
    local planter = { Active = true, GrowthPercent = 0.1 }
    table.clear(work)
    for index = 1, 90 do -- 3 s
        timer:Update(0.5, 10)
        Planters.SetPlanterGrowthPercent(planter, 0.1 + index / 1000)
        SIM.step(1 / 30)
    end
    SIM.check(("countdowns once a second (%d in 3 s)"):format(work.countdown), work.countdown >= 3 and work.countdown <= 4)
    SIM.check("planters are drawn now and then, their number is exact", work.planter == 1 and math.abs(planter.GrowthPercent - 0.19) < 1e-6)
    Planters.SetPlanterGrowthPercent(planter, 1)
    SIM.check("a ready one at once", work.planter == 2 and planter.GrowthPercent == 1)
    table.clear(work)
    Animator.Spawn({ ID = 7, Icon = "x", Sparkles = true, Rainbow = true })
    SIM.check("tokens: silent, plain and still", work["silent token"] == 1 and work["no sparkles"] == 1 and turning == 0)
    SIM.check("the lamp has one colour", next(lampParts) == nil)

    -- while it is on
    local Paused = SIM.require("Configuration/Paused")
    local paused = Paused.Precise
    Paused.Precise = nil -- (Precise targets are the only thing a bee's own place is needed for)
    SIM.settings("autofarm.farmprecise=true")
    SIM.run(4)
    local needed = 0
    for _, record in ipairs(owners[me.UserId]) do
        needed += record.File.Type == "Precise" and 1 or 0
    end
    local flown = perSecond("flown", 1)
    SIM.check(("Precise targets: only the %d Precise bees are worked out (%d a second), none is drawn"):format(needed, flown), needed > 0 and needed < 3 and flown > 0
        and flown <= needed * 61 and work.drawn == nil)
    SIM.settings("autofarm.farmprecise=false")
    Paused.Precise = paused
    local fresh = bee(me.UserId)
    join("Alt3", 503)
    others.Alt1.model:Destroy()
    others.Alt1.model = character(others.Alt1.player, others.Alt1.record) -- back to life
    SIM.run(5)
    SIM.check("a new bee, a new player and a new character go too", #workspace.Bees:GetChildren() == 0 and others.Alt3.model.Parent == nil and others.Alt1.model.Parent == nil)
    local gone = owners[me.UserId][1]
    fireEvent(recOf(events.FlyingEntityDestroy), "OnClientEvent", gone.FlyingEntity.ID)
    SIM.run(1)
    SIM.check("a bee the server takes away is gone for good", table.find(owners[me.UserId], gone) == nil and gone.FlyingEntity.Alive == nil)
    SIM.settings("follow.player=Alt2;follow.enabled=true")
    SIM.run(3)
    SIM.check("the player followed is there", others.Alt2.model.Parent == workspace)
    SIM.settings("follow.enabled=false")
    SIM.run(3)
    SIM.check("...and gone again", others.Alt2.model.Parent == nil)
    SIM.settings("autofarm.farmleaves=true")
    SIM.run(1)
    SIM.check("Leaves need the flowers", flowers.Parent == workspace)
    SIM.settings("autofarm.farmleaves=false")
    SIM.run(1)
    SIM.check("...and only them", flowers.Parent == nil)
    SIM.settings("antilag.hideflowers=true;antilag.hideplayers=true;misc.disablepopups=true")
    SIM.run(2)

    config.set("special.lite", false)
    SIM.run(3)
    SIM.check("off, but Less Lag still hides flowers, players and numbers", flowers.Parent == nil and others.Alt2.model.Parent == nil and world.stats.Settings.HideOtherBees == true
        and world.stats.Settings.PollenPopUps == false and #workspace.Bees:GetChildren() == 3 and ground.LocalTransparencyModifier == 0)
    SIM.settings("antilag.hideflowers=false;antilag.hideplayers=false;misc.disablepopups=false")
    SIM.run(3)
    local wrong = {}
    for object, values in pairs(before) do
        for property, value in pairs(values) do
            local ok, now = pcall(function()
                return object[property]
            end)
            if ok and now ~= value and not (object.Name == "Alt1" or object.Parent and object.Parent.Name == "Alt1" or object.Parent == nil and property == "Parent" and tostring(value) == "Alt1") then
                table.insert(wrong, ("%s.%s %s -> %s"):format(object:GetFullName(), property, tostring(value), tostring(now)))
            end
        end
    end
    SIM.check(#wrong == 0 and "off: everything is as it was" or "NOT as it was: " .. table.concat(wrong, "; "):sub(1, 900), #wrong == 0)
    SIM.check("no plates left", workspace.CurrentCamera:FindFirstChild("FieldPlates") == nil)
    SIM.check("the settings of the game too, and the server sends the bees again", sent.HideOtherBees == false and sent.PollenPopUps == true
        and world.stats.Settings.HideOtherBees == false and #(owners[501] or {}) == 4 and #(owners[503] or {}) == 4)
    SIM.check("mine fly again, the new one with them", #owners[me.UserId] == 3 and fresh.Body.Parent == workspace.Bees and perSecond("drawn", 1) > 15 * 25)
    actions.AnimCreate({})
    timer:Update(1, 1)
    timer:Update(1, 1)
    popper:Update()
    SIM.check("the game's own code is back", work.camera == 1 and work["tower turns"] == 1 and work.countdown == 2 and next(lampParts) ~= nil and dance.playing)

    -- a client that was closed with Lite Mode on: the player's own choice is still known next time
    world.stats.Settings = { PollenPopUps = false, HideOtherBees = true }
    config.set("misc.settingsbefore", { PollenPopUps = true, HideOtherBees = false })
    SIM.settings("special.lite=true")
    SIM.run(3)
    SIM.settings("special.lite=false")
    SIM.run(2)
    SIM.check("what the player had before the last session comes back", world.stats.Settings.PollenPopUps == true and world.stats.Settings.HideOtherBees == false
        and next(config.get("misc.settingsbefore")) == nil)

    SIM.settings("special.fpslimit=20")
    SIM.check("a limit of 20 frames", SIM.fpsCap == 20)
    SIM.settings("special.fpslimit=5")
    SIM.check("never under 10", SIM.fpsCap == 10)
    SIM.settings("special.fpslimit=0")
    SIM.check("none: what the executor had", SIM.fpsCap == 60)
end

-- Memory Match on a board built like the game's: slots in a second GuiGrid, an empty tile around each
-- real one, a button that listens to Activated, no input while a pair is compared (played live 2026-12-23)
function SCENES.memory()
    local mk = world.mk
    local screen = mk("ScreenGui", { Name = "GameGui" }, game:GetService("Players").LocalPlayer.PlayerGui)
    local PRIZES = { 1, 2, 3, 4, 1, 5, 6, 7, 8, 2, 5, 6, 3, 7, 4, 8 }
    local CHANCES = 6
    local board, picks, pairsMade, clicks
    local function build()
        picks, pairsMade, clicks = {}, 0, 0
        board = mk("ImageLabel", { Name = "MemoryMatchFrame", Size = UDim2.fromOffset(240, 260), Position = UDim2.new(0.5, -120, 0.5, -130) }, screen)
        local count = mk("TextLabel", { Name = "CountLabel", Text = tostring(CHANCES) }, mk("ImageLabel", { Name = "ChancesFrame" }, board))
        local slots = mk("Frame", { Name = "GuiGrid", Size = UDim2.fromOffset(40, 40) }, mk("Frame", { Name = "GuiGrid", Size = UDim2.fromOffset(200, 200) }, board))
        local chances, active, last = CHANCES, true, nil
        for index, prize in ipairs(PRIZES) do
            local x, y = (index - 1) % 4, (index - 1) // 4
            local slot = mk("Frame", { Name = "MemoryMatchGuiSlot", Size = UDim2.fromScale(1, 1), Position = UDim2.fromScale(0.125 + 1.25 * x, 0.125 + 1.25 * y) }, slots)
            local empty = mk("ImageButton", { Name = "ObjCard" }, slot)
            mk("ImageButton", { Name = "ObjButton", Visible = false }, empty)
            local card = mk("ImageButton", { Name = "ObjCard" }, mk("Frame", { Name = "GuiTile" }, mk("ImageLabel", { Name = "ObjContent" }, empty)))
            local content = mk("ImageLabel", { Name = "ObjContent", Visible = false }, card)
            mk("ImageLabel", { Name = "ObjImage", Image = "rbxassetid://" .. (prize == 8 and 7 or prize) }, content) -- 7 and 8: one picture, other counts
            if prize >= 7 then
                mk("TextLabel", { Name = "Count", Text = prize == 8 and "x5" or "x15" }, content)
            end
            local button = mk("ImageButton", { Name = "ObjButton" }, card)
            local tile = { prize = prize, content = content, up = false }
            button.Activated:Connect(function()
                clicks += 1
                if not active or tile.up then
                    return
                end
                active = false
                task.delay(0.15, function() -- the server answers
                    tile.up, content.Visible = true, true
                    table.insert(picks, index)
                    if not last then
                        last, active = tile, true
                        return
                    end
                    local other = last
                    last = nil
                    task.wait(0.7)
                    if other.prize == tile.prize then
                        pairsMade += 1
                    else
                        for _, one in ipairs({ other, tile }) do
                            one.up, one.content.Visible = false, false
                        end
                    end
                    chances -= 1
                    count.Text = tostring(chances)
                    active = chances > 0
                    if chances == 0 then
                        task.wait(1.5)
                        board.Position = UDim2.new(0.5, -120, 1, 0)
                    end
                end)
            end)
        end
    end
    local key = SIM.onKey
    SIM.onKey = function(name, down)
        local before = world.toyDone["Memory Match"] or 0
        key(name, down)
        if (world.toyDone["Memory Match"] or 0) > before then
            build()
        end
    end
    SIM.settings("memorymatch.mega=false;memorymatch.enabled=true")
    play(45)
    SIM.print(board and table.concat(picks, " ") or "no board", pairsMade, clicks)
    SIM.check("the board was played to the end", board ~= nil and #picks == 2 * CHANCES and board.Position.Y.Scale == 1)
    -- 1 2, 3 4, 5 finds 1, 6 7, 8 9, 10 finds 2: with six tries two pairs, no known tile wasted
    SIM.check("what was seen is remembered", pairsMade == 2)
    SIM.check("and it says so", SIM.logged("Memory Match: 2 pairs (no chances left)") ~= nil)
    SIM.check("back to farming", SIM.require("Features/Runner").current().Name == "Autofarm")

    -- the finished board stays below the screen; the next game has its own
    local old = board
    local function mega(name, down)
        local before = world.toyDone["Mega Memory Match"] or 0
        key(name, down)
        if (world.toyDone["Mega Memory Match"] or 0) > before then
            build()
        end
    end
    SIM.onKey = mega
    SIM.settings("memorymatch.mega=true")
    play(45)
    SIM.check("a second game is played on its own board, not on the finished one", board ~= old and old.Parent ~= nil and #picks == 2 * CHANCES and pairsMade == 2
        and SIM.logged("Mega Memory Match: 2 pairs") ~= nil)
end

-- Instant Converter: the machines on the map (1 ticket, 15 minutes each) are pressed like any toy
function SCENES.machines()
    local config = SIM.settings("convert.instantType=Nearest On The Map;convert.instantToggle=true;convert.waitBeforeConverting=false;convert.keeptickets=5")
    table.clear(world.badges)
    world.noMonsters = true
    local field = world.fields["Sunflower Field"]
    local eggs, used = world.stats.Eggs, {}
    world.stats.ToyTimes = {}
    for index, name in ipairs({ "Instant Converter", "Instant Converter B" }) do
        local toy = world.toy(name, field[1] + 60 * index, field[2] + 2, field[3])
        world.mk("NumberValue", { Name = "Cooldown", Value = 900 }, toy)
        world.mk("IntValue", { Name = "CostAmount", Value = 1 }, toy)
    end
    local key = SIM.onKey
    SIM.onKey = function(name, down)
        local before = table.clone(world.toyDone)
        key(name, down)
        for toy, count in pairs(world.toyDone) do
            if count ~= before[toy] and toy:find("Instant Converter", 1, true) then
                table.insert(used, toy)
                eggs.Ticket -= 1
                world.stats.ToyTimes[toy] = workspace:GetServerTimeNow()
                game:GetService("Players").LocalPlayer.CoreStats.Pollen.Value = 0
            end
        end
    end
    local core = game:GetService("Players").LocalPlayer.CoreStats
    local function fill()
        core.Pollen.Value = core.Capacity.Value
        play(25)
    end
    eggs.Ticket = 8
    play(8)
    fill()
    SIM.print(table.concat(used, ", "), eggs.Ticket)
    SIM.check("the nearest one, a ticket", #used == 1 and used[1]:find("Instant Converter", 1, true) ~= nil and eggs.Ticket == 7)
    SIM.check("counted as a conversion", SIM.logged("Converted with the Instant Converter") ~= nil)
    fill()
    SIM.check("that one cools down: the other", #used == 2 and used[2] ~= used[1])
    fill()
    SIM.check("none is ready: the hive, no ticket", #used == 2 and eggs.Ticket == 6 and core.Pollen.Value < core.Capacity.Value)
    play(40)
    world.stats.ToyTimes = {}
    eggs.Ticket = 5
    fill()
    SIM.check("tickets to keep are kept", #used == 2 and eggs.Ticket == 5)
end

-- one goal at a time: what is farmed, Next Goal and View Progress are the same item (seen live 2026-12-23:
-- seeds were farmed for the Blue Clay Planter, which also needs 95 Honeysuckle, while honey was saved for
-- the Silver Soakers, and the Blender used up every Royal Jelly the Elite Blue Guard was waiting for)
function SCENES.goal()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local Blender = SIM.require("Features/Progression/Blender")
    local Timeline = SIM.require("Features/Progression/Timeline")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.skipworse=false;progression.keephoney=0;progression.cheapest=false")
    openShop()
    table.clear(world.badges)
    world.noMonsters = true
    world.stats.Badges = { Old = 15 } -- the Blender's gate is open
    local function cost(honey, items)
        local list = { { Category = "Honey", Amount = honey } }
        for name, amount in pairs(items or {}) do
            table.insert(list, { Type = name, Category = "Eggs", Amount = amount })
        end
        return list
    end
    world.prices.Accessory["Elite Blue Guard"] = cost(500, { BlueExtract = 3, Blueberry = 50, RoyalJelly = 5, MoonCharm = 15 })
    world.prices.Eggs["Blue ClayPlanter"] = cost(1000, { BlueExtract = 15, SoftWax = 20 })
    world.prices.Accessory["Beekeeper's Mask"] = cost(2000, { Glitter = 1 })
    world.prices.Accessory["Honeycomb Belt"] = cost(3000, { Enzymes = 50 })
    world.prices.Sprinkler = world.prices.Sprinkler or {}
    world.prices.Sprinkler["Silver Soakers"] = cost(1e12)
    local eggs = world.stats.Eggs
    for name, amount in pairs({ BlueExtract = 1, Blueberry = 800, RoyalJelly = 0, MoonCharm = 15, SunflowerSeed = 283, Pineapple = 495,
        Gumdrops = 104, Honeysuckle = 5, SoftWax = 0, Oil = 0, Enzymes = 0, Glitter = 0 }) do
        eggs[name] = amount
    end
    world.stats.Accessories = { "Pouch" }
    SIM.invoke.ItemPackageEvent = function(action, package)
        if action == "Purchase" then
            table.insert(world.stats.Accessories, package.Type)
        end
        return true
    end
    config.set("progression.route", {
        { Type = "Field", Data = { "Blue Flower Field" } },
        { Type = "Purchase", Data = { "Elite Blue Guard", "Blue ClayPlanter", "Beekeeper's Mask", "Silver Soakers", "Honeycomb Belt" }, Craft = true, Continue = true },
    })
    local tab = SIM.window().TabsByName.Progression
    tab:Select()
    local function white()
        for _, row in ipairs(Timeline.build().Rows) do
            if row.State == "now" then
                return row.Text
            end
        end
    end
    local function card()
        for _, section in ipairs(tab.Sections) do
            if section.Name == "Next Goal" then
                local list = {}
                for _, item in ipairs(section.Box:GetDescendants()) do
                    if item:IsA("TextLabel") and item.Text ~= "" and item.Name ~= "Label" then
                        table.insert(list, item.Text)
                    end
                end
                return table.concat(list, " | ")
            end
        end
    end
    local function same(name, field)
        SIM.run(20)
        local text = card()
        SIM.print(white(), "/", text, "/", FarmState.override(), "/", (AP.doing()))
        SIM.check(name .. ": View Progress, Next Goal and the farmer agree", white() == name and text:find(name, 1, true) ~= nil
            and AP.doing():find(name:gsub("Clay Planter", "ClayPlanter"), 1, true) ~= nil and FarmState.override() == field)
    end
    SIM.run(4)
    SIM.check("switched off: what it would start with, in both", white() == "Silver Soakers" and card():find("Silver Soakers", 1, true) ~= nil)
    SIM.settings("progression.grind=true;progression.enabled=true")
    same("Silver Soakers", nil)
    SIM.check("the honey is on the card", card():find("Honey", 1, true) ~= nil)
    SIM.check("Royal Jelly for the guard is picked first", FarmState.grindTokens["Royal Jelly"] == true and not FarmState.grindTokens["Sunflower Seed"])
    eggs.RoyalJelly = 4
    SIM.run(20)
    SIM.check("a few Royal Jelly are not used up on Moon Charms for the mask", not Blender.busy())
    eggs.RoyalJelly = 26
    local seen
    for _ = 1, 40 do
        SIM.run(0.5)
        local order = world.stats.BlenderState
        seen = seen or type(order) == "table" and order.Recipe or nil
    end
    SIM.check("enough: the extract for the guard is made", seen == "BlueExtract")
    world.stats.BlenderState = nil
    eggs.BlueExtract, eggs.RoyalJelly = 3, 5
    SIM.run(15)
    SIM.check("the guard is bought", SIM.logged("Purchasing Elite Blue Guard") ~= nil)
    eggs.BlueExtract, eggs.RoyalJelly, eggs.MoonCharm = 0, 0, 0

    -- nothing left that only needs honey
    world.prices.Sprinkler["Silver Soakers"] = nil -- nobody sells it any more: skipped
    eggs.Pineapple = 0
    same("Beekeeper's Mask", nil) -- without Royal Jelly no pineapple brings it closer
    eggs.RoyalJelly, eggs.MagicBean = 40, 1
    same("Beekeeper's Mask", "Pineapple Patch")
    table.insert(world.stats.Accessories, "Beekeeper's Mask")
    same("Honeycomb Belt", "Pineapple Patch")
    -- only the planter is left: it is gone for after all, as far as fields go
    table.insert(world.stats.Accessories, "Honeycomb Belt")
    eggs.BlueExtract, eggs.RoyalJelly, eggs.Honeysuckle, eggs.Pineapple, eggs.SunflowerSeed = 15, 40, 100, 1000, 0
    same("Blue Clay Planter", "Sunflower Field")
end

-- Everything in Combat off (a weak hive): what only a fight drops is no goal. The items and amounts are the ones
-- of the alt that sat on the Brave Guard, 2026-12-25
function SCENES.nofights()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local Materials = SIM.require("Features/Progression/Materials")
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.skipworse=false;combat.killvicious=false;combat.killcrab=false;planters.enabled=false")
    openShop()
    table.clear(world.badges)
    world.noMonsters = true
    world.stats.Badges = { Old = 20 } -- the Blender's gate is open
    local function cost(honey, items)
        local list = { { Category = "Honey", Amount = honey } }
        for name, amount in pairs(items) do
            table.insert(list, { Type = name, Category = "Eggs", Amount = amount })
        end
        return list
    end
    world.prices.Accessory["Brave Guard"] = cost(300000, { Stinger = 3 })
    world.prices.Accessory["Belt Bag"] = cost(440000, { Pineapple = 50, SunflowerSeed = 50, Stinger = 3 })
    world.prices.Accessory["Elite Blue Guard"] = cost(5e6, { BlueExtract = 3, Blueberry = 50, RoyalJelly = 5, MoonCharm = 15 })
    local eggs = world.stats.Eggs
    for name in pairs(eggs) do
        eggs[name] = 0
    end
    for name, amount in pairs({ BlueExtract = 2, Blueberry = 1094, Pineapple = 645, SunflowerSeed = 600, RoyalJelly = 12, MoonCharm = 18 }) do
        eggs[name] = amount
    end
    world.stats.Accessories = { "Pouch" }
    world.honey.p.Value = 16.7e6
    world.stats.BlenderState = { Recipe = "Gumdrops", Count = 13, StartTime = world.stats.PlaytimeAtLoad or 0 } -- an order from before
    world.recipes.Gumdrops = world.recipes.Gumdrops or { Ingredients = { { Type = "Pineapple", Amount = 3 } }, Time = 300 }
    local shop = SIM.invoke.ItemPackageEvent
    SIM.invoke.ItemPackageEvent = function(action, package) -- (SHOP does not have it)
        if action == "Purchase" and package.Type == "Brave Guard" then
            eggs.Stinger -= 3
            world.honey.p.Value -= 300000
            table.insert(world.stats.Accessories, "Brave Guard")
            return true
        end
        return shop(action, package)
    end
    config.set("progression.route", { { Type = "Purchase", Data = { "Brave Guard", "Belt Bag", "Elite Blue Guard" }, Craft = true, Continue = true } })
    local function goal(seconds)
        SIM.run(seconds)
        local task = AP.task()
        SIM.print(task and task.item, "/", (AP.doing()))
        return task and task.item
    end
    local function stinger()
        for _, row in ipairs(Materials.rows({ Stinger = 3 }, world.stats)) do
            return row.where, row.reach
        end
    end
    SIM.settings("progression.enabled=true;progression.grind=true")
    SIM.check("the guard that can be got to is the goal", goal(15) == "Elite Blue Guard")
    SIM.check("what the Blender does next is not called crafting", AP.doing():find("(BlueExtract is next at the Blender)", 1, true) ~= nil)
    local where, reach = stinger()
    SIM.check("where a Stinger comes from, and that it is off", where == "Vicious Bee (off)" and reach == false)
    config.set("combat.killvicious", true)
    where, reach = stinger()
    SIM.check("with Kill Vicious Bee on the cheaper one is", goal(12) == "Brave Guard" and where == "Vicious Bee" and reach == true)
    config.set("combat.killvicious", false)
    eggs.Stinger = 3
    SIM.run(12)
    SIM.check("with three Stingers in the bag it is bought", SIM.logged("Auto Progression: bought Brave Guard") ~= nil)
    world.stats.BlenderState = nil
    SIM.run(25)
    SIM.check("and the extract is made", SIM.logged("Crafting x1 BlueExtract") ~= nil)
end

-- A hive nobody owns has 50 open and empty cells, and the bees arrive some time after it was claimed. No egg
-- before that: it would go onto a bee.
function SCENES.arriving()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local Hive = SIM.require("Game/Hive")
    local config = SIM.settings("ui.animations=false;hive.autoclaim=false;progression.interval=5;progression.nobasic=true;progression.buildhive=true;hive.rjbudget=500")
    world.noMonsters = true
    table.clear(world.badges)
    local own = workspace.Honeycombs.Hive3
    local comb, places = {}, {}
    for y = 1, 2 do
        for x = 1, 5 do
            comb["x" .. x] = comb["x" .. x] or {}
            comb["x" .. x]["y" .. y] = { Type = "Rage", Lvl = 5 }
        end
    end
    world.stats.Honeycomb = comb
    for _, name in ipairs({ "Basic", "RoyalJelly" }) do
        world.stats.Eggs[name] = 40
    end
    local use = SIM.invoke.ConstructHiveCellFromEgg
    SIM.invoke.ConstructHiveCellFromEgg = function(x, y, egg, ...)
        table.insert(places, { x = x, y = y, egg = egg })
        return use(x, y, egg, ...)
    end
    local function cells(fill)
        for _, cell in ipairs(own.Cells:GetChildren()) do
            local n = (cell.CellY.Value - 1) * 5 + cell.CellX.Value
            cell.CellType.Value = fill and n <= 10 and "RageBee" or "Empty"
            cell.CellLocked.Value = fill and n > 13 or false
        end
    end
    own.Owner.Value = nil
    cells(false)
    config.set("progression.route", { { Type = "Bees", Data = 50 }, { Type = "Hive", Data = "Blue - Starter", Bees = 1 } })
    SIM.settings("progression.enabled=true;hive.hatch=true")
    SIM.run(12)
    SIM.check("no hive: nothing is hatched, and it says so", #places == 0 and (AP.status():find("Waiting for your hive", 1, true) ~= nil or OLD))
    own.Owner.Value = SIM.require("Game/Player").get()
    SIM.run(20)
    SIM.check(("claimed, the bees are not there yet: %d open cells and %d eggs used"):format(#Hive.emptyCells(), #places), #Hive.emptyCells() == 50 and #places == 0)
    cells(true)
    SIM.run(25)
    local onBees = 0
    for _, place in ipairs(places) do
        onBees += place.egg == "Basic" and place.y <= 2 and 1 or 0
    end
    SIM.check(("then the empty cells: %d uses, %d eggs on a bee"):format(#places, onBees), #places >= 3 and onBees == 0 and Hive.beeCount() == 13)
end

-- One extract is missing: one is made. The order wanted while it was being made is not placed after it (seen in the
-- game: ten Royal Jelly gone, and the guard they were for waited)
function SCENES.oneorder()
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.skipworse=false;progression.buyjelly=true;progression.jellylimit=1000000000;autofarm.enabled=false")
    openShop()
    table.clear(world.badges)
    world.noMonsters = true
    world.stats.Badges = { Old = 20 }
    world.recipes.BlueExtract.Time = 25
    world.slots["Elite Blue Guard"] = "Right Shoulder"
    local eggs, honey = world.stats.Eggs, world.honey.p
    for name in pairs(eggs) do
        eggs[name] = 0
    end
    for name, amount in pairs({ BlueExtract = 2, Blueberry = 1000, RoyalJelly = 22, MoonCharm = 18 }) do
        eggs[name] = amount
    end
    world.stats.Accessories = { "Pouch" }
    honey.Value = 16.7e6
    world.prices.Eggs.RoyalJelly = function(package)
        return { Category = "Honey", Amount = 300000 * (package.Amount or 1) }
    end
    local shop, bought = SIM.invoke.ItemPackageEvent, 0
    SIM.invoke.ItemPackageEvent = function(action, package)
        if action == "Purchase" and package.Type == "RoyalJelly" then
            honey.Value -= 300000 * package.Amount
            eggs.RoyalJelly += package.Amount
            bought += package.Amount
            return true
        end
        return shop(action, package)
    end
    local function orders()
        local count = 0
        for _, call in ipairs(world.calls) do
            count += call[1] == "BlenderCommand" and call[2] == "PlaceOrder" and call[3].Recipe == "BlueExtract" and 1 or 0
        end
        return count
    end
    config.set("progression.route", { { Type = "Purchase", Data = { "Elite Blue Guard" }, Craft = true, Continue = true } })
    SIM.settings("progression.enabled=true;progression.grind=true")
    SIM.runUntil(function()
        return SIM.logged("Purchasing Elite Blue Guard") ~= nil
    end, 150)
    SIM.run(10)
    SIM.check(("%d extract made for the one that was missing"):format(orders()), orders() == 1)
    SIM.check("the jelly left is enough: none bought", bought == 0)
    SIM.check("and the guard is bought", SIM.logged("Auto Progression: bought Elite Blue Guard") ~= nil)
    SIM.check("the stats know that it is worn", world.stats.EquippedAccessories["Right Shoulder"] == "Elite Blue Guard")
    SIM.check("nothing is ordered for a route that is complete", SIM.require("Features/Progression/Blender").busy() == false)

    -- the goal lacks only jelly: it does not wait for something else in the Blender
    table.clear(world.stats.Accessories)
    eggs.BlueExtract, eggs.RoyalJelly, eggs.MoonCharm, bought = 3, 2, 18, 0
    world.stats.BlenderState = { Recipe = "Gumdrops", Count = 100, StartTime = world.stats.PlaytimeAtLoad + NOW - 90 }
    SIM.run(20)
    SIM.check("only jelly missing: bought while the Blender works", bought == 3 and table.find(world.stats.Accessories, "Elite Blue Guard") ~= nil)
end

-- A Vicious Bee as in the game: circles all over the field, then the thorns
function SCENES.thorns()
    local Runner, Player = SIM.require("Features/Runner"), SIM.require("Game/Player")
    local config = SIM.settings("autofarm.field1=Cactus Field;autofarm.leavedanger=true;combat.killvicious=true;combat.bugloot=true;autofarm.farmtokens=true;vars.walkspeedenabled=true;vars.walkspeed=70")
    table.clear(world.badges)
    world.noMonsters = true
    local fps, FIELD = FPS or 5, world.fields["Cactus Field"]
    local function pass(seconds, until_)
        local ends = NOW + seconds
        while NOW < ends and not (until_ and until_()) do
            SIM.step(1 / fps)
        end
        return until_ == nil or until_()
    end
    pass(3)
    world.pollen.p.Value = world.capacity.p.Value * 0.7
    local kills = world.kills or 0
    local bee = world.monster("Vicious Bee (Lvl 6)", Vector3.new(FIELD[1] + 14, FIELD[2] + 13, FIELD[3] + 8), { hp = 7000, still = true, thorns = 1, dps = 80 })
    local converted, stood, walked = nil, 0, 0
    local lowest = 100
    local downAt = nil
    local startedAt = NOW
    pass(420, function()
        if Runner.status():find("^Fighting Vicious") then
            converted = converted or SIM.logged("Converted honey") ~= nil
            local velocity = SIM.ch.root.i.AssemblyLinearVelocity
            walked += velocity.X ^ 2 + velocity.Z ^ 2 > 100 and 1 or 0
            stood += 1
        end
        lowest = math.min(lowest, SIM.ch.hum.i.Health)
        downAt = (world.kills or 0) > kills and NOW or nil
        return downAt ~= nil
    end)
    SIM.print(("%d fps: %s after %.0f s, %d thorns hit, lowest health %d, %d deaths, on the move %d%% of the time"):format(fps, downAt and "down" or "still up", NOW - startedAt, world.stings or 0, lowest, world.deaths, walked / math.max(stood, 1) * 100))
    SIM.check("the bag was converted first", converted == true)
    SIM.check("it goes down", downAt ~= nil)
    SIM.check("nobody dies", world.deaths == 0)
    SIM.check("hardly a thorn hits", (world.stings or 0) <= 4)
    pass(20)
    SIM.check("then it goes on: " .. Runner.status(), Runner.status():find("Vicious") == nil)

    -- one too strong: every thorn hits (no circle is seen), so it has to leave in time
    world.stings = 0
    world.noCircles, world.hidden = true, world.mk("Folder", { Name = "Hidden" }, workspace)
    world.monster("Vicious Bee (Lvl 9)", Vector3.new(FIELD[1] + 14, FIELD[2] + 13, FIELD[3] + 8), { hp = 60000, still = true, thorns = 1, dps = 20 })
    SIM.ch.hum.i.Health = 100
    local fights, before = 0, nil
    pass(240, function()
        local now = Runner.status()
        if now ~= before and now:find("^Fighting Vicious") then
            fights += 1
        end
        before = now
        return false
    end)
    SIM.print(("too strong: %d fights, %d thorns hit, %d deaths, %s"):format(fights, world.stings, world.deaths, Runner.status()))
    SIM.check("it flees; two thorns in one moment may still kill", world.deaths <= 1 and SIM.logged("its thorns are winning") ~= nil)
    SIM.check("and does not keep trying", fights <= 4)
    config.set("combat.killvicious", false)
end

-- A Belt Bag for 440k that lacks only three Stingers, hunts off and on. Items, amounts and prices of the alt it was
-- seen on, 2026-12-25
function SCENES.stingers()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local Timeline = SIM.require("Features/Progression/Timeline")
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.skipworse=false;autofarm.enabled=false;planters.enabled=false;combat.killvicious=false")
    openShop()
    table.clear(world.badges)
    world.noMonsters = true
    world.stats.Badges = { Old = 20 }
    local eggs, honey = world.stats.Eggs, world.honey.p
    for name in pairs(eggs) do
        eggs[name] = 0
    end
    for name, amount in pairs({ Ticket = 211, BlueExtract = 2, SoftWax = 3, Pineapple = 682, SunflowerSeed = 645 }) do
        eggs[name] = amount
    end
    world.stats.Accessories = { "Pouch" }
    honey.Value = 9.2e6
    local ITEMS = {
        ["Belt Bag"] = { 440000, Pineapple = 50, SunflowerSeed = 50, Stinger = 3 },
        ["Mondo Belt Bag"] = { 12.4e6, SoftWax = 1, Pineapple = 150, SunflowerSeed = 150, Stinger = 10 },
        ["Blue Port-O-Hive"] = { 12.5e6, BlueExtract = 2, SoftWax = 2 },
    }
    for name, item in pairs(ITEMS) do
        local list = { { Category = "Honey", Amount = item[1] } }
        for material, amount in pairs(item) do
            if material ~= 1 then
                table.insert(list, { Type = material, Category = "Eggs", Amount = amount })
            end
        end
        world.prices.Accessory[name] = list
    end
    world.prices.Eggs.Stinger = function(package)
        return { Type = "Ticket", Category = "Eggs", Amount = 10 * (package.Amount or 1) }
    end
    local bought = {}
    SIM.invoke.ItemPackageEvent = function(action, package)
        local item = ITEMS[package.Type]
        if action == "Purchase" and package.Category == "Eggs" then
            table.insert(bought, package.Type)
        elseif action == "Purchase" and item then
            for material, amount in pairs(item) do
                if material ~= 1 then
                    if eggs[material] < amount then
                        return false
                    end
                    eggs[material] -= amount
                end
            end
            honey.Value -= item[1]
            table.insert(world.stats.Accessories, package.Type)
            table.insert(bought, package.Type)
        end
        return true
    end
    local function note(name)
        for _, row in ipairs(Timeline.build().Rows) do
            if row.Text == name then
                return row.Note, row.State
            end
        end
    end
    config.set("progression.route", { { Type = "Purchase", Data = { "Belt Bag", "Mondo Belt Bag", "Blue Port-O-Hive" }, Craft = true, Continue = true } })
    SIM.settings("progression.enabled=true")
    SIM.run(15)
    SIM.print((AP.doing()), "/", note("Belt Bag"))
    SIM.check("off, as it comes: no ticket is spent, and the list says why the cheaper ones are passed over",
        eggs.Ticket == 211 and AP.task().item == "Blue Port-O-Hive" and note("Belt Bag") == "can't get Stinger yet" and note("Mondo Belt Bag") == "can't get Stinger yet")

    SIM.settings("combat.bugtypes.Scorpion=true")
    SIM.run(12)
    SIM.print((AP.doing()))
    SIM.check("a mob that drops them is hunted: the cheapest one is the goal, and nothing is bought for tickets",
        AP.task().item == "Belt Bag" and note("Mondo Belt Bag") ~= "can't get Stinger yet" and eggs.Ticket == 211 and #bought == 0)
    eggs.Stinger = 3
    SIM.run(15)
    SIM.check("three came: bought", table.concat(bought, ", ") == "Belt Bag" and eggs.Stinger == 0)
end

-- What is in the Blender counts for what is still to be got (seen in the game: the last Soft Wax was being made, no
-- Honeysuckle was left for another one, and the goal was a pair of boots that takes 70 Royal Jelly for five minutes)
function SCENES.making()
    local AP, JellyShop = SIM.require("Features/Progression/AutoProgression"), SIM.require("Features/Progression/JellyShop")
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.skipworse=false;progression.buyjelly=true;progression.jellylimit=1000000000;autofarm.enabled=false;planters.enabled=false")
    openShop()
    table.clear(world.badges)
    world.noMonsters = true
    world.stats.Badges = { Old = 20 }
    local eggs, honey = world.stats.Eggs, world.honey.p
    for name in pairs(eggs) do
        eggs[name] = 0
    end
    for name, amount in pairs({ BlueExtract = 2, RedExtract = 2, SoftWax = 1, Honeysuckle = 2, Blueberry = 1000, Strawberry = 700, Pineapple = 600, SunflowerSeed = 550 }) do
        eggs[name] = amount
    end
    world.stats.Accessories = { "Pouch" }
    honey.Value = 7.4e6
    world.prices.HiveSlot["Hive Slot"] = 24.05e6
    world.prices.Accessory["Blue Port-O-Hive"] = { { Category = "Honey", Amount = 12.5e6 }, { Type = "BlueExtract", Category = "Eggs", Amount = 2 }, { Type = "SoftWax", Category = "Eggs", Amount = 2 } }
    local bought = 0
    world.prices.Eggs.RoyalJelly = function(package)
        return { Category = "Honey", Amount = 700000 * (package.Amount or 1) }
    end
    local shop = SIM.invoke.ItemPackageEvent
    SIM.invoke.ItemPackageEvent = function(action, package)
        if action == "Purchase" and package.Type == "RoyalJelly" then
            honey.Value -= 700000 * package.Amount
            eggs.RoyalJelly += package.Amount
            bought += package.Amount
            return true
        elseif action == "Purchase" and package.Type == "Blue Port-O-Hive" then
            honey.Value -= 12.5e6
            eggs.BlueExtract -= 2
            eggs.SoftWax -= 2
            table.insert(world.stats.Accessories, package.Type)
            return true
        end
        return shop(action, package)
    end
    world.recipes.SoftWax.Time = 40
    world.stats.BlenderState = { Recipe = "SoftWax", Count = 1, StartTime = world.stats.PlaytimeAtLoad + NOW - 90 }
    config.set("progression.route", { { Type = "Bees", Data = 50 }, { Type = "Purchase", Data = { "Blue Port-O-Hive", "Beekeeper's Boots" }, Craft = true, Continue = true } })
    SIM.settings("progression.enabled=true;progression.grind=true")
    SIM.run(15)
    SIM.print((AP.doing()))
    SIM.check("the item whose last ingredient is being made stays the goal", AP.task().item == "Blue Port-O-Hive" and AP.doing():find("Missing x1 SoftWax (crafting SoftWax)", 1, true) ~= nil)
    SIM.runUntil(function()
        return world.stats.BlenderState == nil
    end, 60)
    SIM.run(12)
    SIM.print((AP.doing()))
    SIM.check("claimed: it saves for it, no other wax and no jelly", eggs.SoftWax == 2 and AP.doing():find("Saving for Blue Port-O-Hive", 1, true) ~= nil and bought == 0)
    honey.Value = 13e6
    SIM.run(12)
    SIM.check("and buys it", SIM.logged("Auto Progression: bought Blue Port-O-Hive") ~= nil)
    honey.Value = 10e6
    SIM.run(12)
    SIM.print((AP.doing()), JellyShop.status())
    SIM.check("a hive slot is cheaper than all the jelly for the boots: none bought, and it says why",
        AP.task().item == "Beekeeper's Boots" and bought == 0 and JellyShop.status():find("the next hive slot or egg comes first: 24.05M honey", 1, true) ~= nil)
    world.prices.HiveSlot["Hive Slot"] = 500e6
    SIM.run(12)
    SIM.check("a dear one is not: jelly for the next order", bought > 0)
end

-- Solid things in a field, with the places and sizes of the Cactus Field: the arch of the 15 Bee Gate is one box
-- for the physics and takes a strip of 13 studs off it. What somebody stands on or is held by stays solid.
function SCENES.archway()
    local Runner, Player, Fields = SIM.require("Features/Runner"), SIM.require("Game/Player"), SIM.require("Game/Fields")
    local FIELD = "Cactus Field"
    local field = world.fields[FIELD]
    local mk = world.mk
    world.noMonsters, world.noTokens = true, true
    world.capacity.p.Value = 1e12
    table.clear(world.badges)
    local function solid(parent, name, x, y, z, sx, sy, sz)
        return (mk("Part", { Name = name, Position = Vector3.new(field[1] + x, field[2] + y, field[3] + z), Size = Vector3.new(sx, sy, sz), Anchored = true, CanCollide = true }, parent))
    end
    local function place(name, parent)
        return parent:FindFirstChild(name) or (mk("Folder", { Name = name }, parent))
    end
    local gate = mk("Model", { Name = "15 Bee Gate" }, workspace.Gates)
    local arch, door = solid(gate, "Frame", -50, 13, 31, 55, 32, 18), solid(gate, "Door", 40, 13, 33, 20, 30, 4)
    local cactus = solid(place("Body", place("Cactus", place("FieldDecos", workspace))), "Part", -11, 13, 0, 6, 36, 6)
    local flower = solid(place("Blue Flower 3", place("Misc", workspace.Decorations)), "Part", 20, 4, -10, 6, 5, 6)
    local stump = solid(place("Stump", workspace.Decorations), "Stump", 62, 3, -30, 8, 20, 8)
    local hill = solid(place("30BeeZone", workspace.Decorations), "Part", 62, 3, -10, 8, 20, 8)
    local wall = solid(place("Walls", workspace.Toys["Ant Challenge"]), "Union", -62, 3, -30, 4, 20, 4)
    local far = solid(gate, "Pole", 0, 13, 120, 5, 30, 5)
    local config = SIM.settings(("autofarm.fieldchoice=The Field Above;autofarm.field1=%s;autofarm.enabled=true;autofarm.farmtokens=true;autofarm.autosprinkler=false;combat.avoidmobs=false;vars.walkspeedenabled=true;vars.walkspeed=70;autofarm.ignorehoneytokens=false"):format(FIELD))
    SIM.runUntil(function()
        return Fields.contains(FIELD, Player.position()) and Runner.status() == "Farming " .. FIELD
    end, 60)
    local tokens, behind = {}, 0
    for i = 1, 8 do -- one after another inside the arch's box
        local token = mk("Part", { Name = "C", Size = Vector3.new(4, 4, 0.4), Anchored = true, CanCollide = false, Position = Vector3.new(field[1] - 70 + i * 5, field[2] + 1.5, field[3] + 24 + i % 3 * 3) }, world.Collectibles)
        mk("Decal", { Name = "FrontDecal", Texture = "rbxassetid://1629547638" }, token)
        table.insert(tokens, token)
    end
    local reached = {}
    SIM.runUntil(function()
        for index, token in ipairs(tokens) do
            local me = Player.position()
            if not reached[index] and Vector3.new(me.X - token.Position.X, 0, me.Z - token.Position.Z).Magnitude < 4 then
                reached[index] = true
                behind += 1
                token:Destroy()
                tokens[index] = { Position = Vector3.new(1e6, 0, 0) }
            end
        end
        return behind == 8
    end, 25)
    SIM.check(("what lies under the arch is fetched: %d of 8"):format(behind), behind == 8)
    SIM.check("arch, cactus and flower are no obstacle", not arch.CanCollide and not cactus.CanCollide and not flower.CanCollide)
    SIM.check("the door, the stump, the hill, the walls and what is far away stay", door.CanCollide and stump.CanCollide and hill.CanCollide and wall.CanCollide and far.CanCollide)
    local other = solid(place("Pumpkin", workspace.FieldDecos), "Part", world.fields["Pumpkin Patch"][1] - field[1], world.fields["Pumpkin Patch"][2] - field[2] + 2, world.fields["Pumpkin Patch"][3] - field[3] + 20, 13, 13, 14)
    config.set("autofarm.field1", "Pumpkin Patch")
    SIM.runUntil(function()
        return Runner.status() == "Farming Pumpkin Patch"
    end, 60)
    SIM.run(2)
    SIM.check("the next field as well, the first one stays clear", not other.CanCollide and not arch.CanCollide)
    getgenv().AtlasX.Unload()
    SIM.run(1)
    SIM.check("unloaded: all solid again", arch.CanCollide and cactus.CanCollide and flower.CanCollide and other.CanCollide)
end

-- Cheapest First, with the shop of the game: a blue alt that has it all up to the Golden Gushers
function SCENES.cheapest()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local Timeline = SIM.require("Features/Progression/Timeline")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local RoutePresets = SIM.require("Game/RoutePresets")
    local Data = SIM.require("Game/Data")
    local Stats = SIM.require("Features/Home/Stats")
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.skipworse=false")
    openShop()
    table.clear(world.badges)
    world.noMonsters = true
    world.stats.Badges = { Old = 15 } -- the Blender's gate is open
    local perHour, honey = 100e6, world.honey.p
    Stats.honeyPerHour = function()
        return perHour
    end
    Stats.uptime = function()
        return 3600
    end
    local eggs = world.stats.Eggs
    for name in pairs(eggs) do
        eggs[name] = 0
    end
    local missing = { ["Honeycomb Belt"] = true, ["Bubble Mask"] = true, ["Cobalt Guard"] = true, ["Diamond Drenchers"] = true, ["Diamond Mask"] = true,
        ["Coconut Clogs"] = true, ["Petal Belt"] = true, ["Coconut Canister"] = true, ["The Supreme Saturator"] = true, ["Tide Popper"] = true }
    AP.loadPreset("Blue - Tide Popper")
    for _, step in ipairs(AP.route()) do
        for _, item in ipairs(step.Type == "Purchase" and step.Data or {}) do
            if Data.planterId(item) then
                eggs[Data.planterId(item)] = 1
            elseif not missing[item] then
                table.insert(world.stats.Accessories, item)
            end
        end
    end
    AP.editRoute(function(route)
        table.remove(route, 1) -- the codes
    end)
    honey.Value = 1.2e9
    local function read()
        local now, after = nil, {}
        for _, row in ipairs(Timeline.build().Rows) do
            if row.State == "now" then
                now = row.Text
            elseif row.State == "head" then
                break
            elseif row.State == "next" then
                table.insert(after, row.Text)
            end
        end
        return now, table.concat(after, ", ")
    end
    local function wait(seconds, text)
        SIM.run(seconds)
        local now, after = read()
        SIM.print(text, "|", now, "|", after, "|", (FarmState.override()), "|", (AP.doing()))
        return now
    end
    SIM.run(4)
    local now, after = read()
    SIM.print(now, "|", after)
    SIM.check("the 75M belt, not the 4.4B sprinkler", now == "Honeycomb Belt")
    SIM.check("then by price", after == "Bubble Mask, Cobalt Guard, Diamond Drenchers, Diamond Mask, Coconut Clogs, Petal Belt, Coconut Canister, The Supreme Saturator, and 1 more after that")
    SIM.settings("progression.enabled=true;progression.grind=true")
    SIM.check("switched on as well", wait(20, "on") == "Honeycomb Belt" and AP.doing():find("Honeycomb Belt: Missing", 1, true) ~= nil)
    SIM.check("no Royal Jelly, no trip for fruit", FarmState.override() == nil)
    SIM.check("nothing is bought for it", honey.Value >= 1.2e9)
    eggs.RoyalJelly = 100
    wait(20, "jelly")
    SIM.check("with some, pineapples for the next enzymes", FarmState.override() == "Pineapple Patch")
    eggs.Pineapple = 250
    SIM.run(25)
    SIM.check("...are crafted", SIM.logged("Crafting x5 Enzymes") ~= nil and eggs.Pineapple == 0)
    SIM.check("those of the next five are fetched meanwhile", FarmState.override() == "Pineapple Patch")
    world.stats.BlenderState.Count = 15
    SIM.run(12)
    SIM.check("not while the Blender has work for more than an hour", FarmState.override() == nil)
    world.stats.BlenderState = nil
    eggs.RoyalJelly = 0

    -- what comes in within two hours goes first
    perHour = 3e9
    SIM.check("3.2B short at 3B an hour: the sprinkler first", wait(12, "3B/h") == "Diamond Drenchers" and AP.doing():find("Saving for Diamond Drenchers", 1, true) ~= nil)
    perHour = 1.3e9
    SIM.check("a slower hour does not turn it round", wait(12, "1.3B/h") == "Diamond Drenchers")
    perHour = 0.9e9
    SIM.check("a really slow one does", wait(12, "0.9B/h") == "Honeycomb Belt")

    -- without the Blender the belt is out of reach
    world.stats.Badges = { Old = 3 }
    SIM.check("no Blender: it saves for the sprinkler", wait(25, "no Blender") == "Diamond Drenchers")
    world.stats.Badges = { Old = 15 }
    SIM.check("...and turns back", wait(25, "Blender") == "Honeycomb Belt")

    -- the switch
    SIM.settings("progression.cheapest=false")
    SIM.check("off: honey first, as the route has it", wait(12, "off") == "Diamond Drenchers")
    SIM.settings("progression.cheapest=true")

    -- the honey is not held back for the belt
    honey.Value = 4.6e9
    SIM.run(10)
    SIM.check("4.6B: the sprinkler is bought all the same", table.find(world.stats.Accessories, "Diamond Drenchers") ~= nil)
    -- all of it at once: cheapest first
    for name, amount in pairs({ Enzymes = 100, Glue = 50, Oil = 50, Blueberry = 500, BlueExtract = 150, Glitter = 40, Stinger = 100 }) do
        eggs[name] = amount
    end
    honey.Value = 320e6
    SIM.run(45)
    local names = {}
    for _, entry in ipairs(AP.bought()) do
        table.insert(names, entry.name)
    end
    names = table.concat(names, ", ")
    SIM.print(names, honey.Value)
    SIM.check("three can be paid: the two cheapest are", names:find("Honeycomb Belt, Bubble Mask", 1, true) ~= nil and names:find("Cobalt", 1, true) == nil)
    SIM.check("the third is saved for", wait(5, "guard") == "Cobalt Guard" and AP.doing():find("Saving for Cobalt Guard", 1, true) ~= nil)
    SIM.check("it knows the pace after a restart", tostring(FILESYS["AtlasX/cache/progression-" .. SIM.require("Game/Player").get().Name .. ".json"]):find('"pace"', 1, true) ~= nil)
    SIM.check("the colour's own order is as before", RoutePresets.get("Blue - Tide Popper")[1].Type == "Codes")
end

-- quests that want bees raised or fed: Treats to those that lack the least, nothing half done, nothing precious
function SCENES.feeding()
    world.noMonsters = true
    local QF = SIM.require("Features/Quests/QuestFarming")
    local QuestFeeding = SIM.require("Features/Quests/QuestFeeding")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local LEVELS = { 0, 10, 50, 250, 1000, 5000, 20000, 80000 }
    local eggs, honey, comb = world.stats.Eggs, world.honey.p, {}
    local function cell(x, y)
        return comb["x" .. x]["y" .. y]
    end
    for x = 1, 5 do
        comb["x" .. x] = {}
        for y = 1, 6 do
            comb["x" .. x]["y" .. y] = { Type = x == 5 and "Tadpole" or "Basic", Bond = 0, Lvl = 1 }
        end
    end
    local function set(x, y, bond)
        local bee = cell(x, y)
        bee.Bond = bond
        for level, need in ipairs(LEVELS) do
            bee.Lvl = bond >= need and level or bee.Lvl
        end
    end
    set(1, 1, 1200) -- level 5 already
    set(2, 3, 600)
    set(4, 2, 300)
    world.stats.Honeycomb = comb
    local function reach(level, amount)
        local count = 0
        for _, column in pairs(comb) do
            for _, bee in pairs(column) do
                count += bee.Lvl >= level and 1 or 0
            end
        end
        return { math.min(count / amount, 1), count, amount }
    end
    local fed, refuse = {}, false
    SIM.invoke.ConstructHiveCellFromEgg = function(x, y, item, amount)
        table.insert(fed, ("%s x%d %d,%d"):format(item, amount, x, y))
        if not refuse then
            assert(eggs[item] >= amount, "not that many")
            eggs[item] -= amount
            set(x, y, cell(x, y).Bond + amount * (item == "Treat" and 10 or 25))
            world.progress.Raise[1] = reach(5, 3)
            local entry = item ~= "Treat" and world.progress.Food and world.progress.Food[1]
            if entry then
                entry[2] += amount
                entry[1] = math.min(entry[2] / entry[3], 1)
            end
        end
        return eggs[item], true, comb, world.stats.DiscoveredBees, 1
    end
    local function list()
        local text = table.concat(fed, ", ")
        SIM.print("fed: " .. text .. " | Treats " .. eggs.Treat .. " | " .. QF.status():gsub("\n", " / "))
        return text
    end
    world.quests.Raise = { Name = "Raise", NPC = "Mother Bear", Tasks = { { Type = "Have Bees", Level = 5, Amount = 3, Description = "Raise 3 Bees to Level 5." } } }
    world.progress.Raise = { reach(5, 3) }
    world.stats.Quests.Active = { { Name = "Raise" } }
    eggs.Treat, eggs.StarTreat = 1000, 3
    local config = SIM.settings("ui.animations=false;autoquest.farm=true;autofarm.enabled=true;autofarm.field1=Dandelion Field;progression.enabled=false;toys.enabled=false")
    config.set("autoquest.npcs", { ["Mother Bear"] = true })
    play(15)
    SIM.check("off, as it comes: no bee is fed", list() == "" and QF.status():find("Feed Bees is off", 1, true) ~= nil)

    config.set("autoquest.feedbees", true)
    play(30)
    SIM.check("the two that lack the least, as much as they lack", list() == "Treat x40 2,3, Treat x70 4,2" and eggs.Treat == 890)
    SIM.check("they are level 5", cell(2, 3).Lvl == 5 and cell(4, 2).Lvl == 5)
    play(20)
    SIM.check("the task is done: no more, back to the field", list() == "Treat x40 2,3, Treat x70 4,2" and SIM.require("Features/Runner").current().Name == "Autofarm")

    -- too few Treats
    table.clear(fed)
    eggs.Treat = 60
    set(2, 3, 600)
    set(4, 2, 300)
    set(1, 1, 0)
    world.progress.Raise[1] = reach(5, 3)
    refuse = false
    world.quests.Raise.Tasks[1].Amount = 3
    play(20)
    SIM.check("40 are there for the closest one, 70 for the next are not", list() == "Treat x40 2,3" and eggs.Treat == 20
        and QF.status():find("50 Treats short (Buy Treats For is 0)", 1, true) ~= nil)
    SIM.check("the Treat Dispenser is wanted", QuestFeeding.needs.Treat == true)
    -- bought within the limit; the price is the game's: 100 more with each one, 10,000 at most
    local bought, asked = 0, 0
    local function price(amount)
        local total = 0
        for index = bought + 1, bought + amount do
            total += math.min(100 * index, 10000)
        end
        return total
    end
    world.prices.Eggs.Treat = function(package)
        return { Category = "Honey", Amount = price(package.Amount or 1) }
    end
    SIM.invoke.ItemPackageEvent = function(_, package)
        asked += 1
        honey.Value -= price(package.Amount)
        eggs.Treat += package.Amount
        bought += package.Amount
        return true
    end
    honey.Value = 50e6
    config.set("autoquest.treatlimit", 500000) -- 70 + 100 - 20 = 150 of them cost 1.0M
    play(15)
    SIM.check("the whole task costs more than allowed: none is bought", asked == 0 and QF.status():find("more than Buy Treats For allows", 1, true) ~= nil)
    config.set("autoquest.treatlimit", 1.2e6)
    play(30)
    SIM.check("allowed: bought and fed", list() == "Treat x40 2,3, Treat x70 4,2, Treat x100 1,1" and bought == 150 and eggs.Treat == 0)
    SIM.check("the honey is counted", config.get("autoquest.treatspent")["Raise/1"] == 1005000)

    -- food a quest asks for
    table.clear(fed)
    world.quests.Raise.Tasks[1].Amount = 60 -- more bees than there are
    world.progress.Raise[1] = reach(5, 60)
    eggs.Treat = 5000
    play(15)
    SIM.check("it wants more bees than there are: no Treat for that", list() == "" and QF.status():find("it wants 60 bees, you have 30", 1, true) ~= nil)
    world.stats.Quests.Active = { { Name = "Food" } }
    world.quests.Food = { Name = "Food", NPC = "Mother Bear", Tasks = { { Type = "Use Items", Item = "Pineapple", Amount = 100, Description = "Feed 100 Pineapples to your Bees." } } }
    world.progress.Food = { { 0, 0, 100 } }
    eggs.Pineapple = 30
    play(15)
    SIM.check("too few: they are farmed first", list() == "" and FarmState.override() == "Pineapple Patch" and FarmState.questTokens.Pineapple == true)
    eggs.Pineapple = 130
    play(40)
    SIM.check("then exactly as many, to the rarest bee", #fed == 1 and fed[1]:find("Pineapple x100 ", 1, true) ~= nil and eggs.Pineapple == 30)
    -- not by itself
    table.clear(fed)
    world.quests.Food.Tasks[1] = { Type = "Use Items", Item = "StarTreat", Amount = 1, Description = "Feed a Star Treat." }
    world.progress.Food = { { 0, 0, 1 } }
    play(15)
    SIM.check("a Star Treat is left to the player", list() == "" and eggs.StarTreat == 3)
    -- one the game does not count
    refuse = true
    world.quests.Food.Tasks[1] = { Type = "Use Items", Item = "Pineapple", Amount = 10, Description = "Feed 10 Pineapples to your Bees." }
    world.progress.Food = { { 0, 0, 10 } }
    play(60)
    SIM.check("it did not count: one try, then a wait", #fed == 1 and SIM.logged("[Quest FAIL] feeding") ~= nil)
end

-- Use Materials: again when the buff has run out, not while a stronger drink covers it (times read live)
function SCENES.materials()
    local config = SIM.settings("autofarm.enabled=false;items.interval=60")
    world.buffs = {
        Oil = { Dur = 600, OverriddenBy = { "Super Smoothie" } },
        ["Red Extract"] = { Dur = 600, OverriddenBy = { "Purple Potion", "Super Smoothie" } },
        ["Purple Potion"] = { Dur = 900, OverriddenBy = { "Super Smoothie" } },
        ["Super Smoothie"] = { Dur = 1200 },
    }
    for name in pairs(world.buffs) do
        world.actives[name] = 1
    end
    world.actives.Glitter = 905
    world.actives.Gumdrops = 1
    local eggs, used = world.stats.Eggs, {}
    for _, name in ipairs({ "Oil", "RedExtract", "PurplePotion", "SuperSmoothie", "Glitter", "Gumdrops" }) do
        eggs[name] = 50
    end
    local command = SIM.invoke.PlayerActivesCommand
    SIM.invoke.PlayerActivesCommand = function(a, ...)
        local name = a.Name
        used[name] = (used[name] or 0) + 1
        if world.buffs[name] then
            task.delay(1.5, function() -- the server's answer
                world.buffs[name].start = workspace:GetServerTimeNow()
            end)
        end
        return command and command(a, ...)
    end
    local function read()
        local list = {}
        for name, count in pairs(used) do
            table.insert(list, name .. " " .. count)
        end
        table.sort(list)
        list = table.concat(list, ", ")
        SIM.print(list)
        return list
    end
    config.set("items.list", { Oil = true, Gumdrops = true, Glitter = true })
    config.set("items.autouse", true)
    SIM.run(590, 1 / 4)
    SIM.check("one Oil in ten minutes, one Glitter in fifteen, Gumdrops every minute", read() == "Glitter 1, Gumdrops 10, Oil 1")
    SIM.run(30, 1 / 4)
    SIM.check("the next Oil when it has run out", used.Oil == 2)
    SIM.run(300, 1 / 4)
    SIM.check("Glitter after its cooldown", used.Glitter == 2 and used.Oil == 2)
    -- the drinks that cover others
    config.set("items.autouse", false)
    SIM.run(2)
    table.clear(used)
    for _, buff in pairs(world.buffs) do
        buff.start = nil
    end
    config.set("items.list", { Oil = true, ["Red Extract"] = true, ["Purple Potion"] = true, ["Super Smoothie"] = true })
    config.set("items.autouse", true)
    SIM.run(1100, 1 / 4)
    SIM.check("a Super Smoothie has the others in it", read() == "Super Smoothie 1")
    eggs.SuperSmoothie = 0
    SIM.run(900, 1 / 4)
    SIM.check("none left: the potion, and the Oil it does not cover", read() == "Oil 2, Purple Potion 1, Super Smoothie 1")
    -- a longer pause of the player's own is kept
    config.set("items.list", { Oil = true })
    config.set("items.interval", 600)
    world.buffs.Oil.Dur = 120
    SIM.run(1200, 1 / 4)
    SIM.check("Use Every is the least", used.Oil <= 4)
end

-- Royal Jelly for crafting, bought with honey: only what the goal's next order lacks, and within the limit
function SCENES.jelly()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local JellyShop = SIM.require("Features/Progression/JellyShop")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local Stats = SIM.require("Features/Home/Stats")
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.skipworse=false")
    openShop()
    table.clear(world.badges)
    world.noMonsters = true
    world.stats.Badges = { Old = 15 }
    Stats.honeyPerHour = function()
        return 1e6
    end
    Stats.uptime = function()
        return 3600
    end
    local eggs, honey = world.stats.Eggs, world.honey.p
    for name in pairs(eggs) do
        eggs[name] = 0
    end
    -- as the game has it: 250,000 for the first, 10,000 more for each after it, 1,000,000 at most
    local bought, purchases, refuse = 0, {}, false
    local function price(amount)
        local total = 0
        for index = bought, bought + amount - 1 do
            total += math.min(250000 + 10000 * index, 1000000)
        end
        return total
    end
    world.prices.Eggs.RoyalJelly = function(package)
        return { Category = "Honey", Amount = price(package.Amount or 1) }
    end
    local shop, asked = SIM.invoke.ItemPackageEvent, 0
    SIM.invoke.ItemPackageEvent = function(action, package)
        if action ~= "Purchase" or package.Type ~= "RoyalJelly" then
            return shop(action, package)
        end
        asked += 1
        local cost = price(package.Amount)
        if refuse or honey.Value < cost then
            return false
        end
        honey.Value -= cost
        eggs.RoyalJelly += package.Amount
        bought += package.Amount
        table.insert(purchases, package.Amount)
        return true
    end
    local function list()
        local text = table.concat(purchases, ", ")
        SIM.print("bought", text, "/", JellyShop.share(), "/", JellyShop.status(), "/", honey.Value / 1e6)
        return text
    end
    local function finished(units) -- the order is done and claimed
        SIM.runUntil(function() -- the trip to the Blender may wait for the hive
            return world.stats.BlenderState ~= nil
        end, 60)
        SIM.check("an order for " .. units, world.stats.BlenderState ~= nil and world.stats.BlenderState.Count == units)
        eggs[world.stats.BlenderState.Recipe] = (eggs[world.stats.BlenderState.Recipe] or 0) + units
        world.stats.BlenderState = nil
    end
    config.set("progression.route", { { Type = "Purchase", Data = { "Honeycomb Belt", "Diamond Mask" }, Craft = true, Continue = true } })
    honey.Value = 300e6
    SIM.settings("progression.enabled=true;progression.grind=true")
    SIM.run(20)
    SIM.check("no fruit without Royal Jelly", FarmState.override() == nil)
    eggs.Pineapple = 1000
    SIM.run(20)
    SIM.check("off, as it comes: none is bought", #purchases == 0 and config.get("progression.buyjelly") == false)

    SIM.settings("progression.buyjelly=true;progression.jellylimit=100000000")
    eggs.Pineapple = 0
    SIM.run(25)
    SIM.check("on: fruit is fetched, the jelly can be had", FarmState.override() == "Pineapple Patch")
    SIM.check("but not bought before the rest is there", list() == "")
    eggs.Pineapple = 1000
    SIM.run(20)
    SIM.check("an hour of the Blender's work: 120", list() == "120" and math.abs(honey.Value - (300e6 - 91.5e6)) < 2e6)
    SIM.check("counted", JellyShop.share() == "91.5M of 100M" and config.get("progression.jellyspent") == 91.5e6)
    SIM.run(60)
    SIM.check("no more while that order runs", list() == "120")
    finished(12)
    SIM.run(30)
    SIM.check("8.5M left are not enough for one more", list() == "120" and JellyShop.status():find("limit is used up", 1, true) ~= nil)

    -- a new limit starts the count again; Keep Honey stays
    config.set("progression.keephoney", honey.Value - 35.5e6)
    SIM.settings("progression.jellylimit=400000000")
    SIM.check("counted from now", config.get("progression.jellyspent") == 0 and #purchases == 1)
    SIM.run(25)
    SIM.check("35M to spend: for three", list() == "120, 30")
    finished(3)
    config.set("progression.keephoney", 0)

    -- a purchase that does not arrive
    refuse, asked = true, 0
    SIM.run(40)
    list()
    SIM.check("one try, then it waits", asked == 1 and JellyShop.status():find("did not arrive", 1, true) ~= nil)
    refuse = false
    SIM.run(45)
    SIM.check("the next one is a small one", list() == "120, 30, 10")
    finished(1)

    -- a hive slot that costs less than all the jelly goes first
    eggs.Pineapple = 1000
    world.prices.HiveSlot["Hive Slot"] = 500e6
    config.set("progression.route", { { Type = "Bees", Data = 50 }, { Type = "Purchase", Data = { "Honeycomb Belt", "Diamond Mask" }, Craft = true, Continue = true } })
    local Hive = SIM.require("Game/Hive")
    Hive.emptyCells = function()
        return {}
    end
    SIM.run(30)
    SIM.check("a slot for 500M first", list() == "120, 30, 10" and AP.status():find("Honeycomb Belt", 1, true) ~= nil)
    world.prices.HiveSlot["Hive Slot"] = 5e9
    SIM.run(20)
    SIM.check("one for 5B can wait", list() == "120, 30, 10, 120")

    -- its own count on every account
    SIM.run(4)
    local own = FILESYS["AtlasX/cache/own-" .. SIM.require("Game/Player").get().Name .. ".json"] or ""
    SIM.check("the count is not in the shared config", own:find('"progression.jellyspent":160000000', 1, true) ~= nil
        and FILESYS["AtlasX/configs/" .. config.currentName() .. ".json"]:find('"jellyspent":0', 1, true) ~= nil)
end

-- the steps of a route and the cheapest item: what is to be finished, waits, or goes on beside it
function SCENES.steps()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local Hive = SIM.require("Game/Hive")
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.skipworse=false")
    openShop()
    table.clear(world.badges)
    world.noMonsters = true
    world.stats.Badges = { Old = 15 }
    world.stats.Eggs.Basic = 4
    world.honey.p.Value = 1000
    local function route(steps)
        config.set("progression.route", steps)
        SIM.run(12)
        SIM.print(AP.currentStep(), "|", (AP.status():gsub("\n", " / ")), "|", config.get("autofarm.field1"))
        return AP.currentStep(), AP.status()
    end
    SIM.settings("progression.enabled=true")
    local bees = Hive.beeCount()
    local step, status = route({
        { Type = "Field", Data = { "Sunflower Field" } },
        { Type = "Purchase", Data = { "Honeycomb Belt" }, Craft = true, Continue = true },
        { Type = "Bees", Data = bees + 1 },
        { Type = "Field", Data = { "Clover Field" } },
        { Type = "Purchase", Data = { "Diamond Drenchers" }, Continue = true },
        { Type = "Field", Data = { "Mushroom Field" } },
        { Type = "Purchase", Data = { "The Supreme Saturator" }, Continue = true },
    })
    SIM.check("the belt of the second step is the goal", step == 2 and status:find("Honeycomb Belt", 1, true) ~= nil)
    SIM.check("the bees of the third are looked after all the same", Hive.beeCount() == bees + 1)
    SIM.check("the field is that of the last step it has come to", config.get("autofarm.field1") == "Clover Field")

    step, status = route({
        { Type = "Purchase", Data = { "Porcelain Dipper", "Golden Gushers" } },
        { Type = "Purchase", Data = { "Silver Soakers" } },
    })
    SIM.check("a step to be finished first goes before cheaper ones", step == 1 and status:find("Porcelain Dipper", 1, true) ~= nil)
    step, status = route({
        { Type = "Field", Data = { "Sunflower Field" } },
        { Type = "Purchase", Data = { "Porcelain Dipper" }, Bees = 49 },
        { Type = "Field", Data = { "Clover Field" } },
        { Type = "Purchase", Data = { "Silver Soakers" } },
    })
    SIM.check("one that waits for bees holds up the rest", step == 2 and status:find("Waiting for 49 bees", 1, true) ~= nil and config.get("autofarm.field1") == "Sunflower Field")
    step, status = route({
        { Type = "Purchase", Data = { "Silver Soakers" }, Continue = true },
        { Type = "Purchase", Data = { "Porcelain Dipper" }, Bees = 49 },
    })
    SIM.check("...but not what comes before it", step == 1 and status:find("Saving for Silver Soakers", 1, true) ~= nil)
    world.honey.p.Value = 23e6
    SIM.run(12)
    SIM.check("then it waits", AP.currentStep() == 2 and AP.status():find("Waiting for 49 bees", 1, true) ~= nil)
    step, status = route({ { Type = "Purchase", Data = { "Silver Soakers" } } })
    SIM.check("nothing open: complete", step == nil and status:find("Route complete", 1, true) ~= nil)
    step = route({ { Type = "Purchase", Data = { "Porcelain Dipper" } }, { Type = "Purchase", Data = { "No Such Thing" } } })
    SIM.check("an unknown item further down does not matter yet", step == 1 and config.get("progression.enabled") == true)
    route({ { Type = "Purchase", Data = { "No Such Thing", "Porcelain Dipper" } } })
    SIM.check("one it has come to switches it off", config.get("progression.enabled") == false)
end

-- badges with Auto Progression: always collected; farmed until the Blender's gate opens, then only quick ones
function SCENES.badges()
    local FarmState = SIM.require("Features/Farming/FarmState")
    local Badges = SIM.require("Features/Farming/Badges")
    local Toys = SIM.require("Game/Toys")
    world.stats.Badges = { Old = 12 }
    world.noMonsters = true -- a lost fight closes a field, which is not what this is about
    world.badges.Honey[2] = 1200
    world.badges.Pine = { "Pine Tree Forest", 5, { 4000 } }
    world.capacity.p.Value, world.digRate = 5000000, 2000 -- a bag that takes minutes, as in the game
    local function step(seconds, field, perSecond)
        for _ = 1, seconds do
            SIM.run(1)
            for _, set in pairs(world.badges) do
                if field and set[1] == field then
                    set[2] += perSecond
                end
            end
        end
    end
    SIM.settings("autofarm.field1=Sunflower Field;progression.grind=false").set("progression.route", { { Type = "Purchase", Data = { "PlasticPlanter" } } })
    SIM.settings("progression.interval=60;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.enabled=true")
    step(10)
    SIM.check("the finished one is collected", world.stats.Badges.Honey == 1)
    local field, source = FarmState.override()
    SIM.check("Blender locked: the closest badge's field", field == "Clover Field" and source == "badges")
    step(9)
    SIM.print(Badges.progress())
    SIM.check("the count to the gate is shown", select(2, Badges.progress()) == "13 of 15")
    step(40, "Clover Field", 20)
    SIM.check("done, collected, the next one", world.stats.Badges.Clover == 1 and (FarmState.override()) == "Mushroom Field")
    step(60, "Mushroom Field", 20)
    SIM.check("collected too", world.stats.Badges.Mushroom == 1 and world.badgeTiers() == 15)
    SIM.check("the gate is open", Toys.gateReason("Badge Build Gate") == nil)
    SIM.check("the headline changes", (Badges.progress()) == "Badges collected" and select(2, Badges.progress()) == "15")
    -- 3995 left in Pine: quick
    world.badges.Mushroom[3][2] = 2000000
    for _ = 1, 60 do -- pollen comes in, until the farmer is sent to the quick one
        if FarmState.override() == "Pine Tree Forest" then
            break
        end
        step(1, "Mushroom Field", 20)
    end
    SIM.check("a quick one along the way", (FarmState.override()) == "Pine Tree Forest")
    step(80, "Pine Tree Forest", 100)
    SIM.check("collected as well", world.stats.Badges.Pine == 1)
    step(30, "Mushroom Field", 20)
    SIM.check("millions left are not quick: the route's field again", FarmState.override() == nil)

    SIM.settings("autofarm.enabled=false")
    world.badges.Pine = { "Pine Tree Forest", 5, { 1, 1000 } }
    step(20, "Mushroom Field", 20)
    SIM.check("badges do not start farming", FarmState.override() == nil)
    SIM.settings("autofarm.enabled=true")
    step(20, "Mushroom Field", 20)
    SIM.check("quick again", (FarmState.override()) == "Pine Tree Forest")
    SIM.settings("progression.enabled=false")
    step(2)
    SIM.check("off with Auto Progression", FarmState.override() == nil and Badges.progress() == nil)

    -- a badge the server will not give is not asked for in every scan
    world.badges.Honey[2] = 5000000
    world.badgesRefused = true
    local before = #world.calls
    SIM.settings("autofarm.farmbadges=true")
    step(60)
    local asked = 0
    for index = before + 1, #world.calls do
        asked += world.calls[index][1] == "BadgeEvent" and 1 or 0
    end
    SIM.check("asked once in a minute", asked == 1)
    SIM.check("Farm Badges by itself always farms one", FarmState.override() ~= nil)
end

-- which badge comes first: the one done soonest at the speed each field really has, never beside a boss
function SCENES.badgeorder()
    local FarmState = SIM.require("Features/Farming/FarmState")
    local Badges = SIM.require("Features/Farming/Badges")
    world.stats.Badges = { Old = 20 } -- the Blender's gate is open
    world.noMonsters = true
    world.capacity.p.Value = 5000000
    world.fieldRates = { ["Mountain Top Field"] = 2000, ["Stump Field"] = 700, ["Cactus Field"] = 1700, ["Mushroom Field"] = 500, ["Dandelion Field"] = 250, ["Clover Field"] = 600 }
    table.clear(world.badges)
    local function badge(name, field, left)
        world.badges[name] = { field, 0, { left } }
    end
    badge("Stump", "Stump Field", 60000) -- the least pollen left: what it went for before
    badge("Mushroom", "Mushroom Field", 90000) -- 3 min there
    badge("Cactus", "Cactus Field", 200000) -- 2 min there
    badge("Dandelion", "Dandelion Field", 400000) -- 27 min there
    world.spawners.StumpSnail.readyAt = 0
    SIM.settings("progression.grind=false").set("progression.route", { { Type = "Purchase", Data = { "PlasticPlanter" } } }) -- no field of its own
    SIM.settings("autofarm.field1=Mountain Top Field;combat.avoidmobs=false;progression.interval=60;progression.nobasic=false;progression.giftedbasic=false;progression.buildhive=false;progression.grind=false;progression.enabled=true")
    local first
    for _ = 1, 90 do
        play(1)
        first = first or FarmState.override()
    end
    SIM.print(Badges.status())
    SIM.print(Badges.order())
    SIM.check("most pollen left but done soonest: first", first == "Cactus Field")
    SIM.check("the snail is up: said, and not gone to", SIM.logged("leaving out Stump Field while the Stump Snail is up") ~= nil and Badges.order():find("Stump Field (Stump Snail)", 1, true) ~= nil)
    local order = {}
    for _ = 1, 500 do
        play(1)
        local field = FarmState.override()
        if order[#order] ~= (field or "usual") then
            table.insert(order, field or "usual")
        end
    end
    SIM.print(table.concat(order, " > "), "|", Badges.status())
    SIM.check("then the next one, one after the other", world.stats.Badges.Cactus == 1 and world.stats.Badges.Mushroom == 1)
    SIM.check("27 minutes for one is not along the way", not world.stats.Badges.Dandelion and FarmState.override() == nil)
    SIM.check("no going back and forth", table.concat(order, " > ") == "Cactus Field > Mushroom Field > usual")
    SIM.check("the snail's field was never farmed", world.badges.Stump[2] == 0)
    world.spawners.StumpSnail.readyAt = os.clock() + 90000
    play(60)
    SIM.check("the snail is dead: now it is", (FarmState.override()) == "Stump Field")
    for _ = 1, 3 do
        world.die()
        play(12)
    end
    SIM.check("a death does not change that", (FarmState.override()) == "Stump Field" and world.deaths == 3)
end

-- Field Choice with the hive, collector and speeds of a real account (28 bees, 2026-12-23/24)
function SCENES.reason()
    local Autofarm, FarmState = SIM.require("Features/Farming/Autofarm"), SIM.require("Features/Farming/FarmState")
    local Safety = SIM.require("Features/Farming/Safety")
    world.noMonsters = true
    table.clear(world.badges)
    SIM.settings("autofarm.field1=Clover Field;autofarm.fieldchoice=The Field Above;autofarm.leavedanger=true")
    local function shown(text)
        return SIM.runUntil(function()
            return SIM.window().TitleBar.Text == text
        end, 40)
    end
    SIM.check("the player's own field", shown("Farming Clover Field (Your Pick)"))
    for source, word in pairs({ quest = "Quest", grind = "Materials", badges = "Badge" }) do
        FarmState.setOverride(source, "Clover Field", 90)
        SIM.check(word .. ": the same field, another reason", shown(("Farming Clover Field (%s)"):format(word)))
        FarmState.clearOverride(source)
    end
    SIM.settings("autofarm.fieldchoice=Best For My Bees")
    SIM.run(8)
    local reason = Autofarm.reason(Autofarm.currentField())
    SIM.check("chosen for the bees: " .. reason, reason == "Best Field" or reason == "Testing")
    SIM.settings("autofarm.fieldchoice=The Field Above")
    Safety.flee("Clover Field")
    SIM.check("a lost fight", Autofarm.reason(Autofarm.currentField()) == "Safer Field")
end

function SCENES.fieldchoice()
    local Autofarm = SIM.require("Features/Farming/Autofarm")
    local FieldScore = SIM.require("Game/FieldScore")
    local Safety = SIM.require("Features/Farming/Safety")
    world.noMonsters = true
    SIM.bees = 28
    local types = {}
    world.module("BeeTypes", { GetTypes = function()
        return types
    end, Get = function(name)
        return types[name]
    end })
    for name, data in pairs({ -- amount, seconds, colour
        Looker = { 13, 4 }, Brave = { 10, 4 }, Bubble = { 10, 4, "Blue" }, Commander = { 15, 4 }, Rad = { 13, 4, "Red" }, Honey = { 10, 4 }, Hasty = { 10, 3 },
        Shocked = { 10, 4 }, Rage = { 10, 4, "Red" }, Ninja = { 10, 2, "Blue" }, Demo = { 10, 4 }, Rascal = { 10, 4, "Red" }, Fire = { 10, 4, "Red" }, Cool = { 10, 3, "Blue" },
        Cobalt = { 10, 4, "Blue" }, Demon = { 35, 4, "Red" }, Bumble = { 18, 4, "Blue" }, Buoyant = { 15, 5, "Blue" }, Spicy = { 14, 4, "Red" },
    }) do
        types[name] = types[name] or {}
        types[name].GatherAmount, types[name].GatherTime, types[name].ColorType = data[1], data[2], data[3] or "Colorless"
        types[name][(data[3] or "White") .. "GatherBonus"] = data[3] and 2 or 1
    end
    local function hive(list)
        local comb, index = {}, 0
        for name, count in pairs(list) do
            for _ = 1, count do
                local x, y = "x" .. index % 5 + 1, "y" .. index // 5 + 1
                comb[x] = comb[x] or {}
                comb[x][y] = { Type = name, Lvl = 7, Traits = {} }
                index += 1
            end
        end
        world.stats.Honeycomb = comb
    end
    hive({ Looker = 1, Brave = 1, Bubble = 2, Commander = 2, Rad = 3, Honey = 1, Hasty = 3, Shocked = 2, Rage = 2, Ninja = 1, Demo = 1, Rascal = 2, Fire = 1, Cool = 1, Cobalt = 1, Demon = 1, Bumble = 3 })
    world.stats.EquippedCollector = "Bubble Wand"
    local wand = { Stamp = "Ring3", Powers = { White = 6, Red = 6, Blue = 12 }, Cooldown = 0.75, Description = "Collects 6 pollen from 16 patches in 0.75 seconds." }
    world.module("Collectors", { Get = function()
        return wand
    end })
    world.stats.Modifiers.PollenBonus = {
        ["Color:Red,"] = { Mods = { { Op = "Add", Value = 0.1 } } },
        ["Color:Blue,"] = { Mods = { { Op = "Add", Value = 0.1 }, { Op = "Add", Value = 9, Dur = 30 } } }, -- a passing one does not count
        ["Color:White,"] = { Mods = { { Op = "Add", Value = 0.15 } } },
        _ = { Mods = { { Op = "Add", Value = 0.15 } } },
        ["Tag:Tool,"] = { Mods = { { Op = "Add", Value = 0.05 } } },
    }
    local power, bees = FieldScore.hive(world.stats, types, wand)
    SIM.print(("power red %d white %d blue %d of %d bees"):format(power.Red, power.White, power.Blue, bees.all))
    local list = {}
    for _, field in ipairs({ "Mountain Top Field", "Cactus Field", "Pumpkin Patch", "Pine Tree Forest", "Bamboo Field", "Pineapple Patch", "Blue Flower Field" }) do
        table.insert(list, { field, FieldScore.of(workspace.FlowerZones[field], power) })
        SIM.print(list[#list][1], math.floor(list[#list][2]))
    end
    local function above(a, b)
        return list[a][2] > list[b][2]
    end
    SIM.check("as measured: the Mountain Top first, Bamboo, Pineapple and Blue Flower last", above(1, 2) and above(1, 4) and above(2, 5) and above(3, 5) and above(4, 5) and above(5, 7) and above(6, 7))

    local config = SIM.settings("autofarm.field1=Dandelion Field;autofarm.enabled=true")
    play(3)
    SIM.check("The Field Above: the player's own", Autofarm.currentField() == "Dandelion Field")
    config.set("autofarm.fieldchoice", "Best For My Bees")
    play(30)
    SIM.check("this hive: the Mountain Top", Autofarm.currentField() == "Mountain Top Field" and SIM.logged("trying Mountain Top Field, 1 of 9 (28 bees: 8 blue, 9 red, 0 white)") ~= nil)
    SIM.check("it is really farmed", world.fieldAt(game:GetService("Players").LocalPlayer.Character.HumanoidRootPart.Position) == "Mountain Top Field")
    for color, field in pairs({ Blue = "Pine Tree Forest", Red = "Rose Field", White = "Pumpkin Patch" }) do
        config.set("autofarm.fieldchoice", ("Best %s Field"):format(color))
        play(1)
        SIM.check("best " .. color, Autofarm.currentField() == field)
    end
    config.set("autofarm.fieldchoice", "Best For My Bees")
    hive({ Bumble = 6, Buoyant = 12, Bubble = 2, Commander = 4, Hasty = 4 })
    play(7)
    SIM.check("a blue hive moves on to the Pine Tree Forest", Autofarm.currentField() == "Pine Tree Forest")
    hive({ Rad = 8, Spicy = 12, Commander = 4, Hasty = 4 })
    play(7)
    SIM.check("a red one to the Rose Field", Autofarm.currentField() == "Rose Field")
    Safety.flee("Rose Field")
    play(1)
    SIM.check("closed for a minute: the next best", Autofarm.currentField() ~= "Rose Field" and Autofarm.currentField() ~= "Dandelion Field")
    config.set("autofarm.fieldchoice", "The Field Above")
    play(1)
    SIM.check("back to the player's own", Autofarm.currentField() == "Dandelion Field")
    -- a config from before: Farm Best Field with a colour
    local id = config.currentName()
    config.set("progression.bestfield", true)
    config.set("progression.fieldcolor", "Blue")
    config.save()
    SIM.check("an old Farm Best Field is taken over", config.load(id) ~= false and config.get("autofarm.fieldchoice") == "Best Blue Field" and config.get("progression.bestfield") == false)
end

-- Field Choice farms the best few by its score in turn and keeps the one that makes the most honey (as on the owner's red
-- hive: the Pepper Patch fills the bag, the flames of the Rose Field make honey at once)
function SCENES.fieldtrial()
    local Autofarm = SIM.require("Features/Farming/Autofarm")
    local FieldTrial = SIM.require("Features/Farming/FieldTrial")
    local FieldChoice = SIM.require("Features/Farming/FieldChoice")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local PLAYER = game:GetService("Players").LocalPlayer
    world.noMonsters = true
    world.noTokens = true
    SIM.bees = 45
    for _, cell in ipairs(SIM.require("Game/Hive").owned().Cells:GetChildren()) do -- enough bees for the Pepper Patch
        local index = (cell.CellY.Value - 1) * 5 + cell.CellX.Value
        cell.CellLocked.Value = index > 45
        if index <= 45 and cell.CellType.Value == "Empty" then
            cell.CellType.Value = "BasicBee"
        end
    end
    local types = { Spicy = { GatherAmount = 14, GatherTime = 4, ColorType = "Red", RedGatherBonus = 2 }, Hasty = { GatherAmount = 10, GatherTime = 3, ColorType = "Colorless" } }
    world.module("BeeTypes", { GetTypes = function()
        return types
    end, Get = function(name)
        return types[name]
    end })
    local function hive(red, level)
        local comb = {}
        for index = 0, 44 do
            local x, y = "x" .. index % 5 + 1, "y" .. index // 5 + 1
            comb[x] = comb[x] or {}
            comb[x][y] = { Type = index < red and "Spicy" or "Hasty", Lvl = level, Traits = {} }
        end
        world.stats.Honeycomb = comb
    end
    hive(35, 15)
    world.capacity.p.Value = 3000000
    world.convertRate = 60000
    world.fieldRates = { ["Pepper Patch"] = 40000, ["Rose Field"] = 8000, ["Strawberry Field"] = 15000, ["Mushroom Field"] = 5000 }
    local flames = { ["Rose Field"] = 90000, ["Pepper Patch"] = 10000, ["Strawberry Field"] = 5000 }
    local seen, order = {}, {}
    world.onStep = function(dt)
        local field = world.fieldAt(PLAYER.Character.HumanoidRootPart.Position)
        if flames[field] then
            world.honey.p.Value += flames[field] * dt
        end
        local now = Autofarm.currentField()
        if now ~= order[#order] then
            table.insert(order, now)
        end
        seen[field or "away"] = (seen[field or "away"] or 0) + dt
    end
    local link = game:GetService("RunService").Heartbeat:Connect(function(dt)
        world.onStep(dt)
    end)
    FieldTrial.LEAST, FieldTrial.MOST, FieldTrial.MEMORY = 40, 80, 200
    -- the owner's red hive, as read in the game: the Rose Field is among the three that are tried, whatever the colour asked for
    do
        local FieldScore = SIM.require("Game/FieldScore")
        local bees = { -- kind = { how many, amount, seconds, colour }
            Precise = { 13, 20, 4, "Red" }, Spicy = { 11, 14, 4, "Red" }, Vector = { 9, 18, 4 }, Festive = { 1, 40, 4, "Red" }, Crimson = { 1, 10, 4, "Red" }, Riley = { 1, 10, 2, "Red" },
            Cobalt = { 1, 10, 4, "Blue" }, Vicious = { 1, 10, 4, "Blue" }, Carpenter = { 2, 10, 3 }, Fuzzy = { 1, 100, 6 }, Photon = { 1, 20, 2 }, Music = { 1, 16, 4 }, Commander = { 1, 15, 4 },
            Bear = { 1, 15, 2 }, Hasty = { 1, 10, 3 }, Tabby = { 1, 10, 4 }, Gummy = { 1, 10, 4 }, Basic = { 1, 10, 4 }, Baby = { 1, 10, 5 },
        }
        local kinds, comb, index = {}, {}, 0
        for name, data in pairs(bees) do
            kinds[name] = { GatherAmount = data[2], GatherTime = data[3], ColorType = data[4] or "Colorless", [(data[4] or "White") .. "GatherBonus"] = data[4] and 2 or 1 }
            for _ = 1, data[1] do
                local x, y = "x" .. index % 5 + 1, "y" .. index // 5 + 1
                comb[x] = comb[x] or {}
                comb[x][y] = { Type = name, Lvl = 15, Traits = {} }
                index += 1
            end
        end
        local function add(...)
            local mods = {}
            for _, value in ipairs({ ... }) do
                table.insert(mods, { Op = "Add", Value = value })
            end
            return { Mods = mods }
        end
        local power = FieldScore.hive({ Honeycomb = comb, Modifiers = { PollenBonus = {
            ["Color:Red,"] = add(0.25, 0.5, 0.24, 0.15, 0.59), ["Color:White,"] = add(0.3, 1, 0.23, 0.42, 0.61, 0.05), ["Color:Blue,"] = add(0.25, 0.5, 0.53), _ = add(0.1, 0.25, 0.15, 0.12, 0.01),
        } } }, kinds, { Powers = { Red = 0, White = 0, Blue = 0 }, Cooldown = 0.47 })
        local list = {}
        for _, zone in ipairs(workspace.FlowerZones:GetChildren()) do
            if zone.Name ~= "Stump Field" and zone.Name ~= "Ant Field" then
                table.insert(list, { zone.Name, FieldScore.of(zone, power) or 0 })
            end
        end
        table.sort(list, function(a, b)
            return a[2] > b[2]
        end)
        local first = {}
        for place = 1, 5 do
            table.insert(first, ("%s %d%%"):format(list[place][1], list[place][2] / list[1][2] * 100))
        end
        SIM.print("a red hive of 50:", table.concat(first, ", "))
        SIM.check("a red hive of 50 tries the Rose Field too", list[1][1] == "Rose Field" or list[2][1] == "Rose Field" or list[3][1] == "Rose Field")
    end
    local config = SIM.settings("autofarm.field1=Dandelion Field;autofarm.fieldchoice=Best Red Field;autofarm.enabled=true")
    play(5)
    SIM.check("the best by its score first", Autofarm.currentField() == "Pepper Patch" and FieldChoice.status() == "Trying the best fields, 1 of 9: Pepper Patch")
    -- a quest in between does not count
    FarmState.setOverride("quest", "Clover Field", 20, "a quest")
    play(60)
    FarmState.clearOverride("quest")
    play(5)
    SIM.check("back to the trial after a quest", Autofarm.currentField() == "Pepper Patch" and FieldTrial.rate("Pepper Patch") == nil)
    local limit = NOW + 1600
    while NOW < limit and not (FieldTrial.rate("Pepper Patch") and FieldTrial.rate("Rose Field") and FieldTrial.rate("Strawberry Field")) do
        play(10)
    end
    SIM.print("in turn", table.concat(order, ", "))
    for _, field in ipairs({ "Pepper Patch", "Rose Field", "Strawberry Field" }) do
        SIM.print(field, math.floor(FieldTrial.rate(field) or -1), "honey a second")
    end
    play(10)
    SIM.check("in turns, three times", table.concat(order, ", "):find(("Pepper Patch, Rose Field, Strawberry Field, "):rep(3), 1, true) ~= nil)
    -- a try ends at the hive: from there to the next field, not back to the old one first
    local ended, back, tries = nil, 0, 0
    for _, entry in ipairs(SIM.logs) do
        local field = entry.text:match("Field Choice: (.+) made ")
        if field then
            ended = field
            tries += 1
        elseif ended and entry.text:find("[Tween OK] reached", 1, true) then
            back += entry.text:find("reached " .. ended, 1, true) and 1 or 0
            ended = nil
        end
    end
    SIM.check(("a try that ended at the hive: straight to the next field (%d of %d went back first)"):format(back, tries), tries >= 9 and back == 0)
    SIM.check("each was tried", FieldTrial.rate("Pepper Patch") ~= nil and FieldTrial.rate("Rose Field") ~= nil and FieldTrial.rate("Strawberry Field") ~= nil)
    SIM.check("the rates are what they made", FieldTrial.rate("Rose Field") > 70000 and FieldTrial.rate("Rose Field") < 98000 and FieldTrial.rate("Pepper Patch") > 20000 and FieldTrial.rate("Pepper Patch") < 50000)
    SIM.check("the one that pays most is kept", Autofarm.currentField() == "Rose Field")
    SIM.print(FieldChoice.status())
    SIM.check("the tab says so", FieldChoice.status():find("^Now: Rose Field, about [%d%.]+k honey a second$") ~= nil)
    table.clear(order)
    play(400)
    SIM.check("and it stays there", #order == 1 and order[1] == "Rose Field")
    SIM.check("the tab has room for the line", #FieldChoice.status() < 70)
    -- it is measured on: when it no longer pays, the next best one is farmed
    flames["Rose Field"] = 0
    local drop = NOW + 900
    while NOW < drop and Autofarm.currentField() == "Rose Field" do
        play(10)
    end
    SIM.print(("Rose Field given up after %d s"):format(NOW - drop + 900))
    SIM.check("a field that stops paying is left", Autofarm.currentField() == "Pepper Patch")
    flames["Pepper Patch"] = 90000
    -- the next start knows it
    getgenv().AtlasX.Reload()
    SIM.runUntil(function()
        return getgenv().AtlasX and not getgenv().AtlasX.Loading
    end, 60)
    Autofarm, FieldTrial, FieldChoice = SIM.require("Features/Farming/Autofarm"), SIM.require("Features/Farming/FieldTrial"), SIM.require("Features/Farming/FieldChoice")
    play(8)
    SIM.check("after a restart it goes there at once", Autofarm.currentField() == "Pepper Patch" and FieldTrial.rate("Pepper Patch") ~= nil)
    -- a hive that has grown is tried again, the player's own choice ends it
    hive(35, 17)
    play(7)
    SIM.check("a hive that has changed: once more each", FieldTrial.rate("Rose Field") == nil and FieldChoice.status():find("Trying the best fields, 7 of 9", 1, true) ~= nil)
    SIM.settings("autofarm.fieldchoice=The Field Above")
    play(200)
    SIM.check("The Field Above: no trial", Autofarm.currentField() == "Dandelion Field" and FieldChoice.status() == "" and FieldTrial.rate("Pepper Patch") == nil)
    link:Disconnect()
end

-- planning on the real hive, saving the plan by name, and the Royal Jelly choice
function SCENES.hiveeditor()
    local HivePlans = SIM.require("Features/Hive/HivePlans")
    local HiveSpace = SIM.require("Game/HiveSpace")
    local World = SIM.require("Features/Hive/HiveEditor")
    local Editor = SIM.require("UI/HiveEditor")
    local Runner = SIM.require("Features/Runner")
    local config = SIM.settings("ui.animations=false;ui.theme=ToT")
    local window = SIM.window()
    SIM.layoutEvery = 1
    SIM.run(8)
    SIM.check("farming before", Runner.current() ~= nil and Runner.current().Name == "Autofarm")

    local wall = HiveSpace.read()
    local first, last = wall.cells["1,1"], wall.cells["5,10"]
    SIM.check("seen from the front, column 1 is on the left and row 1 at the bottom", first.x < last.x and first.y > last.y)
    SIM.check("it faces the player's pad", wall.normal.Z < -0.99)
    SIM.check("all cells", wall.cells["2,10"].y < wall.cells["1,10"].y and math.abs(wall.height - 36.96) < 0.1)

    window.TabsByName.Hive:Select()
    SIM.run(1)
    local open = SIM.find(window.TabsByName.Hive.Frame, function(object)
        return object.Name == "Label" and object.Text == "Edit On My Hive"
    end)
    SIM.check("the button is in the Hive tab", open ~= nil)
    SIM.press(open.Parent)
    SIM.run(6)
    local gui
    for _, child in ipairs(gethui():GetChildren()) do
        gui = child.Name == "AtlasXHiveEditor" and child or gui
    end
    SIM.check("open, the window is away", Editor.isOpen() and gui ~= nil and not window.Visible)
    local camera = workspace.CurrentCamera
    SIM.check("the camera looks at the hive", camera.CameraType == Enum.CameraType.Scriptable and camera.CFrame.LookVector.Z > 0.99)
    SIM.check("the character waits at the hive", Runner.current().Name == "Hive Editor" and (world.charPos() - Vector3.new(world.hiveX, 5.9, 331)).Magnitude < 14)

    -- every button lies on its cell: the cell's place in the world, seen through the camera
    local screen, tan = gui.AbsoluteSize, math.tan(math.rad(camera.FieldOfView) / 2)
    local worst, bar = 0, -gui.AbsolutePosition.Y -- places are told from below the top bar
    for key in pairs(wall.cells) do
        local place = world.hives[3].inst.Cells["C" .. key].BeeCFrame.Value.Position + wall.normal * 1.75
        local seen = camera.CFrame:PointToObjectSpace(place)
        local x = screen.X / 2 + seen.X / -seen.Z / tan * screen.Y / 2
        local y = screen.Y / 2 - seen.Y / -seen.Z / tan * screen.Y / 2
        local bx, by = SIM.centre(SIM.named(gui, "Cell_" .. key))
        worst = math.max(worst, math.abs(bx - x), math.abs(by + bar - y))
    end
    SIM.check(("the buttons lie on the cells (%.2f px off at most)"):format(worst), worst < 1.5)
    local panel = SIM.named(gui, "Panel")
    local hive = SIM.named(gui, "Hive")
    SIM.check("hive and panel do not overlap", hive.AbsolutePosition.X + hive.AbsoluteSize.X <= panel.AbsolutePosition.X)
    SIM.check("all on the screen", hive.AbsolutePosition.X >= 0 and hive.AbsolutePosition.Y + bar >= 0 and hive.AbsolutePosition.Y + bar + hive.AbsoluteSize.Y <= screen.Y)
    if SNAP then SIM.snap("editor0") end

    local function bee(name)
        return SIM.find(panel, function(object)
            return object.Name == "Label" and object.Text == name and object.Parent.Name == "Choice"
        end).Parent
    end
    local function tap(object)
        SIM.press(object, TOUCH)
        SIM.run(0.3)
    end
    -- the flying bees come home and hover before the cells
    local bees = workspace:FindFirstChild("Bees") or world.mk("Folder", { Name = "Bees" }, workspace)
    local function flying(name)
        local body = world.mk("Part", { Name = name, Anchored = true, CanCollide = false }, bees)
        world.mk("Decal", { Name = "FaceTexture" }, body)
        world.mk("Trail", { Name = "Trail" }, body)
        world.mk("Fire", { Name = "Fire" }, world.mk("Attachment", { Name = "FireAttachment" }, body)) -- a Fire Bee's
        return body
    end
    local function onScreen(body)
        return body.LocalTransparencyModifier < 1 or body.FaceTexture.LocalTransparencyModifier < 1 or body.Trail.LocalTransparencyModifier < 1
            or body.FireAttachment.Fire.LocalTransparencyModifier < 1
    end
    local first = flying("Hasty")
    SIM.run(0.05)
    SIM.check("a bee before the hive is off the screen", not onScreen(first))
    local spark = world.mk("ParticleEmitter", { Name = "BuffSparkles", LocalTransparencyModifier = 0.25 }, first)
    SIM.run(0.05)
    SIM.check("its new sparkles too", spark.LocalTransparencyModifier == 1)
    spark.Parent = workspace
    SIM.run(0.05)
    SIM.check("used somewhere else they are as they were", spark.LocalTransparencyModifier == 0.25)
    spark.Parent = first
    tap(SIM.named(gui, "Cell_3,4"))
    tap(bee("Hasty"))
    SIM.check("tap a cell, tap a bee", HivePlans.current()["3,4"] == "HastyBee" and config.get("hive.plancells")["3,4"] == "HastyBee")
    local BeeLook = SIM.require("Game/BeeLook")
    local function standing(key)
        local folder = camera:FindFirstChild("HivePlanCells")
        return folder and folder:FindFirstChild(key)
    end
    local ownCells = SIM.require("Game/Hive").owned().Cells
    local function drawn(cell) -- how much of a cell of the hive itself is on the screen
        local count = 0
        for _, object in ipairs(cell:GetDescendants()) do
            if object:IsA("BasePart") or object:IsA("Decal") then
                count += object.LocalTransparencyModifier < 1 and 1 or 0
            elseif object:IsA("SurfaceGui") then
                count += object.Enabled and 1 or 0
            end
        end
        return count
    end
    local function allDrawn(but)
        for _, cell in ipairs(ownCells:GetChildren()) do
            local count = cell:FindFirstChild("Backplate") and drawn(cell)
            -- rim, plate, sign and its part, level and its part; a gifted bee has a star more
            if count and (cell.Name == but and count > 0 or cell.Name ~= but and count < 6) then
                return false
            end
        end
        return true
    end
    SIM.check("the bee that was there is off the screen, the others are not", allDrawn("C3,4"))
    local made, hasty = standing("3,4"), BeeLook.of("HastyBee")
    SIM.check("its honeycomb cell stands in the slot", made ~= nil and made.Backplate.Color == hasty.Plate and made.Faceplate.Decal.Texture == hasty.Symbol
        and made.Faceplate.Decal.Color3 == hasty.Tint and made.Cell.Transparency == 0)
    local slot = ownCells["C3,4"].BeeCFrame.Value.Position
    SIM.check("in its place, half a stud before it", math.abs(made.Cell.Position.X - slot.X) < 0.01 and math.abs(made.Cell.Position.Z - (345.3 - 0.5)) < 0.01)
    SIM.check("no photo of the bee", not SIM.named(gui, "Cell_3,4").Ghost.Visible and SIM.named(gui, "Cell_3,4").BackgroundTransparency == 1)
    SIM.check("the list shows the cells as well", bee("Hasty"):FindFirstChild("Cell") ~= nil and bee("Hasty").Cell.Image == hasty.Symbol and bee("Hasty").Cell.BackgroundColor3 == hasty.Plate)
    tap(SIM.named(gui, "Cell_5,10"))
    tap(bee("Looker"))
    SIM.check("a locked slot can be planned", HivePlans.current()["5,10"] == "LookerBee")
    SIM.check("faint in there", standing("5,10").Cell.Transparency == 0.5)
    tap(SIM.named(gui, "Cell_1,1"))
    SIM.check("the cell says what is there", SIM.named(panel, "Cell").Text == "Cell 1,1, now: Basic Bee")
    if SNAP then SIM.snap("editor1") end
    tap(bee("Cool"))
    tap(bee("Cool"))
    SIM.check("the same bee again takes it out", HivePlans.current()["1,1"] == nil)
    SIM.check("its cell is gone, the bee's own is back", standing("1,1") == nil and drawn(ownCells["C1,1"]) == 6 and ownCells["C1,1"].LevelPart.SurfaceGui.Enabled)
    tap(SIM.named(panel, "Undo"))
    SIM.check("undo", HivePlans.current()["1,1"] == "CoolBee")
    SIM.check("nothing of the old bee is left to see", standing("1,1") ~= nil and drawn(ownCells["C1,1"]) == 0)
    SIM.check("only there", drawn(ownCells["C2,1"]) == 6)
    ownCells["C1,1"].Faceplate.Decal:Destroy() -- its bee was rolled into another one: the game dresses the cell anew
    world.mk("Decal", { Name = "Decal", Texture = "rbxassetid://2" }, ownCells["C1,1"].Faceplate)
    SIM.run(0.05)
    SIM.check("a new sign of it does not show up either", drawn(ownCells["C1,1"]) == 0)
    tap(SIM.named(panel, "Clear"))
    SIM.check("clear", next((HivePlans.current())) == nil)
    tap(SIM.named(panel, "Undo"))
    SIM.check("undone", HivePlans.current()["3,4"] == "HastyBee")

    -- only the new bees have a face
    local faces = SIM.named(panel, "Faces")
    local function faceless(planned) -- rim and plate are left of every bee, nothing of those in `planned`
        for _, cell in ipairs(ownCells:GetChildren()) do
            if cell:FindFirstChild("Backplate") and drawn(cell) ~= (planned[cell.Name] and 0 or 2) then
                return false
            end
        end
        return true
    end
    SIM.check("a button for the old faces", faces.Label.Text == "Hide Old Faces")
    tap(faces)
    SIM.check("they are gone, the plain cells are not", faceless({ ["C1,1"] = true, ["C3,4"] = true }))
    SIM.check("it turns them back on", faces.Label.Text == "Show Old Faces" and config.get("hive.hidefaces") == true)
    SIM.check("the new bee has its face", standing("3,4").Faceplate.Decal.LocalTransparencyModifier == 0 and standing("3,4").Faceplate.Decal.Transparency == 0)
    if SNAP then SIM.snap("editor2") end
    tap(SIM.named(gui, "Cell_2,1"))
    tap(bee("Bumble"))
    SIM.check("a bee planned over a plain cell", standing("2,1") ~= nil and drawn(ownCells["C2,1"]) == 0)
    tap(bee("Bumble"))
    SIM.check("taken out again: the plain cell is back, the old face is not", standing("2,1") == nil and drawn(ownCells["C2,1"]) == 2)
    local hatched = world.mk("Part", { Name = "Faceplate" }, ownCells["C1,7"])
    local itsFace = world.mk("Decal", { Name = "Decal" }, hatched)
    SIM.run(0.05)
    SIM.check("a bee that hatches meanwhile has none either", itsFace.LocalTransparencyModifier == 1)
    hatched:Destroy()

    -- the panel on small screens
    for _, size in ipairs({ { 640, 360 }, { 844, 390 }, { 390, 844 }, { 1180, 820 }, { 1280, 720 } }) do
        SIM.view(size[1], size[2])
        SIM.run(0.3)
        local title, status, list = SIM.named(panel, "Title"), SIM.named(panel, "Status"), SIM.named(panel, "List")
        local label = faces.Label
        SIM.check(("%d x %d: title and button side by side, no text cut off"):format(size[1], size[2]),
            title.AbsolutePosition.X + title.TextBounds.X <= faces.AbsolutePosition.X and label.TextBounds.X <= label.AbsoluteSize.X
                and faces.AbsolutePosition.X + faces.AbsoluteSize.X <= panel.AbsolutePosition.X + panel.AbsoluteSize.X)
        SIM.check("the lines below keep off it, the bees have room",
            status.AbsolutePosition.Y >= faces.AbsolutePosition.Y + faces.AbsoluteSize.Y and status.AbsolutePosition.Y + status.AbsoluteSize.Y <= panel.SaveAs.AbsolutePosition.Y
                and list.AbsoluteSize.Y >= 100)
    end

    panel.SaveAs.Input.Text = "My Test"
    tap(SIM.named(panel, "Save"))
    SIM.check("saved by name", table.find(HivePlans.names(), "My Test") ~= nil)
    tap(SIM.named(panel, "Build"))
    SIM.check("build", config.get("hive.autobuild") == true and SIM.named(panel, "Build").Label.Text == "Stop Building")
    SIM.check("nothing is rolled while editing", (world.rolls or 0) == 0)

    -- the character dies: the game takes the camera back, the editor keeps it
    camera.CameraType = Enum.CameraType.Custom
    SIM.run(0.2)
    SIM.check("the camera stays", camera.CameraType == Enum.CameraType.Scriptable)

    tap(SIM.named(panel, "Done"))
    SIM.run(3)
    SIM.check("no cell stays, every bee is back", camera:FindFirstChild("HivePlanCells") == nil and allDrawn())
    SIM.check("the flying ones too, as they were", first.LocalTransparencyModifier == 0 and first.FaceTexture.LocalTransparencyModifier == 0 and first.Trail.LocalTransparencyModifier == 0 and spark.LocalTransparencyModifier == 0.25
        and first.FireAttachment.Fire.LocalTransparencyModifier == 0)
    SIM.check("done: window, camera and farming are back", window.Visible and camera.CameraType == Enum.CameraType.Custom and not Editor.isOpen() and not World.held())
    SIM.run(6)
    SIM.check("not held any more", Runner.current() ~= nil and Runner.current().Name ~= "Hive Editor")

    -- saved hives
    config.set("hive.autobuild", false)
    HivePlans.set({ ["1,1"] = "RadBee" })
    local name, same = HivePlans.loaded()
    SIM.check("it says the plan changed", name == "My Test" and same == false)
    config.set("hive.autobuild", true)
    SIM.check("loaded, and nothing is built by itself", HivePlans.load("My Test") and HivePlans.current()["3,4"] == "HastyBee" and config.get("hive.autobuild") == false)
    SIM.check("no name, no save", HivePlans.saveAs("  ") == false and HivePlans.saveAs("Blue - Starter") == false)
    SIM.check("deleted, the plan stays", HivePlans.delete("My Test") and #HivePlans.names() == 0 and HivePlans.current()["3,4"] == "HastyBee")

    -- the preview in the world
    config.set("hive.ghost", true)
    SIM.run(3)
    local preview = SIM.named(gethui(), "AtlasXHivePlan")
    SIM.check("the preview hangs on the hive", preview ~= nil and preview.Adornee ~= nil and preview.Adornee.CanCollide == false)
    SIM.check("it shows what is missing and nothing else", standing("3,4") ~= nil and standing("2,2") == nil)
    SIM.check("its edges lie before the cells", preview.Adornee.Position.Z < standing("3,4").Cell.Position.Z - 2.37 / 2)
    SIM.check("the old bee is gone there as well", standing("1,1") ~= nil and drawn(ownCells["C1,1"]) == 0)
    SIM.check("the others keep their faces there", drawn(ownCells["C2,1"]) == 6)
    local function layers()
        local count = 0
        for _, child in ipairs(camera:GetChildren()) do
            count += child.Name == "HivePlanCells" and 1 or 0
        end
        return count
    end
    Editor.open(window)
    SIM.run(0.3)
    SIM.check("the editor opened over it: both for a moment", layers() == 2 and drawn(ownCells["C1,1"]) == 0)
    SIM.check("it hides the old faces again, as it was left", drawn(ownCells["C2,1"]) == 2)
    SIM.run(3)
    SIM.check("the preview leaves, the old bee does not come back for that", layers() == 1 and drawn(ownCells["C1,1"]) == 0)
    Editor.close()
    SIM.run(3)
    SIM.check("the preview again", layers() == 1 and drawn(ownCells["C1,1"]) == 0)
    config.set("hive.ghost", false)
    SIM.run(1)
    SIM.check("and goes away, every bee is back", SIM.named(gethui(), "AtlasXHivePlan") == nil and layers() == 0 and allDrawn())

    -- a server where no hive holds a bee yet, nothing to copy: drawn flat, with the same plate and sign
    local HiveOverlay = SIM.require("UI/HiveOverlay")
    local paper = world.mk("ScreenGui", { Name = "Paper" }, gethui())
    local flat = HiveOverlay.new(world.mk("Frame", { Size = UDim2.fromOffset(300, 600) }, paper), wall, { CellHeight = 40 })
    flat:Update(HivePlans.view())
    local flatCell = flat.Cells["3,4"]
    SIM.check("without one to copy it is drawn flat", flatCell.Ghost.Visible and flatCell.Ghost.Image == hasty.Symbol and flatCell.Ghost.ImageColor3 == hasty.Tint
        and flatCell.Button.BackgroundColor3 == hasty.Plate)
    paper:Destroy()

    -- unloaded with the preview on and the editor open
    config.set("hive.ghost", true)
    SIM.run(3)
    Editor.open(window)
    SIM.run(0.5)
    SIM.check("covered", layers() == 2 and drawn(ownCells["C1,1"]) == 0 and not onScreen(first))
    local again = SIM.named(SIM.named(gethui(), "AtlasXHiveEditor"), "Faces")
    tap(again)
    SIM.check("the old faces are back at a press", again.Label.Text == "Hide Old Faces" and drawn(ownCells["C2,1"]) == 6 and drawn(ownCells["C1,1"]) == 0)
    tap(again)
    SIM.check("and gone at the next", drawn(ownCells["C2,1"]) == 2)
    getgenv().AtlasX.Unload()
    SIM.run(1)
    SIM.check("unloading gives the camera back", camera.CameraType == Enum.CameraType.Custom and SIM.named(gethui(), "AtlasXHiveEditor") == nil)
    SIM.check("and the hive with its bees", layers() == 0 and allDrawn() and onScreen(first))
end

-- the game's code takes rights from the calling thread: they are given back, so the tabs go on drawing
function SCENES.rights()
    local GameModules = SIM.require("Game/GameModules")
    local TaskManager = SIM.require("Core/TaskManager")
    local after, passes, start = nil, 0, nil
    task.spawn(function()
        GameModules.call({
            Get = function()
                setthreadidentity(2)
                return {}
            end,
        }, "Get")
        after = getthreadidentity()
    end)
    TaskManager:Loop("rights", 0.5, function()
        passes += 1
        if passes == 2 then
            start = getthreadidentity()
        end
        setthreadidentity(2)
    end)
    SIM.run(3)
    TaskManager:Cancel("rights")
    SIM.check("rights back after a call into the game", after == 8)
    SIM.check("each pass of a loop starts with them", start == 8)
end

-- the same through the controls of the tab
function SCENES.routeui()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local config = SIM.settings("ui.animations=false")
    local window = SIM.window()
    local tab = window.TabsByName.Progression
    SIM.layoutEvery = 1
    tab:Select()
    SIM.run(4)
    local function press(button) -- scrolled into view first
        for _ = 1, 2 do
            local parent = button.Parent
            while parent do
                if parent:IsA("ScrollingFrame") then
                    local down = button.AbsolutePosition.Y - parent.AbsolutePosition.Y - parent.AbsoluteSize.Y / 2
                    parent.CanvasPosition = Vector2.new(0, math.max(0, parent.CanvasPosition.Y + down))
                    SIM.run(0.1)
                end
                parent = parent.Parent
            end
        end
        SIM.press(button)
        SIM.run(0.5)
    end
    local function find(root, name, text)
        for _, child in ipairs(root:GetDescendants()) do
            if child.Name == name then
                for _, label in ipairs(child:GetDescendants()) do
                    if label.Name == "Label" and label.Text == text then
                        return child
                    end
                end
            end
        end
        return nil
    end
    local function openStep()
        return config.get("progression.openstep")
    end
    local function top() -- the mini window on top: its title and itself
        local panel = window.OverlayPanel
        return panel and panel:FindFirstChild("Title") and panel.Title.Text or "", panel
    end
    local function names(root) -- what can be set in it
        local list = {}
        for _, entry in ipairs(window.Controls) do
            if entry.Frame:IsDescendantOf(root) and entry.Frame.Visible then
                table.insert(list, entry.Text)
            end
        end
        return table.concat(list, ", ")
    end

    press(find(tab.Frame, "Choice_Blue", "Blue"))
    SIM.check("Blue writes the route", config.get("progression.preset") == "Blue - Tide Popper" and #AP.route() == 10)
    press(find(tab.Frame, "Choice_Any", "Any"))
    SIM.check("Any is the built-in route", #config.get("progression.route") == 0)

    press(find(tab.Frame, "Feature", "Your Route"))
    local title, route = top()
    SIM.check("the route is in a mini window", title == "Your Route" and find(route, "Row", "Redeem 20 codes") ~= nil)
    press(find(route, "Press", "Undo"))
    SIM.check("undo brings route and colour back", config.get("progression.preset") == "Blue - Tide Popper" and #AP.route() == 10)

    press(find(route, "Row", "Buy 20 items: Backpack, Magnet ..."))
    local name, step = top()
    SIM.print(name .. ": " .. names(step))
    SIM.check("a step opens over it", name == "Items To Buy" and openStep() == 7 and SIM.find(step, function(object)
        return object:IsA("TextLabel") and object.Text == "Step 7 of 10"
    end) ~= nil)
    SIM.check("only what fits an item step", names(step):find("choose items", 1, true) ~= nil and not names(step):find("codes", 1, true) and not names(step):find("cell", 1, true))
    press(find(step, "Row", "Vacuum"))
    press(find(step, "Press", "Up"))
    SIM.check("Vacuum moved up", AP.route()[7].Data[2] == "Vacuum")
    press(find(step, "Press", "Earlier"))
    SIM.check("the step moved up and stays open", AP.route()[6].Type == "Purchase" and openStep() == 6 and top() == "Items To Buy")
    if SNAP then SIM.snap("step-items") end
    press(SIM.named(step, "Close"))
    SIM.check("its cross: back to the route", openStep() == 0 and top() == "Your Route")

    press(find(route, "Row", "Hive from 15 bees: Blue - Starter"))
    name, step = top()
    SIM.check("a hive step shows its hive", name == "Hive To Build" and step:FindFirstChild("Cell_1,1", true) ~= nil)
    if SNAP then SIM.snap("step-hive") end
    press(step:FindFirstChild("Cell_1,1", true))
    SIM.run(1)
    local _, picker = top()
    local choice = nil
    for _, gui in ipairs(picker:GetDescendants()) do
        if gui.Name == "Choice" and gui:IsA("TextButton") and gui.Label.Text == "Rage" then
            choice = gui
        end
    end
    SIM.check("the bee picker opens over that", choice ~= nil and #window.Layers == 3)
    press(choice)
    local data = AP.route()[openStep()]
    SIM.check("the cell is this step's own", top() == "Hive To Build" and data.Cells ~= nil and data.Cells["1,1"] == "RageBee")
    press(find(step, "Press", "Delete Step"))
    SIM.check("removed, and back", openStep() == 0 and #AP.route() == 9 and top() == "Your Route")

    press(find(route, "Press", "Start Empty"))
    SIM.check("an empty route", #AP.route() == 1 and AP.route()[1].Type == "Bees")
    local add = find(route, "Dropdown", "Add A Step")
    for index, kind in ipairs({ "Items To Buy", "Hive To Build", "Fields To Farm", "Bees To Reach", "Codes To Redeem" }) do
        press(add:FindFirstChildWhichIsA("TextButton", true))
        for _, child in ipairs(add:GetDescendants()) do
            if child.Name == "Option" and child.Text == kind then
                press(child)
                break
            end
        end
        name, step = top()
        SIM.print(name .. ": " .. names(step))
        SIM.check("a new step opens at once: " .. kind, name == kind and #AP.route() == index + 1 and openStep() == index + 1)
        press(SIM.named(step, "Close"))
    end
    -- a step whose kind has nothing to set (an old or a foreign route)
    AP.importRoute('[{"Type":"Bees","Data":20},{"Type":"Present","Data":["Snow Bear"]}]')
    SIM.run(1)
    press(find(route, "Row", "Beesmas presents (not run)"))
    SIM.check("a kind without settings opens as well", top() == "Present" and openStep() == 2)
    window:SetMinimized(true)
    SIM.run(1)
    window:SetMinimized(false)
    SIM.run(1)
    SIM.check("collapsing the window closes them all", #window.Layers == 0 and openStep() == 0)
end

-- View Progress: done green with a tick, the current one white, the next few grey
function SCENES.progress()
    local AP = SIM.require("Features/Progression/AutoProgression")
    local Theme = SIM.require("UI/Theme")
    local config = SIM.settings("ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.nobasic=false;progression.giftedbasic=false;progression.skipworse=false;progression.cheapest=false")
    table.clear(world.badges)
    world.stats.Accessories = { "Pouch", "Jar" }
    SIM.invoke.ItemPackageEvent = function(action, package)
        if action == "Purchase" and package.Category == "Accessory" then
            table.insert(world.stats.Accessories, package.Type)
        end
        return true
    end
    config.set("progression.route", {
        { Type = "Purchase", Data = { "Jar", "Backpack", "Basic Boots", "Propeller Hat", "Beekeeper's Mask", "Pulsar", "Honey Dipper",
            "Scissors", "Super-Scooper", "Electro-Magnet", "Vacuum", "Rake", "Silver Soakers", "Basic Sprinkler" } },
        { Type = "Bees", Data = 50 },
        { Type = "Hive", Data = "Blue - Starter", Bees = 1 },
        { Type = "Hive", Data = "Blue - Mid Game", Bees = 49 },
    })
    local tab = SIM.window().TabsByName.Progression
    SIM.layoutEvery = 1
    tab:Select()
    SIM.run(4)
    local function open()
        for _, item in ipairs(tab.Frame:GetDescendants()) do
            if item.Name == "Label" and item.Text == "View Progress" then
                SIM.press(item.Parent)
                SIM.run(0.5)
            end
        end
    end
    local function read()
        local panel = SIM.window().Main:FindFirstChild("Checklist", true)
        local rows = {}
        for _, row in ipairs(panel and panel.List:GetChildren() or {}) do
            if row.Name == "Task" then
                table.insert(rows, row)
            end
        end
        table.sort(rows, function(a, b)
            return a.Position.Y.Offset < b.Position.Y.Offset
        end)
        local list = {}
        for index, row in ipairs(rows) do
            local color = row.Label.TextColor3
            list[index] = {
                text = row.Label.Text,
                note = row.Note.Text,
                tick = row.Tick.Text ~= "",
                color = color == Theme.Colors.Good and "green" or color == Theme.Colors.Text and "white" or color == Theme.Colors.Disabled and "grey" or "other",
            }
            SIM.print(("%-5s %s %s | %s"):format(list[index].color, list[index].tick and "v" or " ", row.Label.Text, row.Note.Text))
        end
        return list, panel
    end
    local function at(list, text)
        for index, row in ipairs(list) do
            if row.text == text then
                return index, row
            end
        end
    end
    open()
    local list, panel = read()
    SIM.check("it opens while the switch is off", panel ~= nil and panel.Status.Text:find("off") ~= nil)
    SIM.check("what is owned is green with a tick", list[1].text == "Jar" and list[1].color == "green" and list[1].tick)
    local first = at(list, "Backpack")
    SIM.check("the first one open is white", list[first].color == "white" and not list[first].tick and list[first - 1].color == "green")
    SIM.check("the next is grey, with its price", list[first + 1].color == "grey" and list[first + 1].note:find("honey") ~= nil)
    SIM.check("only the next few", at(list, "and 3 more after that") ~= nil and at(list, "Basic Sprinkler") == nil)
    SIM.check("bees and hives beside it", at(list, "At the same time") ~= nil and at(list, "Grow to 50 bees") ~= nil and at(list, "Hive: Blue - Mid Game") ~= nil)

    SIM.settings("progression.enabled=true")
    SIM.run(40)
    list, panel = read()
    SIM.print(panel.Counter.Text .. " / " .. panel.Status.Text)
    local jar, backpack, boots, mask = at(list, "Jar"), at(list, "Backpack"), at(list, "Basic Boots"), at(list, "Beekeeper's Mask")
    SIM.check("bought ones moved up, in order, while it was open", jar < backpack and backpack < boots and boots < mask and list[boots].color == "green")
    SIM.check("it says when", list[boots].note:find("ago") ~= nil or list[boots].note == "just now")
    SIM.check("what it saves for is white, and only that", list[mask].color == "white" and #AP.bought() == 3)
    local whites = 0
    for _, row in ipairs(list) do
        whites += row.color == "white" and 1 or 0
    end
    SIM.check("one white line", whites == 1)
    SIM.check("the line on top says it too", panel.Status.Text:find("Saving for Beekeeper's Mask", 1, true) ~= nil)
    if PICTURE then
        SIM.snap("progress")
    end
    local count = #AP.bought()
    AP.resetProgress()
    SIM.check("Try Skipped Items Again keeps the list", #AP.bought() == count)
    SIM.press(panel.Close)
    SIM.run(4)
    SIM.check("closed", SIM.window().Main:FindFirstChild("Checklist", true) == nil)
end

-- Anti Honeystorm and Remove Honey Tokens: a stand-in for the game's CollectiblesAnimator
function SCENES.honeystorm()
    local HONEY, OTHER = "rbxassetid://1472135114", "rbxassetid://1629649299"
    local parts, nextId, collected = {}, 0, 0
    local module = {}
    module.Spawn = function(data)
        parts[data.ID] = SIM.require("Core/Services") and world.mk("Part", { Name = "C", Position = data.Pos, Size = Vector3.new(3, 3, 0.4),
            Anchored = true, CanCollide = false }, workspace.Collectibles)
        world.mk("Decal", { Name = "FrontDecal", Texture = data.Icon }, parts[data.ID])
    end
    module.Destroy = function(id)
        if parts[id] then
            parts[id]:Destroy()
            parts[id] = nil
        end
    end
    module.AnimateCollect = function(data)
        collected += parts[data.ID] and 1 or 0
        module.Destroy(data.ID)
    end
    local spawn = module.Spawn
    world.module("CollectiblesAnimator", module)
    world.noTokens = true
    local names = {}
    for name in pairs(world.fields) do
        table.insert(names, name)
    end
    table.sort(names)
    local function drop(field, icon)
        local at = world.fields[field]
        nextId += 1
        module.Spawn({ ID = nextId, Icon = icon, Dur = 20, SpawnTime = NOW,
            Pos = Vector3.new(at[1] + (math.random() - 0.5) * at[4], at[2] + 3, at[3] + (math.random() - 0.5) * at[5]) })
        return nextId
    end
    local function drawn(icon) -- not made invisible either
        local count = 0
        for _, part in ipairs(workspace.Collectibles:GetChildren()) do
            local decal = part:FindFirstChild("FrontDecal")
            count += decal and decal.Texture == icon and part.LocalTransparencyModifier < 1 and 1 or 0
        end
        return count
    end
    local lighting = SIM.service("Lighting")
    lighting.FogEnd, lighting.FogStart = 2200, 110

    SIM.settings("antilag.honeystorm=true")
    SIM.run(1)
    SIM.check("no fog", lighting.FogEnd == math.huge)
    for _ = 1, 30 do -- a sprout: much honey in one field
        drop("Sunflower Field", HONEY)
        SIM.run(0.1)
    end
    SIM.check("a sprout is no storm", drawn(HONEY) == 30 and SIM.logged("Honeystorm:") == nil)
    lighting.FogEnd = 300 -- the storm's fog
    SIM.check("the storm's fog neither", lighting.FogEnd == math.huge)
    for index = 1, 400 do
        drop(names[index % #names + 1], HONEY)
        if index % 10 == 0 then
            SIM.run(0.1)
        end
    end
    local other = drop("Sunflower Field", OTHER)
    SIM.run(1)
    SIM.check(("%d honey tokens left in the storm"):format(drawn(HONEY)), drawn(HONEY) == 0)
    SIM.check("other tokens stay", drawn(OTHER) == 1 and parts[other] ~= nil)
    SIM.check("it says so, with the fog", SIM.logged("fog from 300 studs") ~= nil)
    module.AnimateCollect({ ID = 200 })
    SIM.check("a token that was not drawn can be collected", collected == 0)
    SIM.run(20)
    SIM.check("over after a while", SIM.logged("Honeystorm: over") ~= nil)
    drop("Sunflower Field", HONEY)
    SIM.check("honey is drawn again", drawn(HONEY) == 1)
    lighting.FogEnd = 2600

    SIM.settings("antilag.removehoney=true")
    SIM.run(1)
    drop("Clover Field", HONEY)
    SIM.check("never drawn with the other switch", drawn(HONEY) == 0)
    SIM.settings("antilag.removehoney=false;antilag.honeystorm=false")
    drop("Clover Field", HONEY)
    SIM.check("off: honey, fog and the game's own code are back", drawn(HONEY) == 1 and lighting.FogEnd == 2600 and module.Spawn == spawn)
end

SIM.boot()
SIM.run(3)
SIM.settings("autofarm.enabled=true;autofarm.field1=Sunflower Field")
-- quests are taken and turned in by talking, like a player does: fly there, click, skip the text
function SCENES.chat()
    world.noMonsters = true
    world.chatLines = 11
    local pool = { "Repeat Quest", "Brown Bear 2", "Start" }
    world.giver = { ["Brown Bear"] = { "Dialogue", nil, "Ongoing", pool }, ["Black Bear"] = { "Single Quest", "Black Bear: Test", "Finish" } }
    world.pools = { ["Brown Bear 2"] = "Unqualified" }
    local config = SIM.settings("autoquest.enabled=true;vars.movement=Walk")
    config.set("autoquest.npcs", { ["Brown Bear"] = true, ["Black Bear"] = true })
    local slowest, open = 0, nil
    local function watch(seconds)
        for _ = 1, seconds * 10 do
            play(0.1)
            open = world.chat and (open or 0) + 0.1 or nil
            slowest = math.max(slowest, open or 0)
        end
    end
    watch(50)
    SIM.print("chats", world.chats["Brown Bear"], world.chats["Black Bear"], "clicks", world.chatClicks, "longest", slowest)
    SIM.check("flies there, also with Walk chosen", SIM.logged("[Tween OK] reached Brown Bear") ~= nil or SIM.logged("[Tween OK] reached Black Bear") ~= nil)
    SIM.check("the first chat, once", world.chats["Brown Bear"] == 1 and world.giver["Brown Bear"] == pool)
    SIM.check("a quest is turned in", world.chats["Black Bear"] == 1 and world.giver["Black Bear"][3] == "Done")
    SIM.check("no trip while the giver has nothing", pool[3] == "Start")
    SIM.check("11 lines are skipped fast", slowest > 0 and slowest < 2.5)
    world.pools = nil
    watch(40)
    SIM.check("then its quest, once", world.chats["Brown Bear"] == 2 and pool[3] == "Active")
    for _, name in ipairs({ "GiveQuest", "CompleteQuest", "GiveQuestFromPool", "CompleteQuestFromPool" }) do
        SIM.check("no remote: " .. name, SIM.sent[name] == nil)
    end
    SIM.check("back to farming", SIM.require("Features/Runner").current().Name == "Autofarm")
    -- a chat that never opens: a few tries, longer and longer apart, and the farm goes on
    world.openChat = function() end
    pool[3] = "Finish"
    play(100)
    local tries = 0
    for _, entry in ipairs(SIM.require("Core/Logger").recent(200)) do
        tries += tostring(entry.Text or entry.Message or entry):find("the chat did not open", 1, true) and 1 or 0
    end
    SIM.check("a chat that does not open is not hammered", tries >= 1 and tries <= 2)
end

-- a task for mobs: only while one is up
function SCENES.mobtask()
    world.noMonsters = true
    world.quests.Hunt = {
        Name = "Hunt",
        NPC = "Black Bear",
        Tasks = { { Type = "Defeat Monsters", MonsterType = "Rhino Beetle", Amount = 9 }, { Type = "Collect Pollen", Zone = "Sunflower Field", Amount = 1000 } },
    }
    world.progress.Hunt = { 0, 0 }
    world.stats.Quests.Active = { { Name = "Hunt" } }
    SIM.settings("autoquest.farm=true;autoquest.mobs=true;autoquest.pollen=true").set("autoquest.npcs", { ["Black Bear"] = true })
    local QF = SIM.require("Features/Quests/QuestFarming")
    play(3)
    local plan = QF.pick()
    SIM.check("a mob is up: its field", plan ~= nil and plan.label:find("Rhino", 1, true) ~= nil)
    for _, spawner in pairs(world.spawners) do
        spawner.readyAt = os.clock() + 500
    end
    play(4)
    plan = QF.pick()
    SIM.check("none is up: the next task", plan ~= nil and plan.field == "Sunflower Field")
end

-- a task for a kind of token without a field (seen 2026-12-24: "Nothing to farm" with a Riley Bee quest open)
function SCENES.tokentask()
    world.noMonsters = true
    local QF = SIM.require("Features/Quests/QuestFarming")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local Tokens = SIM.require("Game/Tokens")
    local function quest(npc, tasks)
        world.quests.Riley = { Name = "Riley Bee: Booster", NPC = npc, Tasks = tasks }
        world.progress.Riley = { 0, 0, 0 }
        world.stats.Quests.Active = { { Name = "Riley" } }
        play(8)
        SIM.print((QF.status():gsub("\n", " / ")))
        return QF.status()
    end
    local config = SIM.settings("autoquest.farm=true;autofarm.enabled=true;autofarm.field1=Dandelion Field;progression.enabled=false")
    config.set("autoquest.npcs", { ["Riley Bee"] = true })
    local prioritised = nil
    local setPriority = Tokens.setPriority
    Tokens.setPriority = function(ids)
        prioritised = ids
        return setPriority(ids)
    end
    local text = quest("Riley Bee", { { Type = "Collect Tokens", Tag = "Haste", Amount = 100 } })
    SIM.check("a bee token: picked up first, no other field", text:find("Haste", 1, true) and not text:find("Nothing", 1, true)
        and FarmState.questTokens.Haste and FarmState.override() == nil and type(prioritised) == "table" and next(prioritised) ~= nil)
    text = quest("Riley Bee", { { Type = "Collect Tokens", Tag = "Haste", Amount = 100 }, { Type = "Collect Pollen", Zone = "Sunflower Field", Amount = 1000 } })
    SIM.check("next to a field task: both", FarmState.override() == "Sunflower Field" and FarmState.questTokens.Haste == true)
    text = quest("Riley Bee", { { Type = "Collect Tokens", Tag = "SunflowerSeed", Amount = 100 } })
    SIM.check("a fruit: the field that drops it", FarmState.override() == "Sunflower Field" and FarmState.questTokens["Sunflower Seed"] == true)
    text = quest("Riley Bee", { { Type = "Collect Tokens", Tag = "Stick Nymph", Amount = 9 }, { Type = "Defeat Monsters", MonsterType = "Giant Ant", Amount = 9 } })
    SIM.check("what it cannot do is named, and why", text:find("Stick Nymph", 1, true) and text:find("not something", 1, true)
        and text:find("Ants is off", 1, true) and FarmState.override() == nil and next(FarmState.questTokens) == nil)
    quest("Riley Bee", { { Type = "Collect Tokens", Tag = "Red Ability", Amount = 100 }, { Type = "Collect Tokens", Tag = "Bomb", Amount = 100 } })
    SIM.check("the names Riley and Bucko Bee use", FarmState.questTokens["All Ability Tokens"] == true and FarmState.questTokens["Buzz Bomb"] == true)
    text = quest("Riley Bee", { { Type = "Collect Items", Item = "Strawberry", Source = "Planter", Amount = 25 } })
    SIM.check("a fruit out of planters: no field", text:find("only from a planter", 1, true) ~= nil and FarmState.override() == nil)
    -- a quest whose tasks are a function stood before it (seen live: the Sticker-Seeker's stopped all quest farming)
    world.quests.Seeker = { Name = "Sticker-Seeker", NPC = "Sticker-Seeker", Tasks = function(stats)
        return { { Type = stats and "Collect Pollen", Zone = "Clover Field", Amount = 100000 } }
    end }
    world.quests.Riley.Tasks = { { Type = "Collect Pollen", Zone = "Mushroom Field", Amount = 1000 } }
    world.stats.Quests.Active = { { Name = "Seeker" }, { Name = "Riley" } }
    play(8)
    SIM.check("tasks that are a function do not stop it", FarmState.override() == "Mushroom Field")
    local seeker = SIM.require("Game/QuestData").active()[1]
    SIM.check("...and are read", seeker.Name == "Sticker-Seeker" and seeker.Tasks[1].Zone == "Clover Field")
    config.set("autoquest.tokens", false)
    text = quest("Riley Bee", { { Type = "Collect Tokens", Tag = "Haste", Amount = 100 } })
    SIM.check("switched off: it says so", text:find("Tokens is off", 1, true) ~= nil and next(FarmState.questTokens) == nil)
    config.set("autoquest.tokens", true)
    text = quest("Bucko Bee", { { Type = "Collect Pollen", Zone = "Sunflower Field", Amount = 1000 } })
    SIM.check("givers that are not ticked are counted", text:find("1 from quest givers you have not ticked", 1, true) ~= nil)
    quest("Riley Bee", { { Type = "Collect Pollen", Color = "White", Amount = 1000 }, { Type = "Collect Pollen", Zone = "Sunflower Field", Amount = 1000 } })
    SIM.check("a colour comes after a task that names its field", FarmState.override() == "Sunflower Field")
    config.set("autoquest.ants", true)
    quest("Riley Bee", { { Type = "Defeat Monsters", MonsterType = "Ant", Amount = 9 } })
    SIM.check("ants: the Ant Challenge", QF.wants("ants"))
    quest("Riley Bee", { { Type = "Defeat Monsters", MonsterType = "Mantis", Amount = 1 } })
    SIM.check("a Mantis is no ant", not QF.wants("ants"))
end

-- a story quest left with items to use and to donate (seen live 2026-12-24: "The Sky Over The Stump" waited for 3 Cloud Vials),
-- and the bars under Quests
function SCENES.questitems()
    world.noMonsters = true
    local QF = SIM.require("Features/Quests/QuestFarming")
    local FarmState = SIM.require("Features/Farming/FarmState")
    local eggs = world.stats.Eggs
    eggs.CloudVial, eggs.Glue = 7, 25
    local usedVials, counts, donated, shrineCounts = 0, true, {}, true
    local command = SIM.invoke.PlayerActivesCommand
    SIM.invoke.PlayerActivesCommand = function(a)
        if a.Name == "Cloud Vial" then
            usedVials += 1
            eggs.CloudVial -= 1
            if counts then
                local entry = world.progress.Sky[2]
                entry[2] += 1
                entry[1] = entry[2] / 3
            end
            return
        end
        return command(a)
    end
    SIM.invoke.WindShrineDonation = function(item, amount)
        table.insert(donated, item .. "x" .. amount)
        eggs[item] -= amount
        if shrineCounts then
            world.progress.Sky[3] = { 1, 10, 10 }
        end
        return { "thanks" }
    end
    world.quests.Sky = {
        Name = "The Sky Over The Stump",
        NPC = "Spirit Bear",
        Tasks = {
            { Type = "Collect Pollen", Zone = "Dandelion Field", Amount = 313750000, Description = "Collect 313,750,000 Pollen from the Dandelion Field." },
            { Type = "Use Items", Item = "CloudVial", Amount = 3, Description = "Use 3 Cloud Vials." },
            { Type = "Donate To Wind Shrine", Item = "Glue", Amount = 10, Description = "Donate 10 Glues to the Wind Shrine" },
            { Type = "Use Items", Item = "Pineapple", Amount = 1000, Description = "Feed 1,000 Pineapples to your Bees." },
        },
    }
    world.quests.Other = { Name = "Other", NPC = "Bee Bear 6", Tasks = { { Type = "Collect Pollen", Zone = "Rose Field", Amount = 5 } } }
    world.progress.Sky = { { 1, 9e8, 313750000 }, { 0, 0, 3 }, { 0, 0, 10 }, { 0.5, 500, 1000 } }
    world.stats.Quests.Active = { { Name = "Sky" }, { Name = "Other" } }
    local config = SIM.settings("ui.animations=false;autoquest.farm=true;autofarm.enabled=true;autofarm.field1=Dandelion Field;progression.enabled=false;toys.windshrineitem=Snowflake;toys.windshrineinterval=5;autoquest.windshrine=false")
    config.set("autoquest.npcs", { ["Spirit Bear"] = true })
    local tab = SIM.window().TabsByName.Quests
    tab:Select()
    play(15)
    SIM.check("nothing is used up unless switched on", usedVials == 0 and #donated == 0 and QF.status():find("Use Items is off", 1, true) ~= nil)
    local function shown()
        local list = {}
        for _, section in ipairs(tab.Sections) do
            if section.Name == "Quest Progress" then
                for _, item in ipairs(section.Frame:GetDescendants()) do
                    if item:IsA("TextLabel") and item.Text ~= "" and item.Visible then
                        table.insert(list, item.Text)
                    elseif item.Name == "Indicator" then
                        table.insert(list, ("[%.2f]"):format(item.Size.X.Scale))
                    end
                end
            end
        end
        return table.concat(list, " | ")
    end
    local text = shown()
    SIM.print(text)
    SIM.check("the bars: title, open tasks with counts, the done one", text:find("The Sky Over The Stump | 1 of 4 done", 1, true) ~= nil
        and text:find("Use Cloud Vials", 1, true) ~= nil and text:find("0 / 3", 1, true) ~= nil and text:find("[0.50]", 1, true) ~= nil
        and text:find("Dandelion Field pollen", 1, true) ~= nil and text:find("| Donate Glues |", 1, true) ~= nil and text:find("313.75M / 313.75M", 1, true) ~= nil)
    SIM.check("quests of others are only counted", text:find("1 more from quest givers", 1, true) ~= nil and not text:find("Rose", 1, true))
    config.set("autoquest.useitems", true)
    config.set("autoquest.windshrine", true)
    play(60)
    SIM.print("vials:", usedVials, "donated:", table.concat(donated, ","), "/", (QF.status():gsub("\n", " / ")))
    SIM.check("three vials, no more", usedVials == 3 and eggs.CloudVial == 4)
    SIM.check("the quest's own item goes to the shrine, once", #donated == 1 and donated[1] == "Gluex10")
    SIM.check("no bee is fed unless switched on", QF.status():find("Feed Bees is off", 1, true) ~= nil)
    text = shown()
    SIM.check("the bars moved", text:find("3 of 4 done", 1, true) ~= nil and text:find("3 / 3", 1, true) ~= nil)
    -- a use the game does not count is not repeated over and over
    counts = false
    world.progress.Sky[2] = { 0, 0, 3 }
    usedVials = 0
    play(60)
    SIM.check("a use that does not count: one try, then a wait", usedVials == 1 and SIM.logged("did not count") ~= nil)
    SIM.check("no field was forced", FarmState.override() == nil)
    shrineCounts = false
    world.progress.Sky[3] = { 0, 0, 10 }
    play(120)
    SIM.check("a donation that does not count is not repeated", #donated == 2 and SIM.logged("did not count the Glue") ~= nil)
    -- the shrine takes one donation an hour
    world.shrineAt = workspace:GetServerTimeNow() - 3500
    shrineCounts = true
    world.quests.Two = { Name = "Two", NPC = "Spirit Bear", Tasks = { { Type = "Donate To Wind Shrine", Item = "CloudVial", Amount = 2 } } }
    world.progress.Two = { { 0, 0, 2 } }
    world.stats.Quests.Active = { { Name = "Two" } }
    play(80)
    SIM.check("no trip while the shrine rests", #donated == 2)
    play(330)
    SIM.check("...and there once its hour is over", #donated >= 3 and donated[3] == "CloudVialx2")
    -- Goo Comes From: Gumdrops
    world.quests.Goo = { Name = "Goo", NPC = "Spirit Bear", Tasks = { { Type = "Collect Goo", Zone = "Dandelion Field", Amount = 1000 } } }
    world.stats.Quests.Active = { { Name = "Goo" } }
    eggs.Gumdrops = 50
    world.capacity.p.Value = 1e12 -- no trip to the hive in between
    play(30)
    world.used = {}
    config.set("autoquest.goomethod", "Gumdrops")
    play(30)
    SIM.print("gumdrops:", world.used.Gumdrops)
    SIM.check("Gumdrops are dropped for goo, one every few seconds", (world.used.Gumdrops or 0) >= 4 and world.used.Gumdrops <= 13)
end

-- the Gifted Basic roll: from 20B honey down to 10B (seen 2026-12-24: it spent all honey above 10M from 35 bees on)
function SCENES.giftedroll()
    local stats = world.stats
    local uses = 0
    local construct = SIM.invoke.ConstructHiveCellFromEgg
    SIM.invoke.ConstructHiveCellFromEgg = function(x, y, egg)
        uses += 1
        if ((world.rolls or 0) + 1) % 8 == 0 then
            world.rolls += 1 -- a Royal Jelly never gives a Basic Bee
        end
        return construct(x, y, egg)
    end
    SIM.invoke.ItemPackageEvent = function(action, package)
        local price = action == "Purchase" and world.prices[package.Category] and world.prices[package.Category][package.Type]
        if type(price) == "number" and world.honey.p.Value >= price then
            world.honey.p.Value -= price
            if package.Category == "Eggs" then
                stats.Eggs[package.Type] = (stats.Eggs[package.Type] or 0) + 1
            else
                table.insert(stats.Accessories, package.Type)
            end
        end
        return true
    end
    world.noMonsters = true
    world.prices.Eggs.Basic = 1e9 -- 10M in the game: ten tries instead of a thousand
    world.prices.Accessory["Propeller Hat"] = 1e15
    stats.Eggs.Basic, stats.Eggs.RoyalJelly = 0, 7
    local honey = world.honey.p
    local config = SIM.settings("autofarm.enabled=false;ui.animations=false;hive.rjbudget=0;progression.interval=5;progression.buildhive=false;progression.nobasic=false;progression.keephoney=0;progression.giftedbasicbees=20")
    config.set("progression.route", { { Type = "Purchase", Data = { "Propeller Hat" } } })
    honey.Value = 19.9e9
    config.set("progression.enabled", true)
    play(60)
    SIM.check("19.9B: nothing is rolled, nothing spent", uses == 0 and honey.Value == 19.9e9)
    honey.Value = 21.1e9
    play(90)
    SIM.print("uses:", uses, "honey:", honey.Value, "Royal Jelly:", stats.Eggs.RoyalJelly)
    SIM.check("21.1B: rolled down to 10B, not below", uses >= 15 and honey.Value >= 10e9 and honey.Value < 11.1e9)
    SIM.check("the owned Royal Jelly is still there", stats.Eggs.RoyalJelly == 7)
    uses = 0
    honey.Value = 13e9
    play(40)
    SIM.check("13B again: it saves up first", uses == 0 and honey.Value == 13e9)
    config.set("progression.keephoney", 30e9)
    honey.Value = 39e9
    play(40)
    SIM.check("Keep Honey 30B: not at 39B", uses == 0)
    honey.Value = 42e9
    play(90)
    SIM.check("...from 40B, down to 30B", uses >= 15 and honey.Value >= 30e9 and honey.Value < 31.1e9)
end

-- Runs from target to target without stopping on them. Tokens, flames and frame rate as on the owner's account on
-- 2026-12-24 (Rose Field, walk speed 70: it made 43 studs a second there and stood 18% of the time in stops of a tenth
-- of a second).
function SCENES.flow()
    local Runner, Player, Fields = SIM.require("Features/Runner"), SIM.require("Game/Player"), SIM.require("Game/Fields")
    local FIELD, SPEED, FPS = "Rose Field", 70, FPS or 25
    local TOP = SPEED * math.min(FPS / 15, 1) -- (a frame moves the world by 1/15 s at most)
    local field = world.fields[FIELD]
    world.noMonsters, world.noTokens = true, true
    world.capacity.p.Value = 1e12
    world.digRate = 1000
    local config = SIM.settings(("autofarm.field1=%s;autofarm.enabled=true;autofarm.farmtokens=true;autofarm.farmflames=true;autofarm.farmtriangulate=true;autofarm.farmcoconuts=true;autofarm.autosprinkler=false;combat.avoidmobs=false;vars.walkspeedenabled=true;vars.walkspeed=%d;autofarm.ignorehoneytokens=false"):format(FIELD, SPEED))
    SIM.runUntil(function()
        return Fields.contains(FIELD, Player.position()) and Runner.status() == "Farming " .. FIELD
    end, 60)
    SIM.run(2)
    local rates = { token = 3.4, flame = 1.2 }
    local due, spawned = { token = NOW, flame = NOW }, { token = 0, flame = 0 }
    local flames = {}
    local function spot()
        return field[1] + (math.random() - 0.5) * field[4] * 0.92, field[2] + 1.5, field[3] + (math.random() - 0.5) * field[5] * 0.92
    end
    -- A Vector Bee's triangle as the game draws it (7.2 a minute for the hive measured, 3 s each): its corners are
    -- the spot of the token, the bee, which flies 54 studs away in a straight line, and the character. Two wedges,
    -- made anew every frame.
    local triangle, nextTriangle, wedges, sizes = nil, NOW + 3, {}, {}
    local function draw()
        for _, wedge in ipairs(wedges) do
            wedge:Destroy()
        end
        table.clear(wedges)
        local me = Player.position()
        if not triangle and NOW >= nextTriangle and rates.token > 0 then
            local angle = math.random() * 2 * math.pi
            triangle = { foot = Vector3.new(me.X, field[2] + 2, me.Z), way = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 18, at = NOW }
            nextTriangle = NOW - math.log(1 - math.random()) * 5.3 + 3
        end
        if not triangle then
            return
        end
        local foot, bee = triangle.foot, triangle.foot + triangle.way * (NOW - triangle.at)
        local corner = Vector3.new(me.X, foot.Y, me.Z)
        if NOW - triangle.at >= 3 then
            table.insert(sizes, (bee - foot):Cross(corner - foot).Magnitude / 2)
            triangle = nil
            return
        end
        for _, ends in ipairs({ { foot, corner }, { bee, corner } }) do
            local length = (ends[2] - ends[1]).Magnitude
            table.insert(wedges, (world.mk("WedgePart", { Name = "Triangle", Size = Vector3.new(0.05, math.max(length / 2, 0.05), math.max(length, 0.05)), Position = (foot + bee + corner) / 3 * 0.5 + (ends[1] + ends[2]) / 4,
                Anchored = true, CanCollide = false }, workspace.Particles)))
        end
    end
    -- The petals of a bloom, as the game lets them fly (LocalFX.PluckedPetal): three at a time, up to their place in
    -- 0.3 s, straight down until 2 s; caught by whoever is within 4 studs from 0.5 s on; then they float for 0.5 s.
    local petals, bloom, nextPetals = {}, nil, math.huge
    local made, caught = 0, 0
    local function pluck()
        if NOW >= nextPetals then
            nextPetals = NOW + 4
            for _ = 1, 3 do
                local angle, away = math.random() * 2 * math.pi, 28 * math.sqrt(math.random())
                local x, y, z = bloom.X + math.cos(angle) * away, bloom.Y, bloom.Z + math.sin(angle) * away
                made += 1
                table.insert(petals, { at = NOW, goal = Vector3.new(x, y, z), part = world.mk("Part", { Name = "PetalPart", Size = Vector3.new(2, 0.3, 2), Position = bloom, Anchored = true, CanCollide = false }, workspace.Particles) })
            end
        end
        local me = Player.position()
        for index = #petals, 1, -1 do
            local petal = petals[index]
            local share = (NOW - petal.at) / 2
            local top = petal.goal + Vector3.new(0, 25, 0)
            if petal.caught then
                petal.part.Size = Vector3.new(4, 0.6, 4)
            elseif share < 0.15 then
                petal.part.Position = bloom:Lerp(top, 1 - (1 - share / 0.15) ^ 2)
            else
                petal.part.Position = top:Lerp(petal.goal - Vector3.new(0, 2, 0), math.min((share - 0.15) / 0.85, 1))
                if share > 0.25 and share < 1 and Vector3.new(me.X - petal.goal.X, 0, me.Z - petal.goal.Z).Magnitude < 4 then
                    petal.caught = NOW
                    caught += 1
                end
            end
            if petal.caught and NOW - petal.caught > 0.5 or not petal.caught and share >= 1 then
                petal.part:Destroy()
                table.remove(petals, index)
            end
        end
    end
    local function drop()
        draw()
        pluck()
        for kind, rate in pairs(rates) do
            while rate > 0 and NOW >= due[kind] do
                due[kind] += -math.log(1 - math.random()) / rate
                spawned[kind] += 1
                local x, y, z = spot()
                if kind == "token" then
                    local dice = math.random()
                    world.token(x, y, z, "rbxassetid://1629547638", dice < 0.65 and 4 or dice < 0.95 and 8 or 12)
                else
                    table.insert(flames, { NOW + 6, world.mk("Part", { Name = "Flm" .. spawned.flame, Size = Vector3.new(4, 4, 4), Position = Vector3.new(x, y, z), Anchored = true, CanCollide = false }, workspace.PlayerFlames) })
                end
            end
        end
        for index = #flames, 1, -1 do
            if NOW > flames[index][1] then
                flames[index][2]:Destroy()
                table.remove(flames, index)
            end
        end
    end
    local function outside()
        local at = Player.position()
        return math.max(math.abs(at.X - field[1]) - field[4] / 2, math.abs(at.Z - field[3]) - field[5] / 2, 0)
    end
    -- { studs a second, share of the time it stands, targets a minute, studs it got outside of the field }
    local function measure(seconds)
        local studs, still, far, before, got = 0, 0, 0, Player.position(), world.collected
        local stop = NOW + seconds
        while NOW < stop do
            drop()
            SIM.step(1 / FPS)
            local at = Player.position()
            local step = Vector3.new(at.X - before.X, 0, at.Z - before.Z).Magnitude
            studs += step
            still += step * FPS < 4 and 1 / FPS or 0
            far = math.max(far, outside())
            before = at
        end
        return studs / seconds, still / seconds, (world.collected - got) / seconds * 60, far
    end
    local speed, still, got, far = measure(90)
    SIM.print(("%.1f studs a second of %d, standing %.1f%% of the time, %.0f tokens a minute of %.0f, up to %.1f studs outside"):format(speed, SPEED, still * 100, got, rates.token * 60, far))
    SIM.check("it hardly ever stops", still < 0.02)
    SIM.check("it runs at 80% of its speed or more, turns and all", speed > TOP * 0.8)
    SIM.check("it picks up most tokens, with the flames to go to as well", got > rates.token * 60 * 0.6)
    local sum = 0
    for _, size in ipairs(sizes) do
        sum += size
    end
    SIM.check(("the triangles are not walked flat: %d, %.0f square studs"):format(#sizes, sum / math.max(#sizes, 1)), sum / math.max(#sizes, 1) > 250)
    SIM.check("it stays in the field", far < 6)
    SIM.check("no error, nothing stuck", not SIM.logged("[Error]") and not SIM.logged("could not be reached"))

    -- a bloom pops: its petals come before tokens, and only those that can still be reached
    bloom, nextPetals = Vector3.new(field[1] + 15, field[2] + 3, field[3] - 10), NOW
    speed, still, got = measure(60)
    nextPetals = math.huge
    measure(3)
    SIM.check(("petals: %d of %d caught, %.0f tokens a minute meanwhile"):format(caught, made, got), caught > made * 0.6 and got > rates.token * 60 * 0.45)

    -- only flames, then nothing at all: the pattern
    rates.token = 0
    speed, still = measure(20)
    SIM.check(("only flames: %.1f studs a second, standing %.1f%%"):format(speed, still * 100), speed > TOP * 0.75 and still < 0.03)
    rates.flame = 0
    measure(10)
    speed, still, _, far = measure(25)
    SIM.check(("only the pattern: %.1f studs a second, standing %.1f%%"):format(speed, still * 100), speed > TOP * 0.85 and still < 0.01 and far < 6)

    -- a coconut is about to land: it stands under it until it has
    local disk = world.mk("Part", { Name = "WarningDisk", Size = Vector3.new(30, 0.2, 30), Position = Vector3.new(field[1] + 10, field[2] + 0.5, field[3] + 10), Anchored = true, CanCollide = false }, workspace.Particles)
    measure(1.6)
    local at = Player.position()
    SIM.check("it goes under a coconut", Vector3.new(at.X - disk.Position.X, 0, at.Z - disk.Position.Z).Magnitude < 4)
    speed, still = measure(1)
    SIM.check("and waits there", still > 0.9)
    disk:Destroy()
    speed, still = measure(3)
    SIM.check("then it goes on", speed > TOP * 0.6)

    -- Stop Everything, and Autofarm off: it does not run on
    rates.token, rates.flame = 3.4, 1.2
    measure(4)
    for _, way in ipairs({ "Stop Everything", "Autofarm off" }) do
        at = Player.position()
        if way == "Stop Everything" then
            Runner.setPaused(true)
        else
            config.set("autofarm.enabled", false)
        end
        measure(1)
        local studs = (Player.position() - at).Magnitude
        speed, still = measure(2)
        SIM.check(("%s: it stops after %.1f studs"):format(way, studs), studs < 11 and still > 0.99) -- (0.1 s to notice, then it brakes)
        if way == "Stop Everything" then
            Runner.setPaused(false)
        else
            config.set("autofarm.enabled", true)
        end
        measure(3)
    end

    -- a pattern of one point is stood on when there is nothing to pick up
    rates.token, rates.flame = 0, 0
    config.set("autofarm.pattern", "Stationary")
    measure(16) -- (what still lies there goes first)
    speed, still = measure(5)
    at = Player.position()
    SIM.check(("Stationary: it stands in the middle (still %.0f%%, %.1f studs off)"):format(still * 100, Vector3.new(at.X - field[1], 0, at.Z - field[3]).Magnitude), still > 0.7 and Vector3.new(at.X - field[1], 0, at.Z - field[3]).Magnitude < 5)
    -- and a full bag takes it to the hive
    config.set("autofarm.pattern", "Snake")
    rates.token = 3.4
    measure(3)
    world.capacity.p.Value = 1000
    world.pollen.p.Value = 1000
    local limit = NOW + 25
    while NOW < limit and not (world.making or Runner.status() == "Converting honey") do
        measure(1)
    end
    SIM.check("a full bag: off to the hive", Runner.status() == "Converting honey" or world.making)
end

-- Auto Rejoin: a teleport ends the script, so it waits for the device's network first; after a lost connection it
-- goes on for as long as it takes, after a kick five times, and not at all when the account joined elsewhere
function SCENES.rejoin()
    local Codes, LOST = Enum.ConnectionError, "Lost connection to the game server, please reconnect"
    local Info = SIM.require("Configuration/Info")
    local config = SIM.settings("autofarm.enabled=false;misc.autorejoin=true")
    local function case(code, message)
        config.set("misc.autorejoin", false)
        SIM.run(1)
        table.clear(SIM.teleports)
        table.clear(QUEUED)
        SIM.errorCode, SIM.errorMessage = code, message
        config.set("misc.autorejoin", true)
    end
    SIM.run(3)
    SIM.offline = true
    SIM.disconnectServer(LOST, Codes.DisconnectConnectionLost)
    SIM.run(300, 1 / 5)
    SIM.check(("no network: it waits (%d teleports in 5 minutes)"):format(#SIM.teleports), #SIM.teleports == 0 and SIM.logged("No network") ~= nil)
    SIM.offline = false
    SIM.run(20, 1 / 5)
    SIM.check("the network is back: it joins", #SIM.teleports == 1 and SIM.teleports[1].place == game.PlaceId)
    local record = FILESYS["AtlasX/session-" .. game:GetService("Players").LocalPlayer.Name .. ".json"]
    SIM.check("the record says how far it got", record ~= nil and record:find("Joining again, try 1", 1, true) ~= nil and record:find("The network is back", 1, true) ~= nil)
    SIM.run(1200, 1 / 5)
    SIM.check(("a teleport that does not take is tried again and again (%d in 20 minutes)"):format(#SIM.teleports), #SIM.teleports >= 8 and #SIM.teleports <= 14)

    -- what runs on the other side: also when the first downloads fail there
    SIM.check("queued once", #QUEUED == 1)
    local started, before = 0, SIM.http[Info.Address]
    getgenv().SIM_STARTED = function()
        started += 1
    end
    SIM.http[Info.Address] = "getgenv().SIM_STARTED()"
    SIM.offline = true
    task.spawn(loadstring(QUEUED[1]))
    SIM.run(60, 1 / 5)
    SIM.check("nothing to run yet", started == 0)
    SIM.offline = false
    SIM.run(60, 1 / 5)
    SIM.check("then it starts, once", started == 1)
    SIM.http[Info.Address] = before

    case(Codes.DisconnectLuaKick, "Server error. Please rejoin.")
    SIM.run(900, 1 / 5)
    SIM.check(("a kick: five tries (%d)"):format(#SIM.teleports), #SIM.teleports == 5)
    case(Codes.DisconnectEvicted, "Same account launched experience from different device. Reconnect if you prefer to use this device.")
    SIM.run(300, 1 / 5)
    SIM.check("joined from another device: it stays out", #SIM.teleports == 0 and SIM.logged("joined from another device") ~= nil)
    SIM.offline = true
    case(Codes.DisconnectConnectionLost, LOST)
    SIM.run(60, 1 / 5)
    config.set("misc.autorejoin", false)
    SIM.offline = false
    SIM.run(120, 1 / 5)
    SIM.check("switched off while it waits: nothing", #SIM.teleports == 0)
end

-- The sprinkler, placed by somebody who comes running from a token at 70 studs a second (seen in the game: it landed 13
-- studs off, was not recognised and placed again every minute or two)
function SCENES.sprinkler()
    local Sprinklers, Player = SIM.require("Features/Farming/Sprinklers"), SIM.require("Game/Player")
    local FIELD, KIND = "Rose Field", "The Supreme Saturator"
    local field = world.fields[FIELD]
    world.noMonsters, world.noTokens = true, true
    world.stats.EquippedSprinkler = KIND
    -- one of these a player: a new one takes the place of the old one
    local use, places, pushed = SIM.invoke.PlayerActivesCommand, {}, nil
    SIM.invoke.PlayerActivesCommand = function(item)
        if item.Name ~= "Sprinkler Builder" then
            return use(item)
        end
        for _, gadget in ipairs(world.Gadgets:GetChildren()) do
            gadget:Destroy()
        end
        local root = Player.root()
        if pushed then
            root.CFrame += pushed
        end
        local model = world.mk("Model", { Name = KIND }, world.Gadgets)
        world.mk("Part", { Name = "Base", Size = Vector3.new(4, 1, 4), Position = root.Position, Anchored = true, CanCollide = false }, model)
        table.insert(places, Vector3.new(root.Position.X - field[1], 0, root.Position.Z - field[3]).Magnitude)
    end
    SIM.settings("autofarm.enabled=false;combat.avoidmobs=false;vars.walkspeedenabled=true;vars.walkspeed=70")
    local function place(x, z)
        Player.root().CFrame = CFrame.new(field[1] + x, field[2] + 3, field[3] + z)
        SIM.run(0.5)
        local result = nil
        Sprinklers.reset()
        task.spawn(function()
            result = Sprinklers.place(FIELD, function()
                return true
            end)
        end)
        SIM.runUntil(function()
            return result ~= nil
        end, 15, 1 / 25)
        return result == true and not Sprinklers.needsPlacement(FIELD)
    end
    SIM.run(2)
    local worst, known = 0, 0
    for _, from in ipairs({ { 50, 0 }, { -50, 30 }, { 40, -35 }, { -20, -30 }, { 0, 35 }, { 3, 2 } }) do
        known += place(from[1], from[2]) and 1 or 0
        worst = math.max(worst, places[#places])
    end
    SIM.check(("on its spot, also when it comes running: %.1f studs off at worst"):format(worst), #places == 6 and worst < 6)
    SIM.check(("and known to stand there: %d of 6"):format(known), known == 6 and SIM.logged("[Sprinkler FAIL]") == nil)
    -- one that lands beside the spot all the same (a mob pushes) counts: it is not done over and over
    pushed = Vector3.new(9, 0, 9)
    SIM.check("beside the spot counts as well", place(30, 20) and places[#places] > 10 and #places == 7)
end

SCENES[SCENE]()
SIM.printLogs(4, LOG_LINES or 40)
SIM.report()
