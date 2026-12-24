--[[
    Features/Toys/NectarCondenser.lua
    Toys > Nectar Condenser: turns 12 hours of a nectar buff into a vial.

    The game's rules: a nectar needs 12 h left on its buff, at most 10 vials of a kind are
    kept, the condenser asks for 35 bees. Only the nectars ticked in the list are used.
    A vial is sent for at the condenser itself, one a minute at most.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Backoff = require("Core/Backoff")
local Pace = require("Core/Pace")
local Runner = require("Features/Runner")
local Trip = require("Features/Trip")
local Boosts = require("Game/Boosts")
local GameModules = require("Game/GameModules")
local Remotes = require("Game/Remotes")
local Toys = require("Game/Toys")

local NectarCondenser = {}

NectarCondenser.Nectars = { "Comforting", "Invigorating", "Motivating", "Refreshing", "Satisfying" }

local NAME = "Nectar Condenser"
local COST = 43200 -- seconds of the buff
local MAX_VIALS = 10
local LOOK_EVERY = 10
local wait = Backoff.new(60, 1800)
local busy, nextLook, found, status = false, 0, nil, "Off"

local function vials(nectar)
    return (GameModules.itemCount(nectar .. "Vial"))
end

-- The ticked nectar with the most time left that can be condensed now, or nil and why not.
function NectarCondenser.pick()
    local chosen = Config.get("toys.nectars") or {}
    local best, bestLeft, reason = nil, nil, "Tick at least one nectar"
    for _, nectar in ipairs(NectarCondenser.Nectars) do
        if chosen[nectar] == true then
            local left = Boosts.nectarLeft(nectar)
            if left == nil then
                return nil, "The nectar buffs cannot be read"
            end
            if vials(nectar) >= MAX_VIALS then
                reason = nectar .. ": you hold " .. MAX_VIALS .. " vials already"
            elseif left < COST then
                reason = ("Waiting for 12 h of nectar (%s has %.1f h)"):format(nectar, left / 3600)
            elseif not bestLeft or left > bestLeft then
                best, bestLeft = nectar, left
            end
        end
    end
    return best, reason
end

local function ready()
    if Config.get("toys.nectarcondenser") ~= true then
        status = "Off"
        return false
    elseif busy then
        return true
    elseif wait:Waiting(NAME) then
        return false
    elseif os.clock() >= nextLook then
        nextLook = os.clock() + LOOK_EVERY
        local reason
        found, reason = NectarCondenser.pick()
        local blocked = found and Toys.blockedReason(NAME)
        if blocked then
            found, reason = nil, blocked
        end
        status = found and ("Ready: " .. found) or tostring(reason)
    end
    return found ~= nil
end

local function condense(job)
    local position = Toys.platformPosition(NAME)
    local arrived, why
    if position then
        arrived, why = Trip.go(job, position, NAME)
    else
        why = "it is not in this server"
    end
    if not arrived then
        if why ~= "cancelled" then
            Logger.warn(("Nectar Condenser: could not get there (%s); next try in %d s"):format(tostring(why), wait:Fail(NAME)))
        end
        return
    end
    local nectar = NectarCondenser.pick() -- the time ran on
    if not nectar then
        return
    end
    local before = vials(nectar)
    Remotes.event("NectarCondenser", nectar)
    local deadline = Pace.clock() + 5
    while vials(nectar) <= before and Pace.clock() < deadline do
        task.wait(0.25)
    end
    if vials(nectar) > before then
        wait:Clear(NAME)
        nextLook = os.clock() + 60
        status = "Made a " .. nectar .. " vial"
        Logger.success("Nectar Condenser: " .. status)
    else
        Logger.warn(("Nectar Condenser: no %s vial came out; next try in %d s"):format(nectar, wait:Fail(NAME)))
    end
end

function NectarCondenser.status()
    return status
end

function NectarCondenser.init()
    Config.onChanged("toys.nectars", function()
        nextLook = 0
    end)
    Runner.register({
        Name = NAME,
        Priority = 84,
        StuckWatch = true,
        TripPauseMax = 0, -- waits by itself
        Ready = ready,
        Run = function(job)
            busy = true
            local ok, err = pcall(condense, job)
            busy, found = false, nil
            if not ok then
                error(err, 0)
            end
        end,
    })
end

return NectarCondenser
