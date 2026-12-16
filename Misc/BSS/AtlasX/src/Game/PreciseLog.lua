--[[
    Game/PreciseLog.lua
    What it looked like each time the farmer went for a Precise target, kept for the kick report.

    The kicked runs all had Precise targets reached at a walk speed above the game's own, so
    for every target reached the farmer records
        distance   horizontal studs from where it was when it chose the target
        seconds    from choosing it to arriving
        implied    distance / seconds  (what a server comparing positions over time would see)
        velocity   the highest horizontal speed of the character during the walk
        game       the walk speed the game itself gave the character at that moment
    Features/Misc/SessionLog writes PreciseLog.summary() into the session record; after a kick
    the report shows whether the fastest chases were above the game's speed.
]]

local PreciseLog = {}

local KEEP = 40
local entries = {}
local fastestImplied, fastestVelocity = 0, 0

function PreciseLog.add(distance, seconds, velocity, gameSpeed)
    local implied = seconds > 0 and distance / seconds or 0
    table.insert(entries, { at = os.time(), distance = distance, seconds = seconds, implied = implied, velocity = velocity, game = gameSpeed or 0 })
    if #entries > KEEP then
        table.remove(entries, 1)
    end
    fastestImplied = math.max(fastestImplied, implied)
    fastestVelocity = math.max(fastestVelocity, velocity)
end

-- { chases, fastestImplied, fastestVelocity, aboveGame, last = { "21:22:10 41 studs in 0.9 s (46/s, top 60, game 33)" ... } }
function PreciseLog.summary()
    local above = 0
    local last = {}
    for index, entry in ipairs(entries) do
        if entry.game > 0 and entry.velocity > entry.game * 1.05 then
            above += 1
        end
        if index > #entries - 6 then
            table.insert(last, ("%s %.0f studs in %.2f s (%.0f/s, top %.0f, game %.0f)"):format(
                os.date("%H:%M:%S", entry.at), entry.distance, entry.seconds, entry.implied, entry.velocity, entry.game))
        end
    end
    return {
        chases = #entries,
        fastestImplied = math.floor(fastestImplied),
        fastestVelocity = math.floor(fastestVelocity),
        aboveGame = above,
        last = last,
    }
end

function PreciseLog.reset()
    table.clear(entries)
    fastestImplied, fastestVelocity = 0, 0
end

return PreciseLog
