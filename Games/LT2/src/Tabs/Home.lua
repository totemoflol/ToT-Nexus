--[[
    Tabs/Home.lua
    The Ball Opener at a glance: gifts in range (openable now / waiting), boxes, what was opened, sends a second.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Opener = require("Features/Opener")
local Widgets = require("UI/Widgets")

return function(window)
    local tab = window:AddTab({ Name = "Home", Split = true })

    local status = tab:AddCard("Ball Opener")
    local now = Widgets.headline(status)
    local tiles = Widgets.tiles(status, { { "Targeted", "Openable", "Boxes" }, { "Gifts Opened", "Boxes Opened", "Gifts / s" } })

    local quick = tab:AddCard("Quick", true)
    quick:AddSwitch({ Text = "Ball Opener", Flag = "opener.enabled", Tooltip = "Opens your gifts within the range (which ones: Gifts tab), then the box each turns into" })
    quick:AddSwitch({ Text = "Show Range", Flag = "opener.showrange" })
    quick:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk" })

    tab:Loop("ui.home", 0.5, function()
        local stats = Opener.stats
        local gifts = #Opener.inRange.gifts
        if not Config.get("opener.enabled") then
            now:Set("Ball Opener is off", "Disabled")
        elseif stats.ready > 0 and stats.reachable == 0 then
            now:Set(("%d gifts can be opened, none within the game's reach (%d studs): walk closer"):format(stats.ready, 9), "Caution")
        elseif stats.ready > 0 then
            local pace = stats.giftPace and Config.get("opener.smart") and (", the game takes one every %.2f s"):format(stats.giftPace) or ""
            now:Set(("Opening %d gifts%s"):format(stats.ready, pace), "Good")
        elseif gifts > 0 then
            now:Set(("%d gifts targeted, waiting until they can be opened"):format(gifts), "Caution")
        else
            now:Set("No gifts of yours in the circle", "Caution")
        end
        tiles:Set("Targeted", tostring(gifts))
        tiles:Set("Openable", tostring(stats.ready))
        tiles:Set("Boxes", tostring(stats.boxes))
        tiles:Set("Gifts Opened", tostring(stats.giftsOpened))
        tiles:Set("Boxes Opened", tostring(stats.boxesOpened))
        tiles:Set("Gifts / s", ("%.1f"):format(stats.giftRate)) -- what the game really took, last 5 s
    end)
end
