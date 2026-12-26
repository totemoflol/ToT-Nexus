--[[
    Features/Combat/Loot.lua
    Picks up the tokens a mob dropped round the spots where it died (Hunt Field Mobs, Fight Field Mobs, the Vicious Bee).

        Loot.collect(continue, spots, options)
            continue()   false when the caller has to stop
            spots        list of Vector3: where the mobs died
            options      appear  s to wait for the first drop to show (default 1.5)
                         cap     s at most (default 8)
                         linger  s to wait for more after the last one was picked up (default 0)
                         radius  studs round a spot (default 30)
        Loot.collect returns how many tokens were walked to.

        Loot.STAY: the options of Stay For Drops (combat.staydrops, an experimental feature: Configuration/Beta). Owner,
        2026-12-26: "after a kill on the mobs the script should always make the user stay for awhile to grab the tokens the mob
        has dropped, skipping these has a negative impact".
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Pace = require("Core/Pace")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local Tokens = require("Game/Tokens")

local Loot = {}

Loot.RADIUS = 30
Loot.STAY = { appear = 3, cap = 15, linger = 1 }

local function flat(a, b)
    return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
end

local function nearSpot(at, spots, radius)
    for _, spot in ipairs(spots) do
        if math.abs(at.Y - spot.Y) < 20 and flat(at, spot) <= radius then
            return true
        end
    end
    return false
end

function Loot.collect(continue, spots, options)
    options = options or {}
    local appear = options.appear or 1.5
    local cap = options.cap or 8
    local linger = options.linger or 0
    local radius = options.radius or Loot.RADIUS
    if #spots == 0 then
        return 0
    end
    local started = Pace.clock()
    local lastTaken = started
    local taken, count = {}, 0
    while Pace.clock() - started < cap and continue() do
        local here = Player.position()
        if not here then
            return count
        end
        local best, bestDistance = nil, math.huge
        for _, token in ipairs(Tokens.Providers.tokens()) do
            local at = token.Position
            if not taken[token] and nearSpot(at, spots, radius) and flat(at, here) < bestDistance then
                best, bestDistance = token, flat(at, here)
            end
        end
        if best then
            taken[best] = true
            count += 1
            Movement.to(best.Position, {
                mode = "Walk",
                avoid = false,
                fallbackTween = false,
                tolerance = 2,
                timeout = 2,
                shouldContinue = function()
                    return continue() and Tokens.available(best, "tokens")
                end,
            })
            lastTaken = Pace.clock()
        elseif Pace.clock() - started > appear and Pace.clock() - lastTaken > linger then
            return count
        else
            task.wait(0.2)
        end
    end
    return count
end

return Loot
