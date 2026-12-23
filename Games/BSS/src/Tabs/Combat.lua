--[[
    Tabs/Combat.lua
    Atlas's Combat tab. Folder order and the open folders (Combat, Boss
    Timers) are from screenshots of Atlas v1.0; closed folders are filled
    from Atlas's combat.* / ant.* / stickbug.* config keys and handlers.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bugs = require("Game/Bugs")
local Bosses = require("Game/Bosses")
local Config = require("Configuration/ConfigManager")
local Hive = require("Game/Hive")
local FightItems = require("Features/Combat/FightItems")
local StickBug = require("Features/Combat/StickBug")

return function(window)
    local tab = window:AddTab({ Name = "Combat", Split = true })

    -- Left column ------------------------------------------------------------
    -- [Atlas shot] in this order
    local combat = tab:AddSection("Gear In Fights")
    combat:AddSwitch({ Text = "Wear Demon Mask", Flag = "combat.demonmask", Tooltip = "Wear the Demon Mask while fighting" })
    combat:AddModal({ Text = "Demon Mask Fights", Flag = "combat.dmwhitelist", Options = { "Commando Chick", "Coconut Crab", "Tunnel Bear", "King Beetle", "Stump Snail" }, Tooltip = "Bosses to wear the Demon Mask for (none ticked = all)" })
    combat:AddSwitch({ Text = "Use Stingers", Flag = "combat.stingers", Tooltip = "Use a Stinger (x1.5 bee attack for 30 s) every 30 s during the fights ticked in Stinger Fights" })
    combat:AddModal({ Text = "Stinger Fights", Flag = "combat.wlstingers", Options = FightItems.FIGHTS, Tooltip = "Fights where Use Stingers is used (none ticked = none)" })
    combat:AddSwitch({ Text = "Use Star Saw", Flag = "combat.starsaw", Tooltip = "Keep using Stingers so every third one summons the Star Saw (a Star Amulet ability): in the fights ticked in Star Saw Fights, and while a Star Aura runs" })
    combat:AddModal({ Text = "Star Saw Fights", Flag = "combat.wlstarsaw", Options = FightItems.FIGHTS, Tooltip = "Fights where Use Star Saw is used (none ticked = only while a Star Aura runs)" })

    -- Features/Combat/BossKiller.lua: fights a boss when its timer says it is up
    local bosses = tab:AddSection("Bosses", false, true)
    bosses:AddSwitch({ Text = "Kill King Beetle", Flag = "combat.killkingbeetle" })
    bosses:AddSwitch({ Text = "Kill Tunnel Bear", Flag = "combat.killtunnelbear" })

    -- Monsters: the field mobs, weakest first (Features/Combat/BugRun.lua hunts the switched-on
    -- ones). Beside each: how many of its spawners are ready, the time left, or the bees needed.
    local monsters = tab:AddSection("Monsters", false, false)
    monsters:AddSwitch({ Text = "Fight Field Mobs", Flag = "combat.avoidmobs", Tooltip = "A bug in the field: the character flies to the middle of the field (never into the bug), stands still there and jumps while the bees fight. If it wins, the character flies to a safer field and leaves this one for a while (Farming > Leave Dangerous Fields)" })
    local mobSwitches = {}
    for index = #Bugs.Types, 1, -1 do
        local typeName = Bugs.Types[index]
        mobSwitches[typeName] = monsters:AddSwitch({ Text = "Kill " .. typeName, Flag = "combat.bugtypes." .. typeName, Detail = true })
    end
    local function setAll(value)
        for _, typeName in ipairs(Bugs.Types) do
            Config.set("combat.bugtypes." .. typeName, value)
        end
    end
    local row = monsters:AddRow()
    row:AddButton({
        Text = "All",
        Callback = function()
            setAll(true)
        end,
    })
    row:AddButton({
        Text = "None",
        Callback = function()
            setAll(false)
        end,
    })
    monsters:AddSwitch({ Text = "Collect Drops", Flag = "combat.bugloot", Tooltip = "After killing a mob, pick up the tokens lying where it died" })
    tab:Loop("ui.bugtimers", 1, function()
        local bees = Hive.beeCount()
        for typeName, switch in pairs(mobSwitches) do
            switch:SetDetail((Bugs.status(typeName, bees)))
        end
    end)

    local vicious = tab:AddSection("Vicious Bee", false, true)
    vicious:AddSwitch({ Text = "Kill Vicious Bee", Flag = "combat.killvicious" })
    vicious:AddSlider({ Text = "Min Level", Flag = "combat.viciousmin", Min = 1, Max = 12 })
    vicious:AddSlider({ Text = "Max Level", Flag = "combat.viciousmax", Min = 1, Max = 12 })
    vicious:AddSwitch({ Text = "Only Gifted Ones", Flag = "combat.giftedvicious", Tooltip = "Fight only Gifted Vicious Bees, not the plain ones" })
    vicious:AddSwitch({ Text = "Give Vials To Wind Shrine", Flag = "combat.donatevials", Tooltip = "With 3 or more Cloud Vials, give them all to the Wind Shrine" })

    local crab = tab:AddSection("Coconut Crab", false, true)
    crab:AddSwitch({ Text = "Kill Coconut Crab", Flag = "combat.killcrab" })
    crab:AddDropdown({ Text = "Kill Method", Flag = "combat.crabmethod", Options = { "Walk", "Tween" }, Tooltip = "Tween: fly above the field and stand on an invisible platform where the crab cannot hurt you while the bees fight it (measured: the crab spawns for you there and does no damage). Walk: fight on the field (the crab hurts a lot)." })

    local mondo = tab:AddSection("Mondo Chick", false, true)
    mondo:AddSwitch({ Text = "Kill Mondo Chick", Flag = "combat.killmondochick", Tooltip = "Go to Mountain Top Field when the Mondo Chick is there (25+ bees) and stay out of its attacks until it is dead" })

    -- Right column -----------------------------------------------------------
    -- [Atlas shot] open: one line per boss, a check mark when it is up,
    -- otherwise the time left from the spawner's TimerLabel (Game/Bosses.lua)
    local timers = tab:AddSection("Boss Timers", true)
    local timerLabels = {}
    for _, line in ipairs(Bosses.timers()) do
        timerLabels[line[1]] = timers:AddLabel(line[1] .. ": " .. line[2])
    end
    tab:Loop("ui.bosstimers", 1, function()
        for _, line in ipairs(Bosses.timers()) do
            timerLabels[line[1]]:Set(line[1] .. ": " .. line[2])
        end
    end)

    local windy = tab:AddSection("Windy Bee", true, true)
    windy:AddSwitch({ Text = "Kill Windy Bee", Flag = "combat.killwindy" })
    windy:AddSlider({ Text = "Min Level", Flag = "combat.windymin", Min = 1, Max = 25 })
    windy:AddSlider({ Text = "Max Level", Flag = "combat.windymax", Min = 1, Max = 25 })

    local ants = tab:AddSection("Ant Challenge", true, true)
    ants:AddSwitch({ Text = "Play Ant Challenge", Flag = "ant.enabled", Tooltip = "With an Ant Pass and 20+ bees: start the challenge, plant a sprinkler, farm the Ant Field and dodge the ants" })
    ants:AddSwitch({ Text = "Buy Ant Passes", Flag = "ant.antpass", Tooltip = "With no Ant Pass left, buy one at the Ant Pass Dispenser (costs Tickets)" })

    local snail = tab:AddSection("Stump Snail", true, true)
    snail:AddSwitch({ Text = "Kill Stump Snail", Flag = "combat.snail" })

    local commando = tab:AddSection("Commando Chick", true, true)
    commando:AddSwitch({ Text = "Kill Commando Chick", Flag = "combat.killcommando" })
    commando:AddDropdown({ Text = "Kill Method", Flag = "combat.commandomethod", Options = { "Walk", "Tween" }, Tooltip = "Tween: stand on an invisible platform in its den while the bees fight. Walk: fight on foot" })
    commando:AddSwitch({ Text = "Join Other Fights", Flag = "combat.commandohelp", Tooltip = "Also fight a Commando Chick another player started, while your own timer still counts" })
    commando:AddSwitch({ Text = "Step Back From Shell", Flag = "combat.commandoshell", Tooltip = "Stand aside while it hides in its shell, and come back when it is out" })

    local stickbug = tab:AddSection("Stick Bug Challenge", true, true)
    stickbug:AddSwitch({ Text = "Play Stick Bug", Flag = "stickbug.enabled", Tooltip = "Starts the challenge with the free entry (every 36 hours, never the one for tickets) and fights above the bug. A challenge that is already running is joined" })
    stickbug:AddSwitch({ Text = "Collect Loot", Flag = "stickbug.loot", Tooltip = "Pick up tokens for a few seconds before following the bug to its next field" })
    local stickbugStatus = stickbug:AddLabel({ Text = "Status: -", Sub = true })
    tab:Loop("ui.stickbug", 2, function()
        stickbugStatus:Set("Status: " .. StickBug.status())
    end)

    return tab
end
