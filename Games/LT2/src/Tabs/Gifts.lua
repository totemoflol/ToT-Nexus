--[[
    Tabs/Gifts.lua
    A tab for the season: Gift Opener (one row; range, what to open and how fast in its mini window).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local DiceCleaner = require("Features/DiceCleaner")
local Gifts = require("Game/Gifts")
local Opener = require("Features/Opener")

return function(window)
    local tab = window:AddTab({ Name = "Gifts", Split = true })

    local open = tab:AddCard("Gifts")
    open:AddFeature({
        Text = "Gift Opener",
        Flag = "opener.enabled",
        Tooltip = "Opens your own gifts inside the circle round you, and the box each one turns into. Friends' gifts too with the switch in its settings",
        Detail = function()
            local stats = Opener.stats
            if Config.get("opener.everywhere") and Config.get("opener.enabled") then
                return ("any distance, %d%s left, %d opened"):format(stats.left, stats.left >= Opener.FOCUS_MAX and "+" or "", stats.giftsOpened)
            end
            return ("%d studs, %d targeted, %d opened"):format(Config.get("opener.range"), #Opener.inRange.gifts, stats.giftsOpened)
        end,
        Settings = function(page)
            page:AddSlider({ Text = "Range", Flag = "opener.range", Min = 4, Max = 150, Step = 1, Suffix = " studs", Tooltip = ("The circle's size: gifts this far round you across the ground, up to %d studs above or below, are opened. The game's own reach is %d studs from your head: gifts within it always go first, the rest of the circle after (their markers are faint). Whether the game takes presses from farther is not known"):format(Gifts.HEIGHT, Gifts.REACH) })
            page:AddSwitch({ Text = "Ignore Range", Flag = "opener.everywhere", Tooltip = "Opens every gift of the chosen kind on the whole map, nearest first. If the game does not take it from far away, your character is moved from pile to pile and back at the end. Get out of your vehicle first. Check what is chosen under Gifts: opened gifts do not come back" })
            page:AddSwitch({ Text = "Show Range", Flag = "opener.showrange", Tooltip = "A circle on the ground round you that moves with you, and an outline and a marker on every targeted gift: green = can be opened now, white = waiting, yellow = a box to open. A marker grows for a moment when it is pressed" })
            page:AddSlider({ Text = "Sends Per Second", Flag = "opener.persecond", Min = 10, Max = 500, Step = 10, Tooltip = "All presses together at most. Gifts never pressed go first, repeats after. Higher opens a big pile faster; very high can make your connection lag" })
            page:AddSwitch({ Text = "Smart Pacing", Flag = "opener.smart", Tooltip = "When the game takes your gifts one at a time although all were pressed, it learns that pace and sends one press at a time to it, instead of pressing every gift again and again: those repeats only queue up behind the game or restart its wait. Off = always press all at once" })
            page:AddSwitch({ Text = "Open The Boxes", Flag = "opener.boxes", Tooltip = "A gift turns into a box; this opens the box too, so what is inside comes out" })
            page:AddSwitch({ Text = "Friends' Gifts", Flag = "opener.shared", Tooltip = "Also opens gifts of players in this server who gave you the Interact permission. What comes out is theirs" })
            page:AddDropdown({ Text = "Gifts", Options = Gifts.CHOICE_ORDER, Flag = "opener.gifts", Wide = true, Tooltip = "All Gifts = every gift of yours in the circle" })
        end,
    })

    local dice = tab:AddCard("Dice", true)
    dice:AddSwitch({ Text = "Delete Plain Dice", Flag = "dice.deleteplain", Tooltip = "Deletes dice that are not golden, in the opener's circle. With Ignore Range on also the ones that come out of the opened gifts, wherever they lie. This cannot be undone. Golden dice stay. With Friends' Gifts on, also the dice of players who allow you to grab and delete their things" })
    local line = dice:AddLabel({ Text = "", Sub = true })
    tab:Loop("dice.count", 0.5, function()
        local stats = DiceCleaner.stats
        line:Set(("Deleted %d, golden found %d"):format(stats.deleted, stats.golden))
    end)
end
