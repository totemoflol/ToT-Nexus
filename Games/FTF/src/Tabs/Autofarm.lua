--[[
    Tabs/Autofarm.lua
    The Autofarm on its own tab (owner, 2026-12-25: it was in the Survivor tab, "cus theres a chance of beast"): one switch
    for whichever side the round gives you. As a survivor it hacks, waits out the beast and escapes; as the beast it
    chases, ties up and freezes (Features/Autofarm.lua). Mode and speed are the same for both.
    left   Autofarm (its settings in the mini window, by side)
    right  Now: the side this round, what it does, this session's counts
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Autofarm = require("Features/Autofarm")
local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")

local Players = game:GetService("Players")

local function side()
    local me = Players.LocalPlayer
    if not Facility.round().active then
        return "Lobby"
    elseif Facility.isBeast(me) then
        return "Beast"
    elseif Facility.inRound(me) then
        return "Survivor"
    end
    return "Not in this round"
end

return function(window)
    local tab = window:AddTab({ Name = "Autofarm", Split = true })

    local farm = tab:AddCard("Autofarm")
    farm:AddFeature({
        Text = "Autofarm",
        Flag = "farm.enabled",
        Tooltip = "Plays your side of every round. Survivor: hacks the computers, answers the timing checks, keeps away from the beast, opens an exit and escapes. Beast: chases the survivors, knocks them down, ties them up and puts them in the freeze pods. Normal walks there by pathfinding, Blatant flies the same way along the corridors",
        Detail = function()
            return ("%s, %s"):format(Config.get("farm.mode"), Autofarm.status)
        end,
        Settings = function(page)
            page:AddChoice({ Text = "Mode", Options = { "Normal", "Blatant" }, Flag = "farm.mode", Tooltip = "Normal walks (pathfinding through windows, vents and doors; the beast cannot use vents). Blatant flies along the same corridors (through doors, windows and vents without stopping). Also used by the Free buttons" })
            page:AddSlider({ Text = "Tween Speed", Flag = "farm.tweenspeed", Min = 16, Max = 100, Step = 2, Suffix = " studs/s", Tooltip = "Blatant only. Your walk is 16, the default 24. Faster is more likely to be noticed by the game; where that starts is not known" })
            page:AddSwitch({ Text = "Anti Slow", Flag = "farm.antislow", Tooltip = "Never slower than your normal walk while the Autofarm runs: after a jump through a window as a survivor (crawling stays slow), and after every hit as the beast (the game stops the beast for its wipe)" })
            page:AddHeading("As a survivor")
            page:AddSlider({ Text = "Wait Before Computers", Flag = "farm.delay", Min = 0, Max = 30, Step = 1, Suffix = " s", Tooltip = "Stands this long (a quarter more or less each time) where the beast cannot get to you soon before going to each computer, the first of the round too, so it does not rush from one to the next. With the beast close by its way to you it first moves away from it (Normal) or rises out of its reach (Blatant). 0: no wait. Default 10" })
            page:AddSwitch({ Text = "Escape When Done", Flag = "farm.escape", Tooltip = "Once every computer is hacked the Autofarm always opens an exit itself (it waits for nobody). With this on it also goes through" })
            page:AddSwitch({ Text = "Avoid Beast", Flag = "farm.avoid", Tooltip = "Leaves computers near the beast for later. Blatant: when it comes within Hide Range by its own way to you (not a straight line: no way up to you, no lift) it rises just out of the beast's reach (its height, its jump and a margin) and flies on along its way up there; at a computer it waits above it. It comes down 10 studs past the range. Normal: stops at 25 studs and walks to another computer, or as far from it as it can" })
            page:AddSlider({ Text = "Hide Range", Flag = "farm.hiderange", Min = 20, Max = 80, Step = 5, Suffix = " studs", Tooltip = "Blatant with Avoid Beast: rises out of the beast's reach when its way to you (the route its body can walk) is this short, and comes down when it is 10 studs longer. Default 40" })
            page:AddHeading("As the beast")
            page:AddSwitch({ Text = "Play The Beast", Flag = "farm.beast", Tooltip = "When you are the beast: chase the nearest survivor (those freeing a teammate, hacking or near an exit first), knock them down, tie them up and put them in the nearest empty freeze pod; with nobody left, wait by a pod somebody is in. Off: the Autofarm does nothing in your beast rounds" })
        end,
    })

    local now = tab:AddCard("Now", true)
    local sideLine = now:AddLabel({ Text = "Side: -", Sub = true })
    local doingLine = now:AddLabel({ Text = "Off", Sub = true })
    local countLine = now:AddLabel({ Text = "", Sub = true })
    tab:Loop("ui.autofarm", 0.5, function()
        if not window.Visible then
            return
        end
        sideLine:Set("Side: " .. side())
        doingLine:Set(Config.get("farm.enabled") and Autofarm.status or "Off")
        countLine:Set(("Hacked %d, freed %d, escaped %d, frozen as the beast %d"):format(Autofarm.hacked, Autofarm.freed,
            Autofarm.escaped, Autofarm.caught or 0))
    end)
end
