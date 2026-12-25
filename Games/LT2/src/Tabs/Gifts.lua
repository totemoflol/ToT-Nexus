--[[
    Tabs/Gifts.lua
    left   Ball Opener (one row; range, what to open and how fast in its mini window)
    right  Anti AFK
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Gifts = require("Game/Gifts")
local Opener = require("Features/Opener")

return function(window)
    local tab = window:AddTab({ Name = "Gifts", Split = true })

    local open = tab:AddCard("Gifts")
    open:AddFeature({
        Text = "Ball Opener",
        Flag = "opener.enabled",
        Tooltip = "Opens your gifts (white by default, teal or all in its settings) within the range as fast as the game takes it, and then the box each one turns into, so the ball comes out. A gift the game cannot open yet is watched and pressed the moment it can",
        Detail = function()
            local stats = Opener.stats
            return ("%d studs, %d ready, %d opened"):format(Config.get("opener.range"), stats.ready, stats.giftsOpened)
        end,
        Settings = function(page)
            page:AddSlider({ Text = "Range", Flag = "opener.range", Min = 4, Max = 150, Step = 1, Suffix = " studs", Tooltip = "How far round you gifts are opened. The game's own reach is 9 studs; whether it takes presses from farther is not known" })
            page:AddSwitch({ Text = "Show Range", Flag = "opener.showrange", Tooltip = "A sphere round you the size of the range, and an outline on every gift inside: green = can be opened now, white = waiting, yellow = a box to open" })
            page:AddSlider({ Text = "Sends Per Second", Flag = "opener.rate", Min = 10, Max = 200, Step = 10, Tooltip = "All presses together at most. Higher opens a big pile faster; very high can make your connection lag" })
            page:AddSwitch({ Text = "Open The Boxes", Flag = "opener.boxes", Tooltip = "A gift turns into a box; this opens the box too, so the ball comes out" })
            page:AddDropdown({ Text = "Gifts", Options = Gifts.CHOICE_ORDER, Flag = "opener.gifts", Wide = true, Tooltip = "White = Gift of Pearlescence, Teal = the 2020 Teal Gift, All Gifts = every gift of yours in range" })
        end,
    })

    local other = tab:AddCard("Other", true)
    other:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk", Tooltip = "Stops Roblox from removing you after 20 minutes without input" })
end
