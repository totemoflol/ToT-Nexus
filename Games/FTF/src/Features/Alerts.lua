--[[
    Features/Alerts.lua
    Beast Alert: a message when the beast comes within `alert.range` studs, again only after it was 15 studs further
    away. Also keeps the beast's distance for the Home tab and the status beside the round button.

        Alerts.beastDistance -> studs or nil
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local Notify = require("UI/Notify")
local TaskManager = require("Core/TaskManager")

local Players = game:GetService("Players")

local HYSTERESIS = 15 -- studs

local Alerts = { beastDistance = nil, beastName = nil }
local warned = false

local function step()
    local me = Players.LocalPlayer
    local beast = Facility.beast()
    local mine = Facility.root(me)
    local theirs = beast and Facility.root(beast)
    if not beast or beast == me or not mine or not theirs then
        Alerts.beastDistance, Alerts.beastName = nil, beast and beast.DisplayName or nil
        warned = false
        return
    end
    local distance = (theirs.Position - mine.Position).Magnitude
    Alerts.beastDistance, Alerts.beastName = distance, beast.DisplayName
    if not Config.get("alert.beast") or Facility.stat(me, "Escaped") == true then
        warned = false
        return
    end
    local range = Config.get("alert.range")
    if not warned and distance <= range then
        warned = true
        Notify.show("Beast nearby", ("%s is %d studs away"):format(beast.DisplayName, math.floor(distance)), 3)
    elseif warned and distance > range + HYSTERESIS then
        warned = false
    end
end

function Alerts.start()
    TaskManager:Loop("alerts", 0.25, step)
end

return Alerts
