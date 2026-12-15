--[[
    Tabs/Combat.lua
    Atlas's Combat tab. Folder order and the open folders (Combat, Boss
    Timers) are from screenshots of Atlas v1.0; closed folders are filled
    from Atlas's combat.* / ant.* / stickbug.* config keys and handlers.
    " !" marks Atlas features Atlas X does not have yet.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Bugs = require("Game/Bugs")
local Bosses = require("Game/Bosses")

return function(window)
    local tab = window:AddTab({ Name = "Combat", Split = true })

    -- Left column ------------------------------------------------------------
    -- [Atlas shot] in this order
    local combat = tab:AddSection("Combat")
    combat:AddSwitch({ Text = "Auto Demon Mask", Flag = "combat.demonmask", Tooltip = "Wear the Demon Mask while fighting" })
    combat:AddModal({ Text = "Demon Mask Whitelist", Flag = "combat.dmwhitelist", Options = { "Commando Chick", "Coconut Crab", "Tunnel Bear", "King Beetle", "Stump Snail" }, Tooltip = "Bosses to wear the Demon Mask for (none ticked = all)" })
    combat:AddSwitch({ Text = "Auto Stingers", Flag = "combat.stingers", Tooltip = "Use a Stinger on Vicious Bees" })
    combat:AddMissing("Dropdown", "Stingers Whitelist")
    combat:AddMissing("Switch", "Auto Star Saw")
    combat:AddMissing("Dropdown", "Star Saw Whitelist")

    -- Features/Combat/BossKiller.lua: fights a boss when its timer says it is up
    local bosses = tab:AddSection("Bosses", false, true)
    bosses:AddSwitch({ Text = "Kill King Beetle", Flag = "combat.killkingbeetle" })
    bosses:AddSwitch({ Text = "Kill Tunnel Bear", Flag = "combat.killtunnelbear" })

    local monsters = tab:AddSection("Monsters", false, true)
    monsters:AddSwitch({ Text = "Avoid Mobs", Flag = "combat.avoidmobs", Tooltip = "Jump when a chasing monster gets close" })

    -- Bug Run: strongest bugs first, each with the time until it spawns
    -- (Game/Bugs.lua reads the spawner timers like the boss timers).
    local bugs = tab:AddSection("Bug Run", false, true)
    bugs:AddSwitch({ Text = "Bug Run", Flag = "combat.bugrun", Tooltip = "Goes to the switched-on bugs when they spawn and fights until they are dead" })
    local bugSwitches = {}
    for _, typeName in ipairs(Bugs.Types) do
        bugSwitches[typeName] = bugs:AddSwitch({ Text = typeName, Flag = "combat.bugtypes." .. typeName, Detail = true })
    end
    tab:Loop("ui.bugtimers", 1, function()
        for typeName, switch in pairs(bugSwitches) do
            switch:SetDetail((Bugs.status(typeName)))
        end
    end)

    local vicious = tab:AddSection("Vicious Bee", false, true)
    vicious:AddSwitch({ Text = "Kill Vicious Bee", Flag = "combat.killvicious" })
    vicious:AddSlider({ Text = "Min Level", Flag = "combat.viciousmin", Min = 1, Max = 12 })
    vicious:AddSlider({ Text = "Max Level", Flag = "combat.viciousmax", Min = 1, Max = 12 })
    vicious:AddMissing("Switch", "Gifted Vicious Only")
    vicious:AddMissing("Switch", "Donate Vials")

    local crab = tab:AddSection("Coconut Crab", false, true)
    crab:AddSwitch({ Text = "Kill Coconut Crab", Flag = "combat.killcrab" })
    crab:AddDropdown({ Text = "Kill Method", Flag = "combat.crabmethod", Options = { "Walk", "Tween" }, Tooltip = "Walk: fight on the field. Tween: fly above the field and stand on an invisible platform the crab cannot reach while the bees fight it (the platform height is a best guess, not confirmed; if it does not work the next fight is on foot)" })

    local mondo = tab:AddSection("Mondo Chick", false, true, { Missing = true })
    mondo:AddMissing("Switch", "Kill Mondo Chick")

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

    local ants = tab:AddSection("Ant Challenge", true, true, { Missing = true })
    ants:AddMissing("Switch", "Auto Ant Challenge")
    ants:AddMissing("Switch", "Use Ant Pass")

    local snail = tab:AddSection("Stump Snail", true, true)
    snail:AddSwitch({ Text = "Kill Stump Snail", Flag = "combat.snail" })

    local commando = tab:AddSection("Commando Chick", true, true)
    commando:AddSwitch({ Text = "Kill Commando Chick", Flag = "combat.killcommando" })
    commando:AddMissing("Dropdown", "Commando Method")
    commando:AddMissing("Switch", "Help Others")
    commando:AddMissing("Switch", "Use Shell")

    local stickbug = tab:AddSection("Stick Bug Challenge", true, true, { Missing = true })
    stickbug:AddMissing("Switch", "Auto Stick Bug")
    stickbug:AddMissing("Switch", "Collect Loot")

    return tab
end
