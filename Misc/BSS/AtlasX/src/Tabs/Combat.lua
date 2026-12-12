--[[
    Tabs/Combat.lua
    Laid out like Atlas's Combat tab: masks and stingers, bug runs, Vicious
    Bee and Windy Bee. Puffshrooms are on the Farming tab, as in Atlas.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local BugRun = require("Features/Combat/BugRun")

return function(window)
    local tab = window:AddTab({ Name = "Combat", Icon = "C", Split = true })

    -- [Atlas shot] "Combat" open with the masks and stingers; one closed
    -- folder per monster.
    local combat = tab:AddSection("Combat")
    combat:AddSwitch({ Text = "Avoid Mobs", Flag = "combat.avoidmobs", Tooltip = "Jump when a chasing monster gets close" })
    combat:AddSwitch({ Text = "Auto Demon Mask", Flag = "combat.demonmask", Tooltip = "Wear the Demon Mask while fighting" })
    combat:AddSwitch({ Text = "Auto Stingers", Flag = "combat.stingers", Tooltip = "Use a Stinger on Vicious Bees" })

    local bugs = tab:AddSection("Monsters", false, true)
    bugs:AddSwitch({ Text = "Bug Run", Flag = "combat.bugrun", Tooltip = "Visit bug fields so your bees kill the bugs" })
    bugs:AddModal({ Text = "Fields", Flag = "combat.bugrunfields", Options = Data.BugFields })
    bugs:AddSlider({ Text = "Every", Flag = "combat.bugruninterval", Min = 1, Max = 30, Suffix = "m" })
    bugs:AddSlider({ Text = "Max Time Per Field", Flag = "combat.bugrunwait", Min = 3, Max = 60, Suffix = "s" })
    bugs:AddButton({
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

    local windy = tab:AddSection("Windy Bee", true, true)
    windy:AddSwitch({ Text = "Kill Windy Bee", Flag = "combat.killwindy" })
    windy:AddSlider({ Text = "Min Level", Flag = "combat.windymin", Min = 1, Max = 25 })
    windy:AddSlider({ Text = "Max Level", Flag = "combat.windymax", Min = 1, Max = 25 })

    return tab
end
