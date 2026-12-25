--[[
    Configuration/Defaults.lua
    Default value of every setting.

    * Keys are grouped by category. Category and key names follow the
      recovered Atlas config schema where Atlas had the same setting
      (autofarm.field1, convert.convertHoneyAt, combat.killwindy,
      toys.stickerstacker, vars.movement, webhook.url, ...).
    * A UI control binds to a setting through its `Flag` (for example
      Flag = "autofarm.enabled"), so changing a default here changes the
      initial state of the control.
    * Sets are tables of `[name] = true` (multi-select dropdowns/modals).
    * Saved configs are merged on top of this table; a saved value whose type
      does not match the default is ignored, so keep the types consistent.
]]

return {
    autofarm = {
        enabled = false,
        field1 = "Sunflower Field",
        fieldchoice = "The Field Above", -- or the best for the hive / of a colour (Features/Farming/FieldChoice.lua)
        field2 = "None", -- unused: field rotation was removed; kept so config files keep Atlas's keys
        field3 = "None", -- unused (see field2)
        rotate = false, -- unused (see field2)
        fieldinterval = 15, -- unused (see field2)
        pattern = "Snake",
        crabfallback = "Auto", -- ToT Hub: field farmed while the Coconut Crab is up and Kill Coconut Crab is off ("Auto" = best white field)
        patternstart = "Top Left", -- Atlas key: corner the pattern starts in (Top Left/Top Right/Bottom Left/Bottom Right/Closest)
        patternsize = 70, -- % of the field covered by the pattern
        farmtokens = true,
        farmbadges = false, -- collect finished badges and farm the field of the closest one
        leavedanger = true, -- leave a field for a minute when a mob there is winning the fight
        prioritytokens = {}, -- names from Game/TokenKinds picked before other tokens (a set, like quest givers)
        ignorehoneytokens = false, -- Atlas key: skip plain honey tokens, take only the power ones
        farmbubbles = true,
        farmflames = false,
        farmclouds = false,
        autodig = true, -- swing the collector the whole time it is on (Atlas autodig)
        autosprinkler = true,
        sprinklerpos = "Center", -- one-sprinkler spot: Top / Center / Bottom (Atlas)
        movement = "Walk", -- how to move inside the field: Walk / Tween
        -- what the farmer goes for (Game/Tokens.lua); defaults are Atlas's
        -- default.json values
        farmballoons2 = false,
        farmleaves = false,
        farmmarks = false,
        farmprecise = false, -- switched off for everybody: Configuration/Paused.lua
        precisegroup = true, -- Finish Precise Groups: the three targets of one Precise token are all touched before a target of another token is chosen (ToT Hub)
        precisepace = false, -- wait before running to a Precise target so distance / time stays within the game's own speed
        farmprecisemark = true,
        preciserefresh = 30, -- Precise Refresh: Precise Marks are farmed when the Precision buff has this many seconds left or fewer (0-60; the buff lasts 60 s; Atlas's fixed rule is half)
        farmfuzzbombs = false,
        farmfireflies = false,
        farmblooms = false,
        farmpetals = true,
        farmtriangulate = false, -- no longer used (Game/Tokens.lua says why); kept so that config files keep Atlas's key
        farmcoconuts = true,
        farmcombococonuts = true,
        comboamount = 0, -- combo coconuts: only this combo or higher (0 = any)
        farmshowers = true,
        farmmeteorshowers = false,
        farmdupedtokens = false, -- tokens a Digital Bee duplicates: stand on each until it is charged
        -- Star Settings (Features/Farming/Stars.lua)
        autoguidingstar = false, -- farm the field a Guiding Star hangs over
        autogummystar = false, -- drop Gumdrops to call the Gummy Star, stay in the field while it runs
        autopopstar = false, -- stay and pop bubbles while the Pop Star runs
        autoscorchingstar = false, -- stay by the flames while the Scorching Star runs
        -- Stand and Face (Features/Farming/Stand.lua), ToT Hub only
        stand = false, -- hold one spot and facing instead of walking the pattern
        standfacing = "Auto", -- "Auto" (the saved way, else along the field) or a compass direction
        standtokens = "Get Nearby", -- "Get Nearby" / "Get All" / "Ignore"
        standradius = 16, -- "Get Nearby": studs from the spot
        standspots = {}, -- "<field>|<collector>" and "<field>" -> { x, y, z, fx, fz }
    },

    -- Farming > Face Settings (Features/Farming/Face.lua); Atlas's defaults
    face = {
        method = "Shift Lock", -- "Shift Lock" or "BodyGyro"
        shiftlock = false,
        sldirection = "South",
        center = false,
        balloons = false,
        gballoons = false,
        bubbles = false,
        gbubbles = false,
        blooms = false,
        fires = false,
        refresh = false,
    },

    convert = {
        convertHoney = true, -- master switch: convert pollen at all (Atlas default.json: true)
        alwaysConvertBalloon = false, -- empty the hive balloon on every trip, whatever it holds
        convert6xBubbleBloat = false, -- empty the hive balloon while Bubble Bloat is at x6
        convertField = false, -- unused (the machines only work beside them); kept so config files keep Atlas's key
        coconut = false, -- use a Coconut item when the bag reaches coconutAt (and catch it)
        coconutAt = 85, -- ...this % full (Atlas default.json: 85)
        resetWhenConverting = false, -- respawn to get to the hive instead of walking
        convertHoneyAt = 100, -- convert when bag is this % full
        convertHiveBalloon = false, -- stay at the hive until the hive balloon is converted
        convertHiveBalloonAt = 0, -- ...only when the balloon holds at least this much pollen
        waitBeforeConverting = false, -- keep farming for timeToWait seconds after the bag reaches convertHoneyAt (Atlas: a switch)
        timeToWait = 15, -- ...this many seconds (Atlas default 15)
        autoHoneyMask = false, -- wear Honey Mask while converting
        defaultMask = "None", -- mask to put back after converting / fighting
        instantToggle = false, -- use an instant converter instead of walking to the hive
        instantType = "Micro-Converter", -- or a machine on the map / the nearest one (Game/Data.InstantConverters)
        keeptickets = 0, -- the machines cost a ticket each and leave this many
        standInPrecise = false, -- Precise Convert: stand in the purple targets (Atlas default true). Off: most kick reports had it on
        standInPreciseAt = 75, -- ...once the bag is this % full (Atlas default.json: 75)
    },

    combat = {
        avoidmobs = true, -- a bug in the field: keep out of its reach while the bees kill it; leave if it wins
        killvicious = false,
        viciousmin = 1,
        viciousmax = 12,
        killwindy = false,
        windymin = 1,
        windymax = 25,
        stingers = false, -- use a Stinger every 30 s in the fights of wlstingers
        wlstingers = { ["Vicious Bee"] = true }, -- fights Auto Stingers works in (none ticked = none); Atlas combat.wlstingers
        starsaw = false, -- Stingers for the Star Saw ability: in the fights of wlstarsaw and while a Star Aura runs
        wlstarsaw = {}, -- fights Auto Star Saw works in; Atlas combat.wlstarsaw
        giftedvicious = false, -- Vicious Bee: fight only Gifted ones
        donatevials = false, -- give Cloud Vials to the Wind Shrine once there are 3 or more
        killmondochick = false, -- Mondo Chick on Mountain Top Field (25+ bees)
        demonmask = false, -- wear Demon Mask while fighting
        dmwhitelist = {}, -- bosses to wear it for (empty = all), Atlas combat.dmwhitelist
        -- timed bosses (Features/Combat/BossKiller.lua)
        snail = false, -- Stump Snail (Atlas combat.snail)
        killcommando = false, -- Commando Chick (Atlas combat.killcommando)
        commandomethod = "Walk", -- "Tween": on an invisible platform (never tried in the game yet)
        commandohelp = false, -- also fight a Commando Chick another player started
        commandoshell = false, -- stand aside while it hides in its shell
        killcrab = false, -- Coconut Crab
        crabmethod = "Tween", -- ToT Hub: how the crab is fought: Tween (on an invisible platform above the field, the crab cannot hurt) or Walk (on the field)
        killtunnelbear = false, -- Tunnel Bear
        killkingbeetle = false, -- King Beetle
        bugloot = true, -- after a mob dies, pick up the tokens it dropped
        bugtypes = { -- Monsters section: which mobs are hunted when they spawn
            Werewolf = false,
            Spider = false,
            Scorpion = false,
            Mantis = false,
            ["Rhino Beetle"] = false,
            Ladybug = false,
        },
    },

    ant = {
        enabled = false, -- play the Ant Challenge when an Ant Pass is owned
        antpass = false, -- buy an Ant Pass (Tickets) at the Ant Pass Dispenser when there is none
    },

    stickbug = {
        enabled = false, -- Stick Bug Challenge with the free entry; never pays tickets
        loot = true,
    },

    amulet = { -- every roll costs Moon Charms or honey: off, nothing ticked
        moon = false,
        moonstats = {},
        moonneed = 1, -- ticked stats an amulet must have
        star = false,
        startier = "Bronze",
        starstats = {},
        starneed = 1,
        rolldouble = false, -- Supreme, with over 500 billion honey: answer the game's question with Yes
        maxrolls = 3, -- per start
    },

    autoquest = {
        enabled = false,
        npcs = {
            ["Black Bear"] = true,
            ["Brown Bear"] = true,
            ["Polar Bear"] = true,
        },
        -- Quest farming (Atlas autoquest.pollen/goo/mobs/... task switches)
        farm = false, -- farm what the active quests ask for
        pollen = true, -- "Collect Pollen" tasks
        goo = true, -- "Collect Goo" tasks
        goomethod = "Passive", -- how Collect Goo tasks are finished: "Passive" (farm normally, rely on gummy gear and bees) or "Gumdrops" (drop Gumdrops while the quest needs goo)
        mobs = true, -- "Defeat Monsters" tasks (farm the field they spawn in)
        tokens = true, -- "Collect Tokens" tasks with a field
        memorymatch = true, -- "Match Pairs" tasks
        puffshrooms = true, -- Puffshroom tasks
        ants = false, -- "Farm Ants": a quest task for the Ant Field sends the character to the Ant Challenge platform
        whitefield = "Auto", -- field for white pollen tasks ("Auto" = best for bee count)
        redfield = "Auto",
        bluefield = "Auto",
        ragetokens = false,
        blooms = false,
        windshrine = false,
        useitems = false, -- "Use Items" tasks: uses them up (hotbar items such as Cloud Vials)
        feedbees = false, -- quests that want bees fed or raised to a level: uses up Treats and fruit (Features/Quests/QuestFeeding.lua)
        treatlimit = 0, -- ...and buys missing Treats for this much honey per task at most
        treatspent = {}, -- "quest/task" -> honey this account has spent of it
        oldtool = false, -- wear questtool while a quest's field is farmed
        questtool = "None",
        dupedtokens = false, -- "Duped Ability" tasks: farm duped tokens (needs a Digital Bee)
    },

    progression = {
        enabled = false, -- Auto Progression: buy the route in order
        route = {}, -- Atlas route format, stored as Atlas toys.route (empty = Data.DefaultRoute); import/export in the Quests tab
        equip = true, -- put on a bought collector or accessory when it is an upgrade for its slot
        nobasic = true, -- a Royal Jelly on every plain Basic Bee (bought when the honey is there)
        giftedbasic = true, -- from 20B honey, roll one cell until it holds a Gifted Basic Bee
        giftedbasicbees = 35, -- ...with at least this many bees
        keephoney = 0, -- never spend below this much honey
        skipworse = true, -- do not buy gear that is no better than what is worn
        cheapest = true, -- the cheapest open item next, whatever its place in the route
        bestfield = false, -- unused: became autofarm.fieldchoice, a saved one is taken over
        fieldcolor = "Any", -- unused (see bestfield)
        interval = 20, -- seconds between purchase checks
        preset = "Balanced", -- the preset or saved route loaded last (its name only)
        saved = {}, -- the player's own routes: name -> route
        openstep = 0, -- the step open in the route editor (0 = the overview)
        buildhive = true, -- the Hive builder follows the route's hive stages (within hive.rjbudget)
        grind = false, -- farm the fields and dispensers that give what the next item is short of
        blendermessages = false, -- show a message when the Blender takes, finishes or refuses an order
        buyjelly = false, -- buy the Royal Jelly the goal's crafting lacks (Features/Progression/JellyShop.lua)
        jellylimit = 1e9, -- ...for this much honey at most, on each account
        jellyspent = 0, -- what this account has spent of it
        buytickets = false, -- buy what an item still lacks for tickets: Stingers, Magic Beans (Features/Progression/TicketShop.lua)
        ticketlimit = 50, -- ...for so many tickets at most, on each account
        ticketspent = 0, -- what this account has spent of them
    },

    puffshrooms = {
        enabled = false,
        rarities = { Common = true, Rare = true, Epic = true, Legendary = true, Mythic = true },
        minlevel = 1,
        maxlevel = 50,
        highlvlpriority = true, -- go for the highest level first
        priorityfield = "None", -- prefer puffshrooms in this field
        blacklist = {}, -- fields to ignore
        maxtime = 5, -- minutes per puffshroom
    },

    memorymatch = {
        enabled = false,
        basic = true,
        mega = true,
        night = false,
        extreme = false,
        winter = false,
    },

    rbc = {
        enabled = false, -- fight during a Robo Bear Challenge
        autostart = false, -- talk to Robo Bear to start one (needs a Robo Pass)
        startinterval = 10, -- minutes between start attempts
        goldcogs = true,
        cogs = true,
        cogturrets = true,
        megamech = true,
        mech = true,
        farmidle = true, -- collect tokens when no target mob is alive
        usemask = false,
        mask = "Demon Mask",
        usetool = false,
        tool = "",
        trackmobs = false, -- go after challenge mobs the game keeps as flying entities
        preset = "None", -- "Red" / "Blue" / "White": that colour's mask and collector below
        redmask = "None",
        redtool = "",
        bluemask = "None",
        bluetool = "",
        whitemask = "None",
        whitetool = "",
        upgradesenabled = false,
        upgrades = "", -- names, comma separated, in priority order
        materialsenabled = false,
        materials = "",
    },

    planters = {
        enabled = false,
        method = "Manual", -- "Manual": each slot's field. "Nectar": the nectar running out
        nectars = {}, -- nectars to keep up with "Nectar" (none chosen = all)
        quests = false, -- plant where a quest task asks first
        cycles = 1, -- after each harvest a slot goes on to its next planter and field (1 = always the same)
        slot1 = { enabled = true, planter = "Paper Planter", field = "Sunflower Field", hours = 1, planter2 = "Same", field2 = "Same", planter3 = "Same", field3 = "Same" },
        slot2 = { enabled = false, planter = "Plastic Planter", field = "Dandelion Field", hours = 1, planter2 = "Same", field2 = "Same", planter3 = "Same", field3 = "Same" },
        slot3 = { enabled = false, planter = "Candy Planter", field = "Strawberry Field", hours = 1, planter2 = "Same", field2 = "Same", planter3 = "Same", field3 = "Same" },
    },

    toys = {
        enabled = true, -- master switch for dispensers, toys and boosters
        list = {}, -- the toys to use; Atlas has one toggle per toy
        onlyneeded = true, -- with Auto Progression, skip dispensers the route has no use for
        usebooster = false, -- also use field boosters
        boosters = {
            ["Blue Field Booster"] = true,
            ["Red Field Booster"] = true,
            ["Field Booster"] = true,
        },
        stickerstacker = false,
        stackselect = "Tickets", -- or "Stickers"
        stackstickers = {}, -- the stickers that may be used up on the stack
        stackinterval = 30, -- minutes
        autodelete = false, -- delete the stickers of deletestickers, for good
        deletestickers = {},
        deletekeep = 1, -- of each kind
        farmboosted = false, -- farm a field while it has a boost of yours
        boosterblacklist = {}, -- fields where a boost is ignored
        nectarcondenser = false, -- 12 h of a nectar buff -> a vial
        nectars = {}, -- the nectars it may take
        dappershop = false, -- buy the ticked planters in Dapper Bear's shop
        dapperitems = {},
        windshrine = false,
        windshrineitem = "Cloud Vial",
        windshrineamount = 1,
        windshrineinterval = 60, -- minutes
    },

    items = {
        autouse = false,
        list = {},
        interval = 60, -- seconds between uses of each selected item
    },

    hive = {
        autoclaim = true,
        buyslots = false,
        hatch = false,
        hatchegg = "Basic",
        roller = false, -- Auto Royal Jelly / Auto Gifted Basic
        rollermode = "Royal Jelly",
        cellx = 1,
        celly = 1,
        targets = { ["Any Legendary"] = true, ["Any Mythic"] = true },
        requiregifted = false,
        maxuses = 25,
        mutate = false, -- feed the bee in cellx, celly until it has a mutation of `mutations`
        mutatefood = "Bitterberry",
        mutations = {},
        bqdelete = false, -- delete stored beequips of bqdeletetypes below bqdeletebelow % potential, for good
        bqdeletetypes = {},
        bqdeletebelow = 40,
        bqbuy = false, -- buy beequips of bqbuytypes in Dapper Bear's shop
        bqbuytypes = {},
        bqbuyquality = 60, -- ...from this potential (%)
        -- Hive tab: the plan and Auto Build Hive (ToT Hub)
        planmode = "Cell Pattern", -- "Cell Pattern" or "Bee Counts"
        plancells = {}, -- { ["x,y"] = "PreciseBee" }: the bee wanted in a cell
        strict = false, -- Follow Exact Positions: a cell pattern is followed cell by cell (off: only in numbers, within the pattern's cells)
        planedits = {}, -- { ["x,y"] = true }: cells the player changed on the grid (shown yellow until built)
        plancounts = {}, -- { PreciseBee = 13 }: how many of a bee are wanted (kept in step with plancells)
        saved = {}, -- the player's own hives: name -> { ["x,y"] = "PreciseBee" }
        savedname = "", -- the one loaded or saved last
        ghost = false, -- Show Plan On My Hive
        hidefaces = false, -- Hive Editor: only the new bees have a face
        comp = "Choose a comp", -- the comp last loaded in the Hive tab's Comps section (Game/HiveComps); loading never starts building
        autobuild = false, -- Auto Build Hive
        rjbudget = 0, -- the most Royal Jelly Auto Build may use in total
        rjused = 0, -- Royal Jelly used by Auto Build so far
        buyrj = false, -- buy Royal Jelly when it runs out (only if the game sells it for in-game currency)
        buybasic = true, -- buy Basic eggs for honey when it needs one
        protect = "Epic", -- bees of this rarity or higher are never replaced (Epic keeps Epic, Legendary and Mythic bees safe)
    },

    misc = {
        antiafk = true,
        anonymous = false, -- the names of the player's accounts are not shown, neither in the game nor in the window
        disablepopups = false, -- PlayerSettingsEvent "PollenPopUps" off
        hideparticles = false,
        safetriggers = false, -- disable dangerous touch triggers (Atlas native helper)
        autorejoin = false,
        codes = "",
        settingsbefore = {}, -- the account's own: its game settings before Game/GameSettings changed them
    },

    vars = {
        movement = "Tween", -- travel between places: Tween / Walk
        tweenspeed = 1, -- Atlas's 1-12 scale (x10 studs/s): new players start at the slowest; above 8 is not recommended
        walkspeedenabled = true,
        walkspeed = 40, -- at least: what the game gives (gear, Haste) counts when it is more
        dynamicwalkspeed = false, -- ToT Hub: walk speed = the game's BASE speed (no buffs) x dynamicwalkspeedmult, never below the game's own current speed
        dynamicwalkspeedmult = 1.5, -- 1x - 2x (2x is the speed of a full Haste)
        precisespeedbonus = 0, -- % over the game's own walk speed allowed while a Precise target is up (ToT Hub)
        walkglide = true, -- ToT Hub: Walk opens the glider on the way down when that is faster
        jumpenabled = false,
        jumppower = 70,
    },

    webhook = {
        enabled = false,
        url = "",
        interval = 30, -- minutes
        pinguser = false,
        userid = "",
        items = false, -- the Send switches (Features/Webhook/Report.lua)
        planters = false,
        nectars = false,
        stickers = false,
        dappershop = false,
        drives = false,
        balloon = false,
        graph = false,
        questdone = false,
    },

    special = {
        lite = false, -- Lite Mode: reversible heavy optimisation
        fpslimit = 0, -- frames a second at most; 0 = no limit
    },
    ui = {
        togglekey = "RightShift",
        theme = "ToT",
        animatedbg = true, -- ToT Hub: moving theme backgrounds (off = still picture)
        mobilebutton = true,
        ministatus = true, -- the running task beside the toggle button while the window is hidden
        toggleicon = "ToT Hub", -- toggle button picture: a name from UI/IconThemes ("Windy Bee" ...)
        notifications = true,
        scale = 100, -- %
        width = 790, -- window size in pixels, Atlas's size (resize from the bottom-right corner)
        height = 420,
        debuglog = false,
        console = false, -- show the floating ToT Hub Console window
        showmissing = true, -- show Atlas features ToT Hub lacks, marked "!"
        stopkey = "None", -- key that flips Stop Everything
        folders = {}, -- folders you opened or closed: { ["Tab/Folder"] = "open" | "closed" }
        windowplace = {}, -- where you dragged the window: { x scale, x px, y scale, y px }
        buttonspot = {}, -- the same for the toggle button (buttonplace until 2026-12-24: old places were at the top, under things)
    },

    sprouts = {
        enabled = false, -- Atlas "Farm Sprouts"
        fields = {}, -- ToT Hub "Allowed Fields" (none ticked = all)
        rarities = {}, -- ToT Hub "Sprout Rarity" (none ticked = all)
        collect = true, -- ToT Hub "Collect Tokens": farm 20s more for the loot
        plant = false, -- Atlas "Auto Plant Sprouts" (Magic Bean in Farming > Field)
        plantday = false, -- Atlas "Plant During Day Only"
        plantnight = false, -- Atlas "Plant During Night Only"
        amount = 0, -- Atlas "Amount To Plant" (0 = not set; Atlas writes false)
        left = 0, -- Atlas "Amount Left"
    },

    follow = {
        enabled = false, -- Atlas "Follow Player" (Farming tab)
        player = "", -- name of the player to follow
        blacklist = {}, -- fields where that player is not followed
        distance = 8, -- studs to keep from the player
    },

    -- Settings > Risky (Features/Farming/FastTween.lua): flights at 300 studs/s.
    -- Atlas calls these detected: they can get the player kicked.
    detected = {
        alone = false, -- fly to them with Autofarm off too, in the field you stand in
        fastshowertween = false,
        fastcoconuttween = false,
        fastraretween = false,
        rares = {}, -- Rares List: { [item name or "Sticker"] = true }
    },

    antilag = {
        enabled = false, -- Atlas "Anti Lag": low graphics, no shadows / fog
        hidetokens = false, -- Atlas "Hide Tokens"
        hidebees = false, -- Atlas "Hide Bees"
        hideflowers = false, -- Atlas "Hide Flowers"
        hideballoons = false, -- Atlas "Destroy Balloons" (hidden, not destroyed)
        hidedecorations = false, -- Atlas "Destroy Decorations" (hidden, not destroyed)
        textures = false, -- Atlas "Destroy Textures" (antilag.textures)
        hidemarks = false, -- Atlas "stations": destroy mark towers and rings (permanent until rejoin)
        hideprecisetargets = false, -- ToT Hub: draw the Precise bee's crosshair targets invisible (until rejoin)
        hidefuzz = false, -- ToT Hub: destroy fuzz bombs (permanent until rejoin)
        hideduped = false, -- Atlas "Hide Duped Tokens": duped tokens drawn invisible (until rejoin)
        hideprecise = false, -- Atlas "precise": Precise marks are not drawn
        honeystorm = false, -- ToT Hub: no fog, and no honey tokens while a Honeystorm runs
        removehoney = false, -- ToT Hub: plain honey tokens are never drawn
        disable3d = false, -- Atlas "Disable 3D Rendering"
        hideplayers = false, -- Atlas "Hide Other Players"
        hidebssui = false, -- Atlas "Hide BSS UI"
    },
}
