--[[
    world.luau
    A small Bee Swarm: fields, hives, toys, quest givers and spawners about where they are in the
    game, flat ground between them, and stand-ins for the game modules that Atlas X reads. Tokens
    fall, digging fills the bag, the hive empties it, monsters chase and hit.

    SIM.w is the world: SIM.w.locked["Pine Tree Forest"] = 50 puts a gate for 50 bees before a
    field, SIM.w.monster(name, position, options) places a monster, SIM.w.stats is the player's save.
]]

do
    local RS = SIM.service("ReplicatedStorage")
    local lp, lpRec = SIM.player, SIM.playerRec
    local W = {}
    SIM.w = W
    local function mk(class, props, parent)
        local inst, rec = newInst(class)
        for k, v in pairs(props or {}) do
            if k == "Position" and isPart(rec) then
                rec.p.CFrame = CF(v.X, v.Y, v.Z)
            else
                rec.p[k] = v
            end
        end
        if parent then
            inst.Parent = parent
        end
        return inst, rec
    end
    W.mk = mk
    local function folder(name, parent)
        return mk("Folder", { Name = name }, parent or workspace)
    end
    local function box(name, x, y, z, sx, sy, sz, parent, extra)
        local props = { Name = name, Position = V3(x, y, z), Size = V3(sx, sy, sz), Anchored = true, CanCollide = true }
        for k, v in pairs(extra or {}) do
            props[k] = v
        end
        return mk("Part", props, parent or workspace)
    end
    local function value(class, name, v, parent)
        return mk(class, { Name = name, Value = v }, parent)
    end

    -- ground and fields ---------------------------------------------------------------
    local map = folder("Map")
    local ground = folder("Ground", map)
    box("Baseplate", 0, -4, 0, 2400, 8, 2400, ground)
    local FIELDS = {
        ["Sunflower Field"] = { -209, 4, 177, 80, 130 },
        ["Dandelion Field"] = { -30, 4, 221, 143, 72 },
        ["Mushroom Field"] = { -90, 4, 112, 128, 92 },
        ["Blue Flower Field"] = { 147, 4, 99, 172, 69 },
        ["Clover Field"] = { 157, 34, 196, 115, 100 },
        ["Strawberry Field"] = { -178, 20, -10, 90, 102 },
        ["Spider Field"] = { -43, 20, -14, 113, 106 },
        ["Bamboo Field"] = { 133, 20, -25, 157, 74 },
        ["Pineapple Patch"] = { 257, 68, -207, 130, 90 },
        ["Stump Field"] = { 424, 97, -174, 110, 110 },
        ["Cactus Field"] = { -188, 68, -102, 132, 71 },
        ["Pumpkin Patch"] = { -189, 68, -186, 132, 68 },
        ["Pine Tree Forest"] = { -329, 68, -187, 91, 124 },
        ["Rose Field"] = { -327, 20, 125, 125, 78 },
        ["Mountain Top Field"] = { 79, 176, -165, 97, 110 },
        ["Coconut Field"] = { -254.5, 69, 469.5, 120, 84 },
        ["Pepper Patch"] = { -489, 124, 536, 85, 112 },
        ["Ant Field"] = { 91, 30, 545, 128, 50 },
    }
    W.fields = FIELDS
    local FLOWERS = { -- red, white, blue; small, medium, large; GeneralMultiplier: read from the game 2026-12-24
        ["Sunflower Field"] = { 0.15, 0.7, 0.15, 0.9, 0.1, 0, 1 },
        ["Dandelion Field"] = { 0.05, 0.85, 0.1, 0.85, 0.15, 0, 1 },
        ["Mushroom Field"] = { 0.7, 0.3, 0, 0.9, 0.1, 0, 1 },
        ["Blue Flower Field"] = { 0, 0.3, 0.7, 0.9, 0.1, 0, 1 },
        ["Clover Field"] = { 0.33, 0.33, 0.33, 0.5, 0.5, 0, 2 },
        ["Strawberry Field"] = { 0.75, 0.25, 0, 0.2, 0.75, 0.05, 2 },
        ["Spider Field"] = { 0, 1, 0, 0.1, 0.8, 0.1, 2 },
        ["Bamboo Field"] = { 0, 0.25, 0.75, 0.2, 0.75, 0.05, 2 },
        ["Pineapple Patch"] = { 0.05, 0.9, 0.05, 0.2, 0.5, 0.3, 3 },
        ["Stump Field"] = { 0.07, 0.2, 0.85, 0, 0, 1, 3 },
        ["Cactus Field"] = { 0.33, 0.05, 0.33, 0, 0.5, 0.5, 3 },
        ["Pumpkin Patch"] = { 0.2, 0.6, 0.2, 0, 0.3, 0.7, 3 },
        ["Pine Tree Forest"] = { 0, 0.15, 0.85, 0.05, 0.45, 0.5, 3 },
        ["Rose Field"] = { 0.85, 0.15, 0, 0.05, 0.45, 0.5, 3 },
        ["Mountain Top Field"] = { 0.33, 0, 0.33, 0, 0, 1, 4 },
        ["Coconut Field"] = { 0.08, 0.85, 0.04, 0, 0, 1, 50 },
        ["Pepper Patch"] = { 0.85, 0.15, 0, 0, 0, 1, 50 },
    }
    local zones = folder("FlowerZones")
    for name, f in pairs(FIELDS) do
        box(name .. " ground", f[1], f[2] - 3, f[3], f[4] + 30, 4, f[5] + 30, ground)
        local zone = box(name, f[1], f[2] - 0.5, f[3], f[4], 1, f[5], zones, { CanCollide = false, Transparency = 1 })
        value("StringValue", "ColorGroup", "White", zone)
        local m = FLOWERS[name] or { 0.33, 0.33, 0.33, 1, 0, 0, 1 }
        for i, n in ipairs({ "Red", "White", "Blue", "Small", "Medium", "Large", "GeneralMultiplier" }) do
            value("NumberValue", n, m[i], zone)
        end
    end
    -- some walls and a hill so routes have something to do
    box("Wall1", -100, 8, 270, 60, 16, 4, map)
    box("Wall2", -186, 8, 280, 40, 16, 4, map)
    box("Hill", 60, 10, 60, 40, 20, 40, map)
    local flowers = folder("Flowers")
    for i = 1, 60 do
        local f = FIELDS["Sunflower Field"]
        box(
            "FP1-" .. i,
            f[1] - 30 + (i % 10) * 6,
            f[2],
            f[3] - 50 + (i // 10) * 15,
            4,
            0.4,
            4,
            flowers,
            { CanCollide = false }
        )
    end

    -- player --------------------------------------------------------------------------
    local core = folder("CoreStats", lp)
    local _, pollen = value("NumberValue", "Pollen", 0, core)
    local _, capacity = value("NumberValue", "Capacity", 1000000, core)
    local _, honey = value("NumberValue", "Honey", 5000000, core)
    W.pollen, W.capacity, W.honey = pollen, capacity, honey
    local function setv(rec, v)
        if rec.p.Value ~= v then
            rawSetProp(rec, "Value", v)
        end
    end
    W.setv = setv

    -- hives -----------------------------------------------------------------------------
    local combs = folder("Honeycombs")
    local platforms = folder("HivePlatforms")
    W.hives = {}
    local OWN = SIM.ownHive or 3
    for h = 1, 6 do
        local x = -3 - (h - 1) * 36.8
        local hive = mk("Model", { Name = "Hive" .. h }, combs)
        local _, owner = value("ObjectValue", "Owner", (h == OWN and not SIM.noHive) and lp or nil, hive)
        value("IntValue", "HiveID", h, hive)
        box("Platform", x, 1.5, 331, 12, 1, 12, hive)
        value("CFrameValue", "SpawnPos", CF(x, 5.9, 331), hive)
        local cells = folder("Cells", hive)
        for cy = 1, 10 do
            for cx = 1, 5 do
                local cell = mk("Model", { Name = ("C%d,%d"):format(cx, cy) }, cells)
                value("IntValue", "CellX", cx, cell)
                value("IntValue", "CellY", cy, cell)
                local n = (cy - 1) * 5 + cx
                local types = { "BasicBee", "BomberBee", "RageBee", "PreciseBee", "TadpoleBee" }
                value(
                    "StringValue",
                    "CellType",
                    (h == OWN and n <= (SIM.bees or 30)) and types[(n - 1) % 5 + 1] or "Empty",
                    cell
                )
                value("BoolValue", "CellLocked", n > (SIM.slots or 35), cell)
                -- the places read in the game: column 1 on the left of whoever looks at the hive
                value("CFrameValue", "BeeCFrame", CF(x + 7.48 - (cx - 1) * 3.74, 4.5 + (cy - 1) * 3.52 + (cx % 2 == 0 and 1.76 or 0), 345.8), cell)
                if n % 9 == 0 then
                    mk("Decal", { Name = "GiftedCell" }, cell)
                end
                if h == OWN and n <= (SIM.bees or 30) then -- what a bee's cell is made of; an empty slot has none of it
                    local bx, by = x + 7.48 - (cx - 1) * 3.74, 4.5 + (cy - 1) * 3.52 + (cx % 2 == 0 and 1.76 or 0)
                    local still = { CanCollide = false, Color = Color3.fromRGB(220, 221, 228) }
                    box("Cell", bx, by, 345.3, 5.25, 3.71, 2.37, cell, still)
                    box("Backplate", bx, by, 346.09, 4.73, 3.36, 0.25, cell, still)
                    mk("Decal", { Name = "Decal", Texture = "rbxassetid://1", Color3 = Color3.fromRGB(20, 20, 23) }, (box("Faceplate", bx, by, 345.55, 3, 3, 1, cell, still)))
                    mk("SurfaceGui", { Name = "SurfaceGui" }, (box("LevelPart", bx - 1.5, by, 344.3, 1.8, 1.8, 0.05, cell, still)))
                end
            end
        end
        local display = folder("Display", hive)
        local gui = mk("BillboardGui", { Name = "Gui" }, display)
        local frame = mk("Frame", { Name = "Frame" }, gui)
        mk("TextLabel", { Name = "OwnerName", Text = h == OWN and lpRec.p.Name or "" }, frame)
        W.hives[h] = { inst = hive, owner = owner, x = x }
        local pad = mk("Model", { Name = "Platform" .. h }, platforms)
        local circle = box("Circle", x, 1.6, 331, 10, 0.2, 10, pad, { CanCollide = false })
        local sg = mk("SurfaceGui", { Name = "SurfaceGui" }, circle)
        mk("TextLabel", { Name = "TextLabel", Text = h == OWN and lpRec.p.Name or "" }, sg)
    end
    W.hiveX = W.hives[OWN].x
    local _, spawnPos = value("CFrameValue", "SpawnPos", CF(W.hiveX, 5.9, 331), lp)
    W.spawnPos = spawnPos
    local balloons = folder("Balloons")
    local hiveBalloons, fieldBalloons = folder("HiveBalloons", balloons), folder("FieldBalloons", balloons)
    do
        local b = mk("Model", { Name = "HiveBalloon" }, hiveBalloons)
        box("BalloonRoot", W.hiveX, 20, 340, 2, 2, 2, b, { CanCollide = false })
        local body = box("BalloonBody", W.hiveX, 30, 340, 8, 8, 8, b, { CanCollide = false })
        local ga = mk("Attachment", { Name = "GuiAttach" }, body)
        local g = mk("BillboardGui", { Name = "Gui" }, ga)
        local bar = mk("Frame", { Name = "Bar" }, g)
        local _, r = mk("TextLabel", { Name = "TextLabel", Text = "1,250,000" }, bar)
        W.balloonLabel = r
    end

    -- simple folders ----------------------------------------------------------------------
    for _, name in ipairs({
        "Particles",
        "PlayerFlames",
        "Clouds",
        "Stations",
        "NPCBees",
        "Happenings",
        "Sprouts",
        "Planters",
        "Gadgets",
        "Monsters",
        "MonsterSpawners",
        "Collectibles",
        "Territories",
        "Decorations",
        "Leaderboards",
        "RetroEvent",
        "Toys",
        "Gates",
        "NPCs",
        "Bees",
    }) do
        W[name] = folder(name)
    end
    W.poppable, W.puffshrooms = folder("PoppablePlants", W.Happenings), folder("Puffshrooms", W.Happenings)
    W.duped = folder("DupedTokens", SIM.camera.i)
    box("CoconutTerritory", -257, 90, 468, 120, 53, 89, W.Territories, { CanCollide = false, Transparency = 1 })
    value("StringValue", "ServerVersion", "625", workspace)
    value("NumberValue", "ServerStartTime", EPOCH - 5000, workspace)

    -- toys and gates ------------------------------------------------------------------------
    W.toyDone = {}
    local function toy(name, x, y, z, requirements, busy)
        local t = mk("Model", { Name = name }, W.Toys)
        box("Platform", x, y, z, 8, 1, 8, t)
        if requirements then
            local m = SIM.module(t, "Requirements", requirements)
        end
        value("BoolValue", "Busy", false, t)
        return t
    end
    W.toy = toy
    toy("Wealth Clock", 325, 47, 191)
    toy("Honey Dispenser", 40, 4, 300, { { Type = "Join Group" } })
    toy("Treat Dispenser", 200, 68, -300, { { Type = "Join Group" } })
    toy("Blueberry Dispenser", 300, 4, 130, { { Type = "Join Group" } })
    toy("Strawberry Dispenser", -320, 46, 270, { { Type = "Join Group" } })
    toy("Coconut Dispenser", -170, 72, 500, { { Type = "Join Group" } })
    toy("Glue Dispenser", 270, 25000, -720)
    toy("Free Royal Jelly Dispenser", -120, 60, -60, { { Type = "Bees", Amount = 10 } })
    toy("Free Ant Pass Dispenser", 125, 32, 495, { { Type = "Bees", Amount = 20 } })
    toy("Free Robo Pass Dispenser", -20, 40, 460, { { Type = "Bees", Amount = 25 } })
    toy("Sprout Summoner", 20, 4, 180, { { Type = "Bees", Amount = 10 } })
    toy("Honeystorm", 230, 34, 160)
    toy("Mythic Meteor Shower", -470, 124, 600, { { Type = "Bees", Amount = 35 } })
    toy("Blue Field Booster", 272, 58, 86)
    toy("Red Field Booster", -315, 20, 240)
    toy("Field Booster", 0, 4, 160)
    toy("Memory Match", 60, 4, 190)
    toy("Mega Memory Match", -150, 68, -250)
    toy("Night Memory Match", -20, 4, 130)
    toy("Extreme Memory Match", -400, 124, 560)
    toy("Winter Memory Match", 130, 176, -200)
    toy("Red Cannon", -240, 14, 345)
    box("Red Cannon Base", -240, 6.5, 345, 14, 14, 14, map)
    toy("Blender", -426, 70, 38)
    toy("Tabby Bee Claimer", -150, 4, 250)
    toy("Festive Bee Claimer", -110, 4, 250)
    local ant = toy("Ant Challenge", 91, 30, 580, { { Type = "Bees", Amount = 20 } })
    folder("Obstacles", ant)
    local apd = toy("Ant Pass Dispenser", 125, 32, 510)
    value("IntValue", "CostAmount", 10, apd)
    for _, g in ipairs({
        { "Badge Build Gate", { { Type = "Earn Badges", Amount = 15 } } },
        { "Red HQ Gate", { { Type = "Bees", Amount = 15 } } },
        { "10 Bee Gate", { { Type = "Bees", Amount = 10 } } },
        { "35 Bee Gate", { { Type = "Bees", Amount = 35 } } },
        { "Dapper Shop", { { Type = "Bees", Amount = 45 } } },
    }) do
        local gate = mk("Model", { Name = g[1] }, W.Gates)
        box("Door", 500, 4, 500, 4, 8, 1, gate)
        SIM.module(gate, "Requirements", g[2])
    end

    -- npcs ------------------------------------------------------------------------------------
    for i, n in ipairs({
        "Black Bear",
        "Mother Bear",
        "Brown Bear",
        "Panda Bear",
        "Science Bear",
        "Polar Bear",
        "Spirit Bear",
        "Dapper Bear",
        "Robo Bear",
        "Honey Bee",
        "Bucko Bee",
        "Riley Bee",
        "Onett",
        "Wind Shrine",
        "Gifted Bucko Bee",
        "Gifted Riley Bee",
    }) do
        local npc = mk("Model", { Name = n }, W.NPCs)
        box("Platform", -300 + i * 36, 0.2, 380, 8, 0.4, 8, npc)
        local ga = mk("Attachment", { Name = "GuiAttach" }, npc)
    end

    -- monster spawners and monsters -------------------------------------------------------------
    W.spawners = {}
    local function spawner(name, kind, field, attachment, x, z)
        local f = FIELDS[field]
        local s = box(
            name,
            (x or f[1]),
            f[2] + 1,
            (z or f[3]),
            6,
            1,
            6,
            W.MonsterSpawners,
            { CanCollide = false, Transparency = 1 }
        )
        if kind then
            value("StringValue", "MonsterType", kind, s)
        end
        local at = mk("Attachment", { Name = attachment or "TimerAttachment" }, s)
        local g = mk("BillboardGui", { Name = "TimerGui" }, at)
        local _, label = mk("TextLabel", { Name = "TimerLabel", Visible = false, Text = "" }, g)
        local e = {
            name = name,
            kind = kind,
            field = field,
            label = label,
            pos = V3(x or f[1], f[2] + 1, z or f[3]),
            readyAt = 0,
        }
        W.spawners[name] = e
        return e
    end
    spawner("MushroomBush", "Ladybug", "Mushroom Field")
    spawner("Ladybug Bush", "Ladybug", "Clover Field")
    spawner("Ladybug Bush 2", "Ladybug", "Strawberry Field")
    spawner("Rhino Bush", "Rhino Beetle", "Blue Flower Field")
    spawner("Rhino Cave 1", "Rhino Beetle", "Bamboo Field")
    spawner("PineappleBeetle", "Rhino Beetle", "Pineapple Patch", nil, 230, -190)
    spawner("PineappleMantis1", "Mantis", "Pineapple Patch")
    spawner("ForestMantis1", "Mantis", "Pine Tree Forest")
    spawner("RoseBush", "Scorpion", "Rose Field")
    spawner("Spider Cave", "Spider", "Spider Field")
    spawner("WerewolfCave", "Werewolf", "Cactus Field")
    for _, b in ipairs({
        { "Commando Chick", "Stump Field" },
        { "CoconutCrab", "Coconut Field" },
        { "TunnelBear", "Bamboo Field" },
        { "King Beetle Cave", "Blue Flower Field", "Attachment" },
        { "StumpSnail", "Stump Field" },
    }) do
        local e = spawner(b[1], nil, b[2], b[3])
        e.boss = true
        e.readyAt = NOW + 400
    end
    W.monsters = {}
    local LEVEL = { Ladybug = 1, ["Rhino Beetle"] = 2, Mantis = 4, Scorpion = 5, Spider = 5, Werewolf = 7 }
    function W.monster(name, pos, opts)
        opts = opts or {}
        local m, rec = mk("Model", { Name = name }, W.Monsters)
        local root, rr =
            box("HumanoidRootPart", pos.X, pos.Y, pos.Z, 4, 4, 4, m, { CanCollide = false, Anchored = false })
        local hum, hr =
            mk("Humanoid", { Health = opts.hp or 60, MaxHealth = opts.hp or 60, WalkSpeed = opts.speed or 16 }, m)
        rec.p.PrimaryPart = root
        local _, target = value("ObjectValue", "Target", nil, m)
        local e = {
            model = rec,
            root = rr,
            hum = hr,
            target = target,
            dps = opts.dps or 12,
            hit = opts.hit or 25,
            speed = opts.speed or 16,
            spawner = opts.spawner,
            home = pos,
            lastHit = 0,
            still = opts.still,
            thorns = opts.thorns, -- s between two of a Vicious Bee's thorns
            coming = {},
        }
        table.insert(W.monsters, e)
        return e
    end

    -- player gui -----------------------------------------------------------------------------------
    local pg = SIM.playerGui
    local sg = mk("ScreenGui", { Name = "ScreenGui", ResetOnSpawn = false }, pg)
    W.screenGui = sg
    local activate, activateRec = mk(
        "TextButton",
        { Name = "ActivateButton", Position = UDim2.new(0.5, -90, 0, -90), Size = UDim2.fromOffset(180, 40), Text = "" },
        sg
    )
    local _, activateText = mk("TextBox", { Name = "TextBox", Text = "", Size = UDim2.fromScale(1, 1) }, activate)
    local grid =
        mk("Frame", { Name = "TileGrid", Position = UDim2.new(0, 0, 0, 80), Size = UDim2.fromOffset(400, 40) }, sg)
    function W.tile(iconId, text, fill)
        local t = mk("Frame", { Name = "IconTile", Size = UDim2.fromOffset(36, 36) }, grid)
        mk("ImageLabel", { Name = "Icon", Image = "rbxassetid://" .. iconId }, t)
        local _, label = mk("TextLabel", { Name = "Text", Text = text }, t)
        local _, bar = mk("Frame", { Name = "Bar", Size = UDim2.new(1, 0, fill, 0) }, t)
        return t, label, bar
    end
    SIM.tile = W.tile

    -- ============================ game modules =================================
    local stats = {
        Eggs = {
            CloudVial = 0,
            Gumdrops = 50,
            AntPass = 1,
            RoyalJelly = 20,
            Basic = 2,
            Coconut = 10,
            Stinger = 5,
            Treat = 500,
            Strawberry = 40,
            Blueberry = 35,
            SunflowerSeed = 30,
            Pineapple = 22,
            Glitter = 3,
            Oil = 2,
            Glue = 2,
            Enzymes = 2,
            RedExtract = 4,
            BlueExtract = 4,
            TropicalDrink = 1,
            FieldDice = 3,
            ["Micro-Converter"] = 5,
            ["Snowflake"] = 12,
            Ticket = 25,
            Tickets = 25,
            StarJelly = 1,
            MoonCharm = 4,
        },
        EquippedAccessories = { Hat = "Helmet", Belt = "Belt Pocket", Boots = "Basic Boots", Bag = "Pouch" },
        EquippedCollector = "Vacuum",
        EquippedSprinkler = "Basic Sprinkler",
        EquippedParachute = "Glider",
        Accessories = { "Helmet", "Belt Pocket", "Basic Boots", "Pouch" },
        Collectors = { "Scooper", "Vacuum" },
        Totals = { EggsReceived = {}, EggUses = { Basic = 3 }, Honey = 7500000 },
        Honeycomb = {},
        DiscoveredBees = { "Basic", "Bomber", "Rage", "Precise", "Tadpole" },
        Quests = { Active = {}, Completed = {} },
        Purchases = { Eggs = {} },
        WindShrine = { Favor = 12 },
        PlaytimeAtLoad = 5000,
        OfflineProgressTime = 0,
        LoadTime = EPOCH + 90,
        Modifiers = {
            PlayerMovespeed = {
                { Mods = { { Op = "Mul", Value = 1.15 } } },
                { Mods = { { Op = "Add", Value = 7 } } },
                { Mods = { { Op = "Add", Value = 2 } } },
            },
        },
        Badges = {},
        SkillLevels = {},
        PlayerActiveTimes = {},
    }
    W.stats = stats
    local function module(path, val)
        local parent = RS
        local parts = string.split(path, "/")
        for i, name in ipairs(parts) do
            local child = findChild(recOf(parent), name)
            if i == #parts then
                if child then
                    child.module = val
                    return child.i
                end
                return SIM.module(parent, name, val)
            end
            parent = child and child.i or folder(name, parent)
        end
    end
    W.module = module
    module("ClientStatCache", {
        Get = function()
            STAT.statReads = (STAT.statReads or 0) + 1
            return stats
        end,
        Set = function(_, key, v)
            if type(key) == "table" then
                local t = stats
                for i = 1, #key - 1 do
                    t[key[i]] = t[key[i]] or {}
                    t = t[key[i]]
                end
                t[key[#key]] = v
            else
                stats[key] = v
            end
        end,
    })
    local PRICES = {
        Collector = {
            Scooper = 0,
            Rake = 800,
            ["Vacuum"] = 14000,
            ["Super-Scooper"] = 40000,
            Pulsar = 125000,
            ["Electro-Magnet"] = 300000,
            Scissors = 850000,
            ["Honey Dipper"] = 1500000,
        },
        Accessory = {
            Pouch = 0,
            Jar = 650,
            Backpack = 5500,
            Canister = 22000,
            Helmet = 30000,
            ["Propeller Hat"] = 2500000,
            ["Beekeeper's Mask"] = 9000000,
            ["Belt Pocket"] = 14000,
            ["Basic Boots"] = 4400,
        },
        Sprinkler = { ["Basic Sprinkler"] = 25000, ["Silver Soakers"] = 100000 },
        Eggs = { Basic = 1000, Silver = 25000000, Gold = 1e9, RoyalJelly = 250000, TabbyBee = nil },
        HiveSlot = { ["Hive Slot"] = 200000 },
        Planter = { PlasticPlanter = 100000 },
    }
    W.prices = PRICES
    W.recipes = {} -- more Blender recipes: name -> { Ingredients, Time }
    W.slots = {
        Helmet = "Hat",
        ["Propeller Hat"] = "Hat",
        ["Beekeeper's Mask"] = "Hat",
        ["Demon Mask"] = "Hat",
        ["Bubble Mask"] = "Hat",
        ["Belt Pocket"] = "Belt",
        ["Basic Boots"] = "Boots",
        Pouch = "Bag",
        Jar = "Bag",
        Backpack = "Bag",
        Canister = "Bag",
    }
    module("ItemPackages", {
        Honey = { HoneyIcon = "rbxassetid://1472135114" },
        GetCost = function(p)
            local v = PRICES[p.Category] and PRICES[p.Category][p.Type]
            if type(v) == "function" then
                return v(p) -- dearer with each one bought
            elseif type(v) == "table" then
                return v -- honey and materials
            elseif v then
                return { Category = "Honey", Amount = v }
            end
            error("no price for " .. tostring(p.Type))
        end,
        Equip = function(p)
            if p.Category == "Accessory" then
                stats.EquippedAccessories[W.slots[p.Type] or "Hat"] = p.Type
            elseif p.Category == "Collector" then
                stats.EquippedCollector = p.Type
            elseif p.Category == "Sprinkler" then
                stats.EquippedSprinkler = p.Type
            end
        end,
        Icon = function(p)
            return "rbxassetid://1"
        end,
    })
    module("StatReqs", {
        Check = function(_, list)
            for _, r in ipairs(list) do
                if r.Type == "Bees" and (SIM.bees or 30) < r.Amount then
                    return false
                end
                if r.Type == "Join Group" and not SIM.inGroup then
                    return false
                end
                if r.Type == "Earn Badges" and W.badgeTiers() < r.Amount then
                    return false
                end
            end
            return true
        end,
        Description = function(r)
            return r.Type == "Bees" and ("Have %d bees"):format(r.Amount)
                or r.Type == "Earn Badges" and ("Have %d badges"):format(r.Amount)
                or "Join the group"
        end,
    })
    module("StatModifiers", {
        GetBase = function(n)
            return n == "PlayerMovespeed" and 20 or 1
        end,
    })
    W.planted = {}
    local function harvestable() end
    UPVALUES[harvestable] = { W.planted }
    module("LocalPlanters", { CheckForNearbyHarvestablePlanters = harvestable })
    module("Collectibles", {
        GetVisuals = function(def)
            return nil, "rbxassetid://" .. tostring(def[2] or 1000)
        end,
    })
    local defs = {}
    for i, n in ipairs({
        "Haste",
        "Haste+",
        "Focus",
        "Melody",
        "Token Link",
        "Baby Love",
        "Rage",
        "Honey Mark",
        "Pollen Mark",
        "Blue Boost",
        "Red Boost",
        "White Boost",
        "Target Practice",
        "Honey Gift",
        "Inspire",
        "Inflate Balloons",
        "Red Bomb",
        "Blue Bomb",
        "Duped Ability",
    }) do
        defs[n] = { Collectible = { "Token", 9000000 + i } }
    end
    module("BeeAbilityDefs", function()
        return function()
            return defs
        end
    end)
    -- a hookable effect function, as in the game
    W.effects = {}
    local localFx =
        { ClientRun = SIM.hookable(function(name, data)
            W.effects[name] = (W.effects[name] or 0) + 1
            return nil
        end) }
    module("LocalFX", localFx)
    W.fx = localFx
    W.buffs = {} -- name -> { Dur, OverriddenBy, start }: the ones the game times
    module("Buffs", {
        Get = function(n)
            local timed = W.buffs[n] or {}
            return { Icon = "rbxassetid://" .. (n == "Precision" and "8172818074" or tostring(#n * 1000)), Dur = timed.Dur, OverriddenBy = timed.OverriddenBy }
        end,
        GetStartTime = function(_, n)
            local start = W.buffs[n] and W.buffs[n].start
            return start and workspace:GetServerTimeNow() - start < W.buffs[n].Dur and start or nil, start and 1 or 0
        end,
    })
    module("GateManager", {
        UpdateGateColors = function()
            W.gateColors = (W.gateColors or 0) + 1
        end,
    })
    module("Parachutes", {
        Get = function(n)
            if n == "Glider" then
                return { Speed = 70, Float = -24 }
            elseif n == "Parachute" then
                return { Speed = 40, Float = -16 }
            end
            error("unknown parachute")
        end,
    })
    local QUESTS = {
        ["Black Bear: Test"] = {
            Name = "Black Bear: Test",
            NPC = "Black Bear",
            Tasks = {
                { Type = "Collect Pollen", Zone = "Mushroom Field", Amount = 1000 },
                { Type = "Collect Pollen", Color = "Blue", Amount = 500 },
                { Type = "Defeat Monsters", MonsterType = "Ladybug", Amount = 2 },
            },
        },
        ["Brown Bear: Goo"] = {
            Name = "Brown Bear: Goo",
            NPC = "Brown Bear",
            Tasks = { { Type = "Collect Goo", Zone = "Clover Field", Amount = 1000 } },
        },
    }
    W.quests, W.progress = QUESTS, {}
    module("Quests", {
        Get = function(self, n)
            return QUESTS[n]
        end,
        Progress = function(self, n)
            return W.progress[n] or { 0, 0, 0 }
        end,
        GetPoolState = function(_, pool)
            return nil, W.pools and W.pools[pool] or "New"
        end,
        GetTaskDescription = function(_, one)
            return one.Description
        end,
    })
    -- the game's records of items, and those used from the hotbar
    local ITEMS = {
        CloudVial = { DisplayName = "Cloud Vial" },
        FieldDice = { DisplayName = "Field Dice" },
        Glue = { DisplayName = "Glue" },
        Pineapple = { DisplayName = "Pineapple", TreatValue = 25 },
        SunflowerSeed = { DisplayName = "Sunflower Seed", TreatValue = 25 },
        Blueberry = { DisplayName = "Blueberry", TreatValue = 25 },
        Treat = { DisplayName = "Treat", TreatValue = 10 },
        StarTreat = { DisplayName = "Star Treat", TreatValue = 1000 },
    }
    local LEVELS = { 0, 10, 50, 250, 1000, 5000, 20000, 80000 } -- read live 2026-12-24
    module("BeeStats", {
        LvlToTotalBond = function(level)
            return LEVELS[level]
        end,
    })
    module("EggTypes", {
        Get = function(name)
            return ITEMS[name]
        end,
    })
    mk("NumberValue", { Name = "WindShrineCooldown", Value = 3600 }, game:GetService("ReplicatedStorage"))
    module("StatTools", {
        GetLastCooldownTime = function()
            return W.shrineAt or 0
        end,
    })
    W.actives = { ["Cloud Vial"] = 1, ["Field Dice"] = 1 } -- hotbar items: the cooldown
    module("PlayerActives", {
        Get = function(name)
            return W.actives[name] and { Name = name, Cooldown = W.actives[name] } or nil
        end,
    })
    local TYPES = {}
    for i, n in ipairs({
        "Basic",
        "Bomber",
        "Brave",
        "Bumble",
        "Cool",
        "Hasty",
        "Looker",
        "Rad",
        "Rascal",
        "Stubborn",
        "Bubble",
        "Bucko",
        "Commander",
        "Demo",
        "Exhausted",
        "Fire",
        "Frosty",
        "Honey",
        "Rage",
        "Riley",
        "Shocked",
        "Baby",
        "Carpenter",
        "Demon",
        "Diamond",
        "Lion",
        "Music",
        "Ninja",
        "Shy",
        "Buoyant",
        "Fuzzy",
        "Precise",
        "Spicy",
        "Tadpole",
        "Vector",
        "Digital",
        "Windy",
        "Photon",
        "Gummy",
        "Tabby",
        "Vicious",
        "Cobalt",
        "Crimson",
        "Festive",
        "Puppy",
        "Bear",
    }) do
        TYPES[n] = {
            Thumbnail = "rbxassetid://" .. (3000000 + i),
            FaceOutline = "rbxassetid://" .. (4000000 + i),
            RarityColor3 = Color3.fromRGB(245, 208, 16),
            ColorType = i % 3 == 0 and "Blue" or i % 3 == 1 and "Red" or "Colorless",
            BodyColor = Color3.fromRGB((i * 37) % 255, (i * 91) % 255, (i * 53) % 255),
            FaceColor = Color3.fromRGB(20, 20, 20),
            ColorType3 = Color3.fromRGB(200, 180, 60),
        }
    end
    module("BeeTypes", {
        GetTypes = function()
            return TYPES
        end,
        Get = function(n)
            return TYPES[n]
        end,
    })
    module(
        "PetalTypes",
        {
            Red = { Color = Color3.fromRGB(255, 80, 80) },
            Blue = { Color = Color3.fromRGB(80, 80, 255) },
            White = { Color = Color3.fromRGB(245, 245, 245) },
        }
    )
    -- quest givers: "Start" then "Finish"
    W.giver = {
        ["Black Bear"] = { "Single Quest", "Black Bear: Test", "Start" },
        ["Brown Bear"] = { "Repeat Quest", "Brown Bear 2", "Start" },
        ["Polar Bear"] = { "Repeat Quest", "Polar Bear", "Active" },
    }
    module("NPCs", {
        Get = function(n)
            local g = W.giver[n]
            if not g then
                return nil
            end
            return {
                Events = {
                    {
                        Type = g[1],
                        Quest = g[1] == "Single Quest" and g[2] or nil,
                        QuestPool = g[1] == "Repeat Quest" and g[2] or nil,
                    },
                },
            }
        end,
        ResolveOverrideEvent = function()
            return nil
        end,
        GetNextEventPhase = function(n)
            local g = W.giver[n]
            if g then
                return 1, g[3]
            end
            return nil
        end,
    })
    local function questRemote(arg)
        for n, g in pairs(W.giver) do
            if g[2] == arg then
                g[3] = g[3] == "Start" and "Active" or "Done"
            end
        end
    end
    -- The chat with a giver: a box that takes one click per line. What it does for the quest happens
    -- after the last line, by the game itself, so none of it shows up in SIM.sent.
    W.chats, W.chatClicks, W.chatLines = {}, 0, 6 -- name -> chats had to the end
    function W.openChat(n)
        local g = W.giver[n]
        local due = g[3]
        if g[1] == "Dialogue" then -- had as soon as it is open
            W.giver[n] = g[4]
        end
        local box = mk("Frame", { Name = "NPC", Size = UDim2.fromOffset(400, 120) }, W.screenGui)
        local overlay = mk("TextButton", { Name = "ButtonOverlay", Size = UDim2.fromScale(1, 1), Text = "" }, box)
        W.chat = box
        local line = 1
        overlay.MouseButton1Click:Connect(function()
            W.chatClicks += 1
            line += 1
            if line > W.chatLines and W.chat == box then
                W.chat = nil
                box:Destroy()
                W.chats[n] = (W.chats[n] or 0) + 1
                if due == "Start" or due == "Finish" then
                    questRemote(g[2])
                end
            end
        end)
    end
    for _, r in ipairs({ "GiveQuest", "CompleteQuest", "GiveQuestFromPool", "CompleteQuestFromPool" }) do
        SIM.invoke[r] = questRemote
    end
    -- like the game's: a count stops at its goal until the tier is collected; the tiers of all sets add up
    W.badges = { -- set -> { zone, amount, goals of the tiers }
        Mushroom = { "Mushroom Field", 400, { 1000, 10000 } },
        Clover = { "Clover Field", 700, { 1000, 1000000 } },
        Pine = { "Pine Tree Forest", 5, { 1000 } }, -- a Mantis lives there: not the first choice
        Honey = { nil, 500, { 1000, 1000000 } },
        ["Hive Hub"] = { "Hub Field", 0, { 10000000 } },
    }
    function W.badgeTiers()
        local tiers = 0
        for _, tier in pairs(stats.Badges) do
            tiers += tier
        end
        return tiers
    end
    local function badgeData(n)
        local set = W.badges[n]
        local tier = (stats.Badges[n] or 0) + 1
        local goal = set[3][tier]
        return {
            NextTier = goal and tier or nil,
            CurrentAmount = goal and math.min(set[2], goal),
            GoalAmount = goal,
            Collectible = goal ~= nil and set[2] >= goal,
            Task = { Type = set[1] and "Collect Pollen" or "Make Honey", Zone = set[1] },
        }
    end
    module("Badges", {
        GetSets = function()
            return W.badges
        end,
        GetSetData = badgeData,
    })
    W.calls = {}
    local eventsModule = module("Events", {
        ClientCall = function(name, a, b)
            table.insert(W.calls, { name, a, b })
            if name == "BadgeEvent" and a == "Collect" and not W.badgesRefused and badgeData(b).Collectible then
                stats.Badges[b] = (stats.Badges[b] or 0) + 1
            end
            if name == "BlenderCommand" and a == "PlaceOrder" then
                for _, item in ipairs(W.recipes[b.Recipe] and W.recipes[b.Recipe].Ingredients or {}) do
                    stats.Eggs[item.Type] = (stats.Eggs[item.Type] or 0) - item.Amount * b.Count
                end
                stats.BlenderState = { Recipe = b.Recipe, Count = b.Count, StartTime = stats.PlaytimeAtLoad + NOW - 90 }
                return stats.BlenderState
            end
            if name == "BlenderCommand" and a == "StopOrder" then
                local made = stats.BlenderState
                if type(made) == "table" and made.Recipe then
                    stats.Eggs[made.Recipe] = (stats.Eggs[made.Recipe] or 0) + (made.Count or 1)
                end
                stats.BlenderState = nil
            end
            return true
        end,
        ClientListen = function() end,
    })
    module("Collectors", {
        Get = function(n)
            return { Stamp = n == "Vacuum" and "Circle10" or "Line5" }
        end,
    })
    module("Collectors/LocalCollect", {
        Run = function()
            W.digs = (W.digs or 0) + 1
            W.lastDig = NOW
        end,
    })
    module("BlenderRecipes", {
        Get = function(n)
            if n == "BlueExtract" and not W.recipes[n] then
                return {
                    Ingredients = {
                        { Type = "Blueberry", Amount = 50, Category = "Eggs" },
                        { Type = "RoyalJelly", Amount = 10, Category = "Eggs" },
                    },
                    Time = 300,
                }
            end
            return W.recipes[n]
        end,
    })
    module("Accessories", {
        Get = function(n)
            local slot = W.slots[n]
            if not slot then
                error("unknown accessory")
            end
            return { Slot = slot, Cost = PRICES.Accessory[n] or 0 }
        end,
    })
    local stationSpawn = SIM.hookable(function(data)
        W.stationsBuilt = (W.stationsBuilt or 0) + 1
    end)
    module(
        "ClientScripts/Listeners/StationsListener",
        {
            Actions = {
                Spawn = stationSpawn,
                Destroy = SIM.hookable(function() end),
                AnimDestroy = SIM.hookable(function() end),
                Update = SIM.hookable(function() end),
            },
        }
    )
    module("ShopTools/CyclingShopTools", {
        GetShops = function()
            return {}
        end,
    })
    module("OsTime", function()
        return EPOCH + NOW
    end)

    -- remotes: any name asked for exists
    local events = eventsModule or findChild(recOf(RS), "Events").i -- the remotes are children of the module, as in the game
    for _, n in ipairs({
        "ClaimHive",
        "ItemPackageEvent",
        "PlanterModelCollect",
        "PlayerActivesCommand",
        "PlayerHiveCommand",
        "PlayerSettingsEvent",
        "PromoCodeEvent",
        "StickerStackActivate",
        "ToolCollect",
        "ToyEvent",
        "GiveQuest",
        "CompleteQuest",
        "GiveQuestFromPool",
        "CompleteQuestFromPool",
        "ServerMessage",
        "ReceiveAlert",
        "ClientPrint",
        "ServerShutdown",
        "WindShrineTrigger",
        "BadgeEvent",
        "BlenderCommand",
    }) do
        mk("RemoteEvent", { Name = n }, events)
    end
    for _, n in ipairs({ "ConstructHiveCellFromEgg", "WindShrineDonation" }) do
        mk("RemoteFunction", { Name = n }, events)
    end
    SIM.invoke.ClaimHive = function(id)
        local h = W.hives[id]
        if h then
            rawSetProp(h.owner, "Value", lp)
            rawSetProp(W.spawnPos, "Value", CF(h.x, 5.9, 331))
            W.hiveX = h.x
        end
    end
    SIM.invoke.ConstructHiveCellFromEgg = function(x, y, egg)
        local hive
        for _, h in pairs(W.hives) do
            if h.owner.p.Value == lp then
                hive = h
            end
        end
        local cell = findChild(findChild(recOf(hive.inst), "Cells"), ("C%d,%d"):format(x, y))
        stats.Eggs[egg] = (stats.Eggs[egg] or 0) - 1
        local list =
            { "BasicBee", "BomberBee", "RageBee", "CoolBee", "HastyBee", "PreciseBee", "VectorBee", "TadpoleBee" }
        W.rolls = (W.rolls or 0) + 1
        rawSetProp(findChild(cell, "CellType"), "Value", egg == "Basic" and "BasicBee" or list[W.rolls % #list + 1])
        return stats.Eggs[egg], true, {}, stats.DiscoveredBees, 1
    end
    SIM.invoke.PlayerActivesCommand = function(a)
        local n = tostring(a and a.Name)
        W.used = W.used or {}
        W.used[n] = (W.used[n] or 0) + 1
        if n == "Sprinkler Builder" then
            local r = SIM.ch and SIM.ch.root
            local p = cfOf(r).Position
            local m = mk("Model", { Name = stats.EquippedSprinkler }, W.Gadgets)
            box("Base", p.X, p.Y - 2, p.Z, 4, 1, 4, m, { CanCollide = false })
        elseif n:find(" Planter$") and not (W.noPlanting and W.noPlanting[n]) then
            W.plant((n:gsub(" Planter$", "")), cfOf(SIM.ch.root).Position)
        end
    end
    -- the client's list of the player's planters (LocalPlanters)
    W.plantedLog = {}
    function W.plant(kind, position, grown)
        W.actor = (W.actor or 0) + 1
        local one = { Type = kind, IsMine = true, Active = true, Pos = position, GrowthPercent = grown or 0.01, ActorID = W.actor }
        table.insert(W.planted, one)
        table.insert(W.plantedLog, kind .. " Planter in " .. tostring((W.fieldAt(position))))
        return one
    end
    SIM.invoke.PlanterModelCollect = function(id)
        for index, one in ipairs(W.planted) do
            if one.ActorID == id and (cfOf(SIM.ch.root).Position - one.Pos).Magnitude < 15 then
                one.Active = nil
                table.remove(W.planted, index)
                W.collectedPlanters = (W.collectedPlanters or 0) + 1
                return
            end
        end
    end
    SIM.invoke.PlayerHiveCommand = function(cmd)
        if cmd == "ToggleHoneyMaking" then
            W.making = not W.making
        end
    end

    -- ============================ tokens, effects, world step =================================
    W.tokens = {}
    local ICONS = {
        "rbxassetid://1629547638",
        "rbxassetid://1472135114",
        "rbxassetid://1952740625",
        "rbxassetid://2028453802",
        "rbxassetid://1442859163",
        "rbxassetid://9000003",
    }
    function W.token(x, y, z, icon, life)
        local c, r = box("C", x, y, z, 3, 0.4, 3, W.Collectibles, { CanCollide = false })
        mk("Decal", { Name = "FrontDecal", Texture = icon or ICONS[math.random(#ICONS)] }, c)
        table.insert(W.tokens, { rec = r, at = NOW, life = life or 9 })
        return r
    end
    local function charPos()
        local ch = SIM.ch
        if ch and not ch.root.dead then
            return cfOf(ch.root).Position
        end
    end
    W.charPos = charPos
    local function fieldAt(p)
        for name, f in pairs(FIELDS) do
            if mathabs(p.X - f[1]) <= f[4] / 2 and mathabs(p.Z - f[3]) <= f[5] / 2 and mathabs(p.Y - f[2]) < 40 then
                return name, f
            end
        end
    end
    W.fieldAt = fieldAt
    local activateShown = nil
    local function showActivate(text)
        if text == activateShown then
            return
        end
        activateShown = text
        rawSetProp(activateRec, "Position", UDim2.new(0.5, -90, 0, text and 40 or -90))
        rawSetProp(activateText, "Text", text or "")
    end
    W.gather, W.collected, W.deaths = 0, 0, 0
    activate.MouseButton1Click:Connect(function()
        SIM.onKey("E", true)
    end)
    SIM.onKey = function(key, down)
        if key ~= "E" or not down or not activateShown then
            return
        end
        if activateShown == "Make Honey" or activateShown == "Stop Making Honey" then
            W.making = not W.making
        elseif string.sub(activateShown, 1, 8) == "Talk to " then
            W.openChat(string.sub(activateShown, 9))
        else
            W.toyDone[activateShown] = (W.toyDone[activateShown] or 0) + 1
            if activateShown == "Red Cannon" then
                local ch = SIM.ch
                ch.root.p.CFrame = CF(-233, 28, 331)
                ch.root.p.AssemblyLinearVelocity = V3(216, 293, -364)
                ch.cannon = { t = 0, from = V3(-233, 28, 331) }
            end
        end
    end
    function W.die()
        local ch = SIM.ch
        if P(ch.hum, "Health") <= 0 then
            return -- two hits in the same frame: one death
        end
        W.deaths += 1
        rawSetProp(ch.hum, "Health", 0)
        setState(ch, "Dead")
        fireEvent(ch.hum, "Died")
    end
    local respawnAt, slow, nextToken = nil, 0, 0
    SIM.world = function(dt)
        local ch = SIM.ch
        local p = charPos()
        if not ch or P(ch.hum, "Health") <= 0 or not p then
            if not respawnAt then
                respawnAt = NOW + 4
            elseif NOW >= respawnAt then
                respawnAt = nil
                SIM.newCharacter(V3(W.hiveX, 6, 331))
            end
            return
        end
        if ch.cannon then -- the throw: up to the apex, then down to Mountain Top unless a glider took over
            local c = ch.cannon
            c.t += dt
            local glider
            for _, d in ipairs(ch.root.ch) do
                if d.p.Name == "SteeringVelocity" then
                    glider = true
                end
            end
            if glider then
                ch.cannon = nil
            else
                local apex, land = V3(14, 250, -85), V3(75, 176, -165)
                local pos
                if c.t < 1.65 then
                    local a = c.t / 1.65
                    pos = c.from + (apex - c.from) * a
                    pos = V3(pos.X, c.from.Y + (apex.Y - c.from.Y) * (1 - (1 - a) ^ 2), pos.Z)
                else
                    local a = mathmin(1, (c.t - 1.65) / 0.9)
                    pos = V3(
                        apex.X + (land.X - apex.X) * a,
                        apex.Y + (land.Y + 3 - apex.Y) * a * a,
                        apex.Z + (land.Z - apex.Z) * a
                    )
                    if a >= 1 then
                        ch.cannon = nil
                    end
                end
                ch.root.p.CFrame = CF(pos.X, pos.Y, pos.Z)
                ch.root.p.AssemblyLinearVelocity = V3(0, c.t < 1.65 and 60 or -60, 0)
                ch.vy = 0
                setState(ch, "Freefall")
                p = pos
            end
        end
        -- the Activate button: the hive pad or a toy's platform
        local text
        if mathabs(p.X - W.hiveX) < 8 and mathabs(p.Z - 331) < 9 and p.Y < 14 then
            text = W.making and "Stop Making Honey" or "Make Honey"
        else
            W.making = false
            slow += dt
            for _, t in ipairs(recOf(W.Toys).ch) do
                local pf = findChild(t, "Platform")
                local c = cfOf(pf).Position
                if mathabs(p.X - c.X) < 6 and mathabs(p.Z - c.Z) < 6 and mathabs(p.Y - c.Y) < 9 then
                    text = t.p.Name
                    if W.toyBusy and W.toyBusy[text] then
                        text = nil
                    end
                end
            end
        end
        for _, n in ipairs(not text and not W.chat and recOf(W.NPCs).ch or {}) do
            local c = W.giver[n.p.Name] and cfOf(findChild(n, "Platform")).Position
            if c and mathabs(p.X - c.X) < 7 and mathabs(p.Z - c.Z) < 7 and p.Y >= c.Y and p.Y < c.Y + 10 then
                text = "Talk to " .. n.p.Name
            end
        end
        showActivate(text)
        if W.making then
            local n = mathmin(pollen.p.Value, (W.convertRate or 60000) * dt)
            if n > 0 then
                setv(pollen, pollen.p.Value - n)
                setv(honey, honey.p.Value + n)
            else
                local left = tonumber((string.gsub(W.balloonLabel.p.Text, ",", ""))) or 0
                left = mathmax(0, left - (W.convertRate or 60000) * dt * 3)
                rawSetProp(W.balloonLabel, "Text", tostring(mathfloor(left)))
                if left <= 0 then
                    W.making = false
                end
            end
        end
        local field, f = fieldAt(p)
        if field and W.locked and W.locked[field] and (SIM.bees or 30) < W.locked[field] then -- a bee gate: the game sends you back
            W.sentBack = (W.sentBack or 0) + 1
            ch.root.p.CFrame = CF(-115, 5.9, 273)
            ch.root.p.AssemblyLinearVelocity = V3(0, 0, 0)
            return
        end
        if field and W.lastDig and NOW - W.lastDig < 0.6 then
            local n = (W.fieldRates and W.fieldRates[field] or W.digRate or 30000) * dt
            setv(pollen, mathmin(capacity.p.Value, pollen.p.Value + n))
            for _, set in pairs(W.fieldRates and W.badges or {}) do -- W.fieldRates: field -> pollen a second, counted for its badge too
                if set[1] == field then
                    set[2] += n
                end
            end
        end
        if field and NOW >= nextToken and not W.noTokens then
            nextToken = NOW + (W.tokenEvery or 0.4)
            W.token(f[1] + (math.random() - 0.5) * f[4] * 0.9, f[2] + 1.5, f[3] + (math.random() - 0.5) * f[5] * 0.9)
        end
        for i = #W.tokens, 1, -1 do
            local t = W.tokens[i]
            local c = cfOf(t.rec).Position
            -- as the game does it (CollectiblesAnimator): picked up at any speed; told a little later; then it rises on its
            -- side, as solid as before, and goes after a second. Its last two seconds it fades.
            local got = not t.got and mathabs(c.X - p.X) < 4 and mathabs(c.Z - p.Z) < 4 and mathabs(c.Y - p.Y) < 8
            if got and not t.rec.dead then
                W.collected += 1
                t.got = NOW + 0.12
            end
            if t.rec.dead or t.got and NOW > t.got + 1 or not t.got and NOW - t.at > t.life then
                if not t.rec.dead then
                    destroyRec(t.rec)
                end
                table.remove(W.tokens, i)
            elseif t.got and NOW >= t.got and not t.risen then
                t.risen = true
                rawSetProp(t.rec, "CFrame", (cfOf(t.rec) + V3(0, 3.5, 0)) * CFrame.Angles(0, 0, math.pi / 2))
                rawSetProp(t.rec, "Transparency", 0)
            elseif not t.got and NOW - t.at > t.life - 2 then
                rawSetProp(t.rec, "Transparency", 0.75 * (NOW - t.at - t.life + 2) / 2)
            end
        end
        -- monsters: spawn near a ready spawner, chase, hit every second, die to the bees
        for name, s in pairs(W.spawners) do
            local ready = NOW >= s.readyAt
            if ready ~= s.shownReady then
                s.shownReady = ready
                rawSetProp(s.label, "Visible", not ready)
            end
            if not ready then
                local left = mathfloor(s.readyAt - NOW)
                if left ~= s.left then
                    s.left = left
                    rawSetProp(
                        s.label,
                        "Text",
                        (s.kind or name)
                            .. ": "
                            .. (left >= 60 and ("%d:%02d"):format(left // 60, left % 60) or left .. "s")
                    )
                end
            elseif not s.alive and (s.pos - p).Magnitude < 40 and not W.noMonsters then
                s.alive = W.monster(
                    s.boss and (name == "CoconutCrab" and "Coconut Crab (Lvl 12)" or name .. " (Lvl 8)")
                        or ("%s (Lvl %d)"):format(s.kind, LEVEL[s.kind]),
                    s.pos + V3(0, 2, 0),
                    { spawner = s, hp = s.boss and 400 or 60 * LEVEL[s.kind], speed = 14 }
                )
            end
        end
        for i = #W.monsters, 1, -1 do
            local m = W.monsters[i]
            local mp = cfOf(m.root).Position
            local d = V3(p.X - mp.X, 0, p.Z - mp.Z)
            local near = d.Magnitude < 60 and mathabs(p.Y - mp.Y) < 45
            if near and m.target.p.Value ~= ch.model.i then
                rawSetProp(m.target, "Value", ch.model.i)
            elseif not near and m.target.p.Value then
                rawSetProp(m.target, "Value", nil)
            end
            if m.thorns then -- a Vicious Bee's: circles on a grid of 4 studs for 2 s, then the thorns, up for 1.5 s
                if near and NOW - m.lastHit > m.thorns then
                    m.lastHit = NOW
                    for k = 1, 9 do
                        local wide = k <= 3 and 8 or 44 -- three of them close to the player
                        local mx, mz = k <= 3 and p.X or mp.X, k <= 3 and p.Z or mp.Z
                        local x, z = mathfloor((mx + (math.random() * 2 - 1) * wide) / 4) * 4, mathfloor((mz + (math.random() * 2 - 1) * wide) / 4) * 4
                        local folder = W.noCircles and W.hidden or W.Particles
                        local ground = mp.Y - 13
                        local _, disk = box("WarningDisk", x, ground, z, 10, 0.4, 10, folder, { CanCollide = false })
                        local _, thorn = box("Thorn", x, ground - 11, z, 2.4, 22.3, 2.4, folder, { CanCollide = false, Transparency = 1 })
                        table.insert(m.coming, { disk = disk, thorn = thorn, x = x, z = z, y = ground + 11, at = NOW + 2 })
                    end
                end
                for k = #m.coming, 1, -1 do
                    local thorn = m.coming[k]
                    if NOW >= thorn.at + 1.5 then
                        table.remove(m.coming, k)
                        destroyRec(thorn.thorn)
                    elseif NOW >= thorn.at then
                        if thorn.disk then
                            destroyRec(thorn.disk)
                            thorn.disk = nil
                            thorn.thorn.i.CFrame = CF(thorn.x, thorn.y, thorn.z)
                            thorn.thorn.i.Transparency = 0
                        end
                        if not thorn.hit and V3(p.X - thorn.x, 0, p.Z - thorn.z).Magnitude < 4.5 and P(ch.hum, "Health") > 0 then
                            thorn.hit = true
                            W.stings = (W.stings or 0) + 1
                            local h = P(ch.hum, "Health") - 30
                            if h <= 0 then
                                W.die()
                            else
                                rawSetProp(ch.hum, "Health", h)
                            end
                        end
                    end
                end
                if d.Magnitude < 30 then
                    local hp = P(m.hum, "Health") - (m.dps or 80) * dt
                    rawSetProp(m.hum, "Health", mathmax(0, hp))
                    if hp <= 0 then
                        for k = 1, 3 do
                            W.token(mp.X + k * 3, p.Y - 1, mp.Z + 2)
                        end
                        destroyRec(m.model)
                        table.remove(W.monsters, i)
                        W.kills = (W.kills or 0) + 1
                    end
                end
            end
            if near and not m.still then
                if d.Magnitude > 3 then
                    local s = d.Unit * mathmin(d.Magnitude, m.speed * dt)
                    m.root.p.CFrame = CF(mp.X + s.X, mp.Y, mp.Z + s.Z)
                end
                if d.Magnitude < 5 and mathabs(p.Y - mp.Y) < 6 and NOW - m.lastHit > 1 then
                    m.lastHit = NOW
                    local h = P(ch.hum, "Health") - m.hit
                    if h <= 0 then
                        W.die()
                    else
                        rawSetProp(ch.hum, "Health", h)
                    end
                end
                local hp = P(m.hum, "Health") - (W.beeDps or 25) * dt
                rawSetProp(m.hum, "Health", mathmax(0, hp))
                if hp <= 0 then
                    if m.spawner then
                        m.spawner.alive = nil
                        m.spawner.readyAt = NOW + (W.respawn or 300)
                    end
                    for k = 1, 3 do
                        W.token(mp.X + k * 3, mp.Y - 1, mp.Z + 2)
                    end
                    destroyRec(m.model)
                    table.remove(W.monsters, i)
                    W.kills = (W.kills or 0) + 1
                end
            elseif m.spawner and d.Magnitude > 150 then
                m.spawner.alive = nil
                destroyRec(m.model)
                table.remove(W.monsters, i)
            end
        end
        local h = P(ch.hum, "Health")
        if h > 0 and h < 100 then
            ch.hum.p.Health = mathmin(100, h + 2 * dt)
        end
        for i = #recOf(W.Gadgets).ch, 1, -1 do
        end
        if W.extra then
            W.extra(dt, p, field)
        end
    end
    SIM.newCharacter(V3(W.hiveX, 6, 331))
end
