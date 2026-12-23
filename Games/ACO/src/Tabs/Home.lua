--[[
    Tabs/Home.lua
    What the autopilot is doing, the session's numbers, the next purchase, the rooms and the latest events.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Util = require("Core/Util")
local Widgets = require("UI/Widgets")

local EVENTS = 5

return function(window, brain)
    local info = brain.info
    local number = Util.formatNumber
    local tab = window:AddTab({ Name = "Home", Split = true })

    local status = tab:AddSection("Status")
    local now = Widgets.headline(status)
    local tiles = Widgets.tiles(status, { { "Coins / s", "Coins" }, { "Earned", "Runs", "Uptime" } })
    local goal = Widgets.meter(status, "Next")
    local goalName = status:AddLabel({ Text = " ", Sub = true })

    local latest = tab:AddSection("Latest")
    local events = Widgets.lines(latest, EVENTS)

    local quick = tab:AddSection("Quick Actions", true)
    quick:AddSwitch({ Text = "Auto Run", Flag = "auto.run", Tooltip = "Runs the course of the room that pays most, again and again. Touch the stick and you have the character back for a few seconds" })
    quick:AddSwitch({ Text = "Auto Upgrade", Flag = "auto.upgrade", Tooltip = "Buys the upgrade that pays itself back soonest. With Auto Run on it also travels to other rooms for it" })
    quick:AddSwitch({ Text = "Unlock Rooms", Flag = "auto.unlock", Tooltip = "Saves up for the next room when that is worth it. Needs Auto Upgrade" })

    local rooms = tab:AddSection("Rooms", true)
    local lines = Widgets.lines(rooms, 8, 210)

    tab:Loop("ui.home", 0.5, function()
        now:Set(info.status, info.kind == "run" and "Good" or info.kind == "pause" and "Caution" or "Disabled")
        tiles:Set("Coins / s", number(info.perSecond))
        tiles:Set("Coins", number(info.coins))
        tiles:Set("Earned", number(info.earned))
        tiles:Set("Runs", tostring(info.runs))
        tiles:Set("Uptime", Util.formatDuration(os.clock() - info.startedAt))
        if info.goalPrice then
            local missing = info.goalPrice - info.coins
            goal:Set(math.clamp(info.coins / info.goalPrice, 0, 1), ("%s / %s"):format(number(info.coins), number(info.goalPrice)))
            local wait = missing > 0 and info.perSecond > 0 and "  in " .. Util.formatDuration(missing / info.perSecond) or ""
            goalName:Set(info.goalText .. wait)
        else
            goal:Set(0, "-")
            goalName:Set("Auto Upgrade is off or everything is bought")
        end
        local list = {}
        for place, room in ipairs(info.rooms) do
            if room.price then
                list[place] = { room.name, "locked, " .. number(room.price) }
            elseif not room.best then
                list[place] = { room.name, "not finished yet", "Caution" }
            else
                list[place] = {
                    room.name,
                    ("%d clones   %.1f s   %s / s"):format(room.clones, room.best, number(room.income)),
                    room.resting and "Bad" or room.here and "Good" or nil,
                }
            end
        end
        lines:Set(list)
        local texts = {}
        for index = 1, EVENTS do
            local event = info.events[index]
            texts[index] = event and { event.text, Util.formatDuration(os.clock() - event.at) .. " ago" } or nil
        end
        if #texts == 0 then
            texts[1] = { "Nothing yet", "" }
        end
        events:Set(texts)
    end)
end
