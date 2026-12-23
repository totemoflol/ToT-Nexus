--[[
    Tabs/Autopilot.lua
    Every setting of the autopilot.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")

return function(window)
    local tab = window:AddTab({ Name = "Autopilot", Split = true })

    local run = tab:AddSection("Running")
    run:AddSwitch({ Text = "Auto Run", Flag = "auto.run", Tooltip = "Runs the course of the room that pays most, again and again. Touch the stick and you have the character back for a few seconds" })
    run:AddChoice({ Text = "Style", Options = { "Tween", "Walk" }, Flag = "auto.style" })
    local speed = run:AddSlider({
        Text = "Tween Speed",
        Flag = "auto.speed",
        Min = 20,
        Max = 80,
        Step = 5,
        Suffix = " studs/s",
        Tooltip = "A faster run makes every clone of the room faster too. However high this is, a run stays slower than every time on the room's global board",
    })
    run:AddDropdown({
        Text = "Room",
        Flag = "auto.room",
        Options = { "Best", "Room 1", "Room 2", "Room 3", "Room 4", "Room 5", "Room 6", "Room 7", "Room 8" },
        Wide = true,
        Tooltip = "Best runs the room that pays most, and any new room once. A room you choose is used as soon as it is unlocked",
    })
    window.Maid:Give(Config.watch("auto.style", function(style)
        run:SetShown(speed.Frame, style == "Tween")
    end))
    run:AddLabel({ Text = "Tween glides along the course it worked out. Walk really runs and jumps it, at your own speed", Sub = true })

    local spend = tab:AddSection("Buying", true)
    spend:AddSwitch({ Text = "Auto Upgrade", Flag = "auto.upgrade", Tooltip = "Buys the upgrade that pays itself back soonest. With Auto Run on it also travels to other rooms for it" })
    spend:AddSwitch({ Text = "Unlock Rooms", Flag = "auto.unlock", Tooltip = "Saves up for the next room when that is worth it. Needs Auto Upgrade" })
    spend:AddSwitch({ Text = "Change Terrain", Flag = "auto.terrain", Tooltip = "Also buys Change Terrain, which rebuilds the course. The way is worked out again afterwards" })

    local gear = tab:AddSection("Chests And Gear", true)
    gear:AddSwitch({ Text = "Wear Best Gear", Flag = "auto.gear", Tooltip = "Puts on the rarest piece of each kind" })
    gear:AddSwitch({ Text = "Open Chests", Flag = "auto.chests", Tooltip = "Pays coins for the chest you carry. A chest costs 1 to 10 minutes of what your clones earn" })
    gear:AddSlider({ Text = "Chest May Cost", Flag = "auto.chestshare", Min = 5, Max = 50, Step = 5, Suffix = "%", Tooltip = "Share of your coins a chest may cost at most" })

    local rest = tab:AddSection("Other")
    rest:AddSwitch({ Text = "Claim Rewards", Flag = "auto.claims", Tooltip = "Daily and offline rewards" })
    rest:AddSwitch({ Text = "Anti AFK", Flag = "auto.afk", Tooltip = "Stops the game and Roblox from removing you for standing still" })
end
