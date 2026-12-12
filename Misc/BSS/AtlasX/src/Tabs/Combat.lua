--[[
    Tabs/Combat.lua
    Atlas's Combat tab. Folder order and the open folders (Combat, Boss
    Timers) are from screenshots of Atlas v1.0; closed folders are filled
    from Atlas's combat.* / ant.* / stickbug.* config keys and handlers.
    " !" marks Atlas features Atlas X does not have yet.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local BugRun = require("Features/Combat/BugRun")
local Bosses = require("Game/Bosses")

return function(window)
    local tab = window:AddTab({ Name = "Combat", Icon = "C", Split = true })

    -- Left column ------------------------------------------------------------
    -- [Atlas shot] in this order
    local combat = tab:AddSection("Combat")
    combat:AddSwitch({ Text = "Auto Demon Mask", Flag = "combat.demonmask", Tooltip = "Wear the Demon Mask while fighting" })
    combat:AddMissing("Dropdown", "Demon Mask Whitelist")
    combat:AddSwitch({ Text = "Auto Stingers", Flag = "combat.stingers", Tooltip = "Use a Stinger on Vicious Bees" })
    combat:AddMissing("Dropdown", "Stingers Whitelist")
    combat:AddMissing("Switch", "Auto Star Saw")
    combat:AddMissing("Dropdown", "Star Saw Whitelist")

    local bosses = tab:AddSection("Bosses", false, true, { Missing = true })
    bosses:AddMissing("Switch", "Kill King Beetle")
    bosses:AddMissing("Switch", "Kill Tunnel Bear")

    local monsters = tab:AddSection("Monsters", false, true)
    monsters:AddSwitch({ Text = "Avoid Mobs", Flag = "combat.avoidmobs", Tooltip = "Jump when a chasing monster gets close" })
    -- Atlas X: timed visits to the bug fields
    monsters:AddSwitch({ Text = "Bug Run", Flag = "combat.bugrun", Tooltip = "Visit bug fields so your bees kill the bugs" })
    monsters:AddModal({ Text = "Bug Run Fields", Flag = "combat.bugrunfields", Options = Data.BugFields })
    monsters:AddSlider({ Text = "Bug Run Every", Flag = "combat.bugruninterval", Min = 1, Max = 30, Suffix = "m" })
    monsters:AddSlider({ Text = "Max Time Per Field", Flag = "combat.bugrunwait", Min = 3, Max = 60, Suffix = "s" })
    monsters:AddButton({
        Text = "Run Now",
        Callback = function()
            BugRun.runNow()
            window:Notify("Bug Run", "Bug run queued (needs Bug Run enabled)")
        end,
    })

    local vicious = tab:AddSection("Vicious Bee", false, true)
    vicious:AddSwitch({ Text = "Kill Vicious Bee", Flag = "combat.killvicious" })
    vicious:AddSlider({ Text = "Min Level", Flag = "combat.viciousmin", Min = 1, Max = 12 })
    vicious:AddSlider({ Text = "Max Level", Flag = "combat.viciousmax", Min = 1, Max = 12 })
    vicious:AddMissing("Switch", "Gifted Vicious Only")
    vicious:AddMissing("Switch", "Donate Vials")

    local crab = tab:AddSection("Coconut Crab", false, true, { Missing = true })
    crab:AddMissing("Switch", "Kill Coconut Crab")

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

    local snail = tab:AddSection("Stump Snail", true, true, { Missing = true })
    snail:AddMissing("Switch", "Kill Stump Snail")

    local commando = tab:AddSection("Commando Chick", true, true, { Missing = true })
    commando:AddMissing("Switch", "Kill Commando Chick")
    commando:AddMissing("Dropdown", "Commando Method")
    commando:AddMissing("Switch", "Help Others")
    commando:AddMissing("Switch", "Use Shell")

    local stickbug = tab:AddSection("Stick Bug Challenge", true, true, { Missing = true })
    stickbug:AddMissing("Switch", "Auto Stick Bug")
    stickbug:AddMissing("Switch", "Collect Loot")

    return tab
end
