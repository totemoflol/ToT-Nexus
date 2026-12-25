--[[
    Tabs/Gifts.lua
    left   Ball Opener (one row; range, what to open and how fast in its mini window), Bring Gifts
    right  Anti AFK
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Gifts = require("Game/Gifts")
local Bring = require("Features/Bring")
local Opener = require("Features/Opener")

return function(window)
    local tab = window:AddTab({ Name = "Gifts", Split = true })

    local open = tab:AddCard("Gifts")
    open:AddFeature({
        Text = "Ball Opener",
        Flag = "opener.enabled",
        Tooltip = "Opens your gifts (white by default, teal or all in its settings) inside the circle round you as fast as the game takes it, and then the box each one turns into the moment it appears, so the ball comes out. A gift the game cannot open yet is watched and pressed the moment it can",
        Detail = function()
            local stats = Opener.stats
            return ("%d studs, %d targeted, %d opened"):format(Config.get("opener.range"), #Opener.inRange.gifts, stats.giftsOpened)
        end,
        Settings = function(page)
            page:AddSlider({ Text = "Range", Flag = "opener.range", Min = 4, Max = 150, Step = 1, Suffix = " studs", Tooltip = ("The circle's size: gifts this far round you across the ground, up to %d studs above or below, are opened. The game's own reach is %d studs from your head: gifts within it always go first, the rest of the circle after (their markers are faint). Whether the game takes presses from farther is not known"):format(Gifts.HEIGHT, Gifts.REACH) })
            page:AddSwitch({ Text = "Floating Counter", Flag = "opener.counter", Tooltip = "While the Ball Opener runs, a small card on the screen (also with the window hidden) shows how many gifts the game takes a second and how many were opened. Drag it anywhere" })
            page:AddSwitch({ Text = "Show Range", Flag = "opener.showrange", Tooltip = "A circle on the ground round you that moves with you, and an outline and a marker on every targeted gift: green = can be opened now, white = waiting, yellow = a box to open. A marker grows for a moment when it is pressed" })
            page:AddSlider({ Text = "Sends Per Second", Flag = "opener.persecond", Min = 10, Max = 500, Step = 10, Tooltip = "All presses together at most. Gifts never pressed go first, repeats after. Higher opens a big pile faster; very high can make your connection lag" })
            page:AddSwitch({ Text = "Smart Pacing", Flag = "opener.smart", Tooltip = "When the game takes your gifts one at a time although all were pressed, it learns that pace and sends one press at a time to it, instead of pressing every gift again and again: those repeats only queue up behind the game or restart its wait. Off = always press all at once" })
            page:AddSwitch({ Text = "Open The Boxes", Flag = "opener.boxes", Tooltip = "A gift turns into a box; this opens the box too, so the ball comes out" })
            page:AddDropdown({ Text = "Gifts", Options = Gifts.CHOICE_ORDER, Flag = "opener.gifts", Wide = true, Tooltip = "White = Gift of Pearlescence, Teal = the 2020 Teal Gift, All Gifts = every gift of yours in range" })
        end,
    })

    open:AddFeature({
        Text = "Bring Gifts",
        Flag = "bring.enabled",
        Tooltip = ("While the Ball Opener runs, keeps openable gifts within the game's reach (%d studs) round you: the game hands a gift to you when it is near, and it is put down beside you. Only gifts that can be opened now are moved; gifts welded to a truck are never touched"):format(Gifts.REACH),
        Detail = function()
            local stats = Bring.stats
            return stats.status ~= "" and stats.status or ("%d brought"):format(stats.brought)
        end,
        Settings = function(page)
            page:AddSlider({ Text = "Keep Within Reach", Flag = "bring.keep", Min = 2, Max = 20, Step = 1, Tooltip = "How many openable gifts it keeps within reach. More waiting there does not open them faster: the game takes them at its own pace" })
            page:AddSwitch({ Text = "Fetch From Afar", Flag = "bring.far", Tooltip = "Also gifts farther than the game hands over (about 14 studs): you are set on a clear spot beside the gift, never near a truck, and back where you stood a moment later. Off = only gifts near you" })
        end,
    })

    local other = tab:AddCard("Other", true)
    other:AddSwitch({ Text = "Anti AFK", Flag = "misc.antiafk", Tooltip = "Stops Roblox from removing you after 20 minutes without input" })
end
