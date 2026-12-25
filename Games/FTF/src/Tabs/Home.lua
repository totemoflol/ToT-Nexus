--[[
    Tabs/Home.lua
    The round at a glance: status, your role, the beast and its power, computers left, the time, the beast's
    distance, and every player with what they are doing.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Alerts = require("Features/Alerts")
local Autofarm = require("Features/Autofarm")
local Facility = require("Game/Facility")
local SkillCheck = require("Features/SkillCheck")
local Util = require("Core/Util")
local Widgets = require("UI/Widgets")

local Players = game:GetService("Players")

local PLAYER_LINES = 12

local function role(player)
    if Facility.isBeast(player) then
        return "Beast", "Bad"
    elseif Facility.stat(player, "Escaped") == true then
        return "Escaped", "Good"
    elseif Facility.stat(player, "Captured") == true then
        return "Frozen", "Caution"
    elseif not Facility.inRound(player) then -- waits in the lobby while the round runs
        return "Lobby", nil
    elseif Facility.stat(player, "Ragdoll") == true then
        return "Down", "Caution"
    elseif Facility.stat(player, "CurrentAnimation") == "Typing" then
        return "Hacking", nil
    end
    return "Survivor", nil
end

return function(window)
    local tab = window:AddTab({ Name = "Home", Split = true })

    local status = tab:AddCard("Round")
    local now = Widgets.headline(status)
    local tiles = Widgets.tiles(status, { { "You", "Beast", "Power" }, { "Computers", "Time", "Beast Distance" } })
    local beastLine = status:AddLabel({ Text = "", Sub = true }) -- the beast reading in words (Features/Alerts)

    local checks = tab:AddCard("Skill Check")
    local checkLine = checks:AddLabel({ Text = "Auto Skill Check is off", Sub = true })
    local session = tab:AddCard("This Session")
    local sessionLine = session:AddLabel({ Text = "Nothing yet", Sub = true })

    local people = tab:AddCard("Players", true)
    local lines = Widgets.lines(people, PLAYER_LINES, 110)

    tab:Loop("ui.home", 0.5, function()
        local round = Facility.round()
        local me = Players.LocalPlayer
        now:Set(round.status ~= nil and round.status ~= "" and round.status or "In the lobby", round.active and "Good" or "Disabled")
        local beast = Facility.beast()
        tiles:Set("You", round.active and (role(me)) or "Lobby")
        tiles:Set("Beast", beast and beast.DisplayName or "-")
        local power = round.power and round.power ~= "" and round.power or "-"
        tiles:Set("Power", round.powerActive and power .. " (on)" or power)
        tiles:Set("Computers", round.computersLeft and tostring(round.computersLeft) .. " left" or "-")
        tiles:Set("Time", round.timer and round.timer > 0 and Util.formatDuration(round.timer) or "-")
        local reading = Alerts.reading
        tiles:Set("Beast Distance", reading and reading.short or "-")
        beastLine:Set(reading and reading.text or "")

        local list = {}
        for _, player in ipairs(Players:GetPlayers()) do
            if #list >= PLAYER_LINES then
                break
            end
            local text, color = role(player)
            local name = player == me and player.DisplayName .. " (you)" or player.DisplayName
            table.insert(list, { name, round.active and text or "Lobby", round.active and color or nil })
        end
        lines:Set(list)

        if window.Visible then
            sessionLine:Set(("Computers hacked %d, teammates freed %d, escaped %d, hid from the beast %d"):format(
                Autofarm.hacked, Autofarm.freed, Autofarm.escaped, Autofarm.hidden))
            checkLine:Set(("Pressed %d, too late %d%s"):format(SkillCheck.pressed, SkillCheck.missed,
                SkillCheck.last and ("   last: " .. SkillCheck.last) or ""))
        end
    end)
end
