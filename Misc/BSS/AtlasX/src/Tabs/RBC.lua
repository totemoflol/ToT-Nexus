--[[
    Tabs/RBC.lua
    Robo Bear Challenge (Atlas "RBC" tab). There is no screenshot of it, so
    the Atlas controls come from Atlas's rbc.* config keys and handlers
    ("Auto RBC Mask", "Auto RBC Tool", "Track Mobs", rbc.preset,
    rbc.redmask). " !" marks Atlas features Atlas X does not have yet.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Data = require("Game/Data")
local RoboChallenge = require("Features/Combat/RoboChallenge")

return function(window)
    local tab = window:AddTab({ Name = "RBC", Split = true })

    local challenge = tab:AddSection("Robo Bear Challenge")
    challenge:AddSwitch({ Text = "Auto RBC", Flag = "rbc.enabled", Tooltip = "Fight the challenge mobs while a Robo Bear Challenge runs" })
    challenge:AddSwitch({ Text = "Auto Start", Flag = "rbc.autostart", Tooltip = "Talk to Robo Bear to start a challenge (needs a Robo Pass)" })
    challenge:AddSlider({ Text = "Start Attempt Every", Flag = "rbc.startinterval", Min = 1, Max = 60, Suffix = "m" })
    challenge:AddSwitch({ Text = "Collect When No Mobs", Flag = "rbc.farmidle" })
    challenge:AddMissing("Switch", "Track Mobs")
    challenge:AddMissing("Dropdown", "RBC Preset")
    local status = challenge:AddLabel({ Text = RoboChallenge.status(), Sub = true })
    tab:Loop("ui.rbc", 2, function()
        status:Set(RoboChallenge.status())
    end)

    local mobs = tab:AddSection("Targets")
    mobs:AddSwitch({ Text = "Gold Cogmowers", Flag = "rbc.goldcogs" })
    mobs:AddSwitch({ Text = "Cogmowers", Flag = "rbc.cogs" })
    mobs:AddSwitch({ Text = "Cogturrets", Flag = "rbc.cogturrets" })
    mobs:AddSwitch({ Text = "Mega Mechsquitos", Flag = "rbc.megamech" })
    mobs:AddSwitch({ Text = "Mechsquitos", Flag = "rbc.mech" })

    local gear = tab:AddSection("Gear", true)
    gear:AddSwitch({ Text = "Auto RBC Mask", Flag = "rbc.usemask", Tooltip = "Wear this mask during the challenge (Convert > Default mask afterwards)" })
    gear:AddDropdown({ Text = "Mask", Flag = "rbc.mask", Options = Data.Masks })
    gear:AddMissing("Switch", "Red Mask")
    gear:AddSwitch({ Text = "Auto RBC Tool", Flag = "rbc.usetool" })
    gear:AddTextbox({ Text = "Collector", Flag = "rbc.tool", Placeholder = "e.g. Porcelain Dipper", Wide = true })

    local shop = tab:AddSection("Upgrades & Materials", true)
    shop:AddSwitch({ Text = "Auto Buy Upgrades", Flag = "rbc.upgradesenabled" })
    shop:AddTextbox({ Text = "Upgrades", Flag = "rbc.upgrades", Placeholder = "comma separated, best first", Wide = true })
    shop:AddSwitch({ Text = "Auto Use Materials", Flag = "rbc.materialsenabled" })
    shop:AddTextbox({ Text = "Materials", Flag = "rbc.materials", Placeholder = "comma separated, best first", Wide = true })
    shop:AddLabel({
        Text = "Type the names exactly as the game shows them on the upgrade and material buttons. The first name found on screen is picked.",
        Sub = true,
    })

    -- Atlas warned when a list switch was turned on with nothing selected.
    window.Maid:Give(Config.onChanged("rbc.upgradesenabled", function(enabled)
        if enabled and #RoboChallenge.parseList(Config.get("rbc.upgrades")) == 0 then
            window:Notify("Auto Buy Upgrades", "No upgrades selected")
        end
    end))
    window.Maid:Give(Config.onChanged("rbc.materialsenabled", function(enabled)
        if enabled and #RoboChallenge.parseList(Config.get("rbc.materials")) == 0 then
            window:Notify("Auto Use Materials", "No materials selected")
        end
    end))

    return tab
end
