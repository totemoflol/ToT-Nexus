--[[
    Tabs/Combat.lua
    Mob avoidance, Vicious/Windy hunting and bug runs.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local BugRun = require("Features/Combat/BugRun")
local Fields = require("Game/Fields")

return function(window)
    local tab = window:AddTab({ Name = "Combat", Icon = "C", Split = true })

    local mobs = tab:AddSection("Monsters")
    mobs:AddSwitch({ Text = "Avoid mobs", Flag = "combat.avoidmobs", Tooltip = "Jump when a chasing monster gets close" })
    mobs:AddSwitch({ Text = "Kill Vicious Bee", Flag = "combat.killvicious" })
    mobs:AddSlider({ Text = "Vicious min level", Flag = "combat.viciousmin", Min = 1, Max = 12 })
    mobs:AddSlider({ Text = "Vicious max level", Flag = "combat.viciousmax", Min = 1, Max = 12 })
    mobs:AddSwitch({ Text = "Kill Windy Bee", Flag = "combat.killwindy" })
    mobs:AddSlider({ Text = "Windy min level", Flag = "combat.windymin", Min = 1, Max = 25 })
    mobs:AddSlider({ Text = "Windy max level", Flag = "combat.windymax", Min = 1, Max = 25 })
    mobs:AddSwitch({ Text = "Use Stinger on Vicious", Flag = "combat.stingers" })
    mobs:AddSwitch({ Text = "Demon Mask while fighting", Flag = "combat.demonmask" })

    local bugs = tab:AddSection("Bug Run", true)
    bugs:AddSwitch({ Text = "Enabled", Flag = "combat.bugrun", Tooltip = "Visit bug fields so your bees kill the bugs" })
    bugs:AddModal({ Text = "Fields", Flag = "combat.bugrunfields", Options = Data.BugFields })
    bugs:AddSlider({ Text = "Every", Flag = "combat.bugruninterval", Min = 1, Max = 30, Suffix = "m" })
    bugs:AddSlider({ Text = "Max time per field", Flag = "combat.bugrunwait", Min = 3, Max = 60, Suffix = "s" })
    bugs:AddButton({
        Text = "Run Now",
        Callback = function()
            BugRun.runNow()
            window:Notify("Bug Run", "Bug run queued (needs Bug Run enabled)")
        end,
    })

    local puffs = tab:AddSection("Puffshrooms", true)
    puffs:AddSwitch({ Text = "Enabled", Flag = "puffshrooms.enabled", Tooltip = "Find puffshrooms and farm them down" })
    puffs:AddModal({ Text = "Rarities", Flag = "puffshrooms.rarities", Options = Data.PuffshroomRarities })
    puffs:AddSlider({ Text = "Min level", Flag = "puffshrooms.minlevel", Min = 1, Max = 50 })
    puffs:AddSlider({ Text = "Max level", Flag = "puffshrooms.maxlevel", Min = 1, Max = 50 })
    puffs:AddSwitch({ Text = "Highest level first", Flag = "puffshrooms.highlvlpriority" })
    puffs:AddDropdown({ Text = "Priority field", Flag = "puffshrooms.priorityfield", Options = Fields.namesWithNone })
    puffs:AddModal({ Text = "Ignore fields", Flag = "puffshrooms.blacklist", Options = Data.Fields })
    puffs:AddSlider({ Text = "Give up after", Flag = "puffshrooms.maxtime", Min = 1, Max = 20, Suffix = "m" })

    return tab
end
