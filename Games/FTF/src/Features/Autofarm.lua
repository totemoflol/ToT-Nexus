--[[
    Features/Autofarm.lua
    Plays the survivor's side: hacks the computers one after another and, once none is left, opens an exit and
    escapes. Also frees teammates from the freeze pods (buttons in the Survivor tab).

    How the game does it (Character.LocalPlayerScript): standing in a part named "...Trigger" (ComputerTrigger1-3,
    ExitDoorTrigger, PodTrigger) sets the stat OnTrigger; E then starts its action and the game goes on by itself
    while the character stays. Hacking shows the timing check now and then: Auto Skill Check answers it (it runs
    while the autofarm does, also with its own switch off).
    Travel (Features/Travel.lua): Blatant = flight through walls, Normal = pathfinding. With Avoid Beast, Blatant
    goes straight up onto the roof (or into the air) when the beast comes within 40 studs, waits there until it is
    55 studs away and comes back to the same computer (owner, 2026-12-25: a long flight to another computer gets him
    kicked); Normal leaves at 25 studs for another computer or as far from the beast as it can walk.

        Autofarm.setEnabled(on)  Autofarm.freeNearest()  Autofarm.freeAll()  Autofarm.status
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local Input = require("Game/Input")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Travel = require("Features/Travel")

local Players = game:GetService("Players")

local BEAST_NEAR_COMPUTER = 50 -- studs: such a computer is left for later (Avoid Beast)
local BEAST_TOO_CLOSE = 25 -- studs: stop and go elsewhere (Avoid Beast)
local BEAST_TOO_CLOSE_BLATANT = 40 -- a tween gets away sooner, so it leaves sooner
local SKIP_FOR = 20 -- s a computer left because of the beast is not chosen again
local UNREACHABLE_FOR = 30 -- s a computer or exit that could not be reached or used is left alone
local HACK_LIMIT = 120 -- s on one computer at most
local OPEN_LIMIT = 30 -- s to open an exit
local FREE_LIMIT = 20 -- s to free one teammate

local Autofarm = { status = "Off", hacked = 0, freed = 0 }
local running = false
local rescuing = false
local skipped = {} -- computer model -> os.clock() until it may be chosen again

local function me()
    return Players.LocalPlayer
end

local function say(text)
    if Autofarm.status ~= text then
        Autofarm.status = text
    end
end

-- A survivor in a running round who can move. IsGameActive alone is not enough: it is also true while a round
-- runs without you (you wait in the lobby, Health 0), and the autofarm used to tween from the lobby to the computers.
local SETTLE = 2 -- s in the map before the first move: the round's teleport has to be done
local arrived = nil -- os.clock() when the character was first seen in the round's map
local arrivedMap = nil -- ...that map
local function canPlay()
    local player = me()
    local round = Facility.round()
    local root = Facility.root(player)
    -- Measured live: Health turns 100 and the character is put into the map at "GAME STARTING", about 18 s before
    -- IsGameActive turns true (the 15 s head start runs with it false), so the settle time is usually over by then.
    -- Once seen in the map this round it counts as there: on a roof or in the air above it (hiding from the beast)
    -- it may be outside the box round the map's parts.
    local map = Facility.map()
    if not Facility.inRound(player) or arrivedMap ~= map then
        arrived, arrivedMap = nil, map
    end
    if not arrived and root and Facility.inMap(map, root.Position) then
        arrived = os.clock()
    end
    local inside = arrived ~= nil
    if not round.active then
        return false, "Waiting for a round"
    elseif Facility.isBeast(player) then
        return false, "You are the beast"
    elseif Facility.stat(player, "Escaped") == true then
        return false, "Escaped"
    elseif Facility.stat(player, "Captured") == true then
        return false, "Frozen"
    elseif not Facility.inRound(player) then
        return false, "Waiting for the next round (not in this one)"
    elseif not root then
        return false, "No character"
    elseif not inside then
        return false, "Waiting to be in the map"
    elseif os.clock() - arrived < SETTLE then
        return false, "Round starting"
    elseif Facility.stat(player, "Ragdoll") == true then
        return false, "Down"
    end
    return true
end

local function beastAt()
    local beast = Facility.beast()
    local root = beast and beast ~= me() and Facility.root(beast)
    return root and root.Position or nil
end

local function myPosition()
    local root = Facility.root(me())
    return root and root.Position
end

local function beastTooClose()
    if not Config.get("farm.avoid") then
        return false
    end
    local beast, mine = beastAt(), myPosition()
    local limit = Config.get("farm.mode") == "Blatant" and BEAST_TOO_CLOSE_BLATANT or BEAST_TOO_CLOSE
    return beast ~= nil and mine ~= nil and (beast - mine).Magnitude < limit
end

-- Another player stands in it.
local function taken(trigger)
    for _, player in ipairs(Players:GetPlayers()) do
        local root = player ~= me() and Facility.root(player)
        if root and (root.Position - trigger.Position).Magnitude < 3 then
            return true
        end
    end
    return false
end

local function byDistance(list, position, at)
    table.sort(list, function(a, b)
        return (at(a) - position).Magnitude < (at(b) - position).Magnitude
    end)
    return list
end

-- Stands in the trigger, presses E and waits for done(). Returns true, or false and why.
local function useTrigger(trigger, done, stop, limit)
    if not Travel.to(trigger.Position, stop) then
        return false, "could not get there"
    end
    local player = me()
    local started = os.clock()
    while Facility.stat(player, "OnTrigger") ~= true do
        if stop() then
            return false, "stopped"
        end
        if os.clock() - started > 1.5 then
            -- standing in it already gives no new touch: out and in again
            Travel.step(trigger.Position + Vector3.new(0, 0, 5))
            Travel.step(trigger.Position)
            task.wait(0.3)
            if Facility.stat(player, "OnTrigger") ~= true then
                return false, "the game did not take the trigger"
            end
            break
        end
        Travel.hold(trigger.Position)
        task.wait(0.1)
    end
    Input.pressE()
    local lastPress, began = os.clock(), os.clock()
    while not done() do
        if stop() then
            return false, "stopped"
        elseif os.clock() - began > limit then
            return false, "took too long"
        end
        Travel.hold(trigger.Position)
        local timing = Facility.timing(player)
        local checking = timing and timing.circle.Visible
        -- not started (or pushed off and back): press again, never while the timing check is up
        if not checking and Facility.stat(player, "CurrentAnimation") ~= "Typing" and os.clock() - lastPress > 1.5
            and Facility.stat(player, "OnTrigger") == true then
            Input.pressE()
            lastPress = os.clock()
        end
        task.wait(0.1)
    end
    return true
end

local function hackedState(model)
    local screen = model:FindFirstChild("Screen")
    return screen and Facility.screenState(screen.Color) == "hacked"
end

local function pickComputer()
    local mine, beast = myPosition(), beastAt()
    local open = {}
    for _, computer in ipairs(Facility.computers(Facility.map())) do
        local safe = not (Config.get("farm.avoid") and beast and (computer.screen.Position - beast).Magnitude < BEAST_NEAR_COMPUTER)
        if computer.state == "unhacked" and (skipped[computer.model] or 0) < os.clock() and safe then
            table.insert(open, computer)
        end
    end
    if #open == 0 or not mine then
        return nil
    end
    return byDistance(open, mine, function(computer)
        return computer.screen.Position
    end)[1]
end

-- Gets away from the beast: to the computer (any state) or exit farthest from it.
local function flee(stop)
    local beast = beastAt()
    if not beast then
        return
    end
    local best, bestDistance = nil, 0
    local map = Facility.map()
    for _, computer in ipairs(Facility.computers(map)) do
        local distance = (computer.screen.Position - beast).Magnitude
        if distance > bestDistance then
            best, bestDistance = computer.screen.Position, distance
        end
    end
    for _, exit in ipairs(Facility.exits(map)) do
        local distance = (exit.part.Position - beast).Magnitude
        if distance > bestDistance then
            best, bestDistance = exit.part.Position, distance
        end
    end
    if best then
        say("Getting away from the beast")
        Travel.to(best, stop)
    end
end

--[[
    Blatant with Avoid Beast: when the beast comes, straight up onto the roof over the character (or into the air
    where there is none, Travel.hideSpot) instead of a long flight across the map to another computer. It stays up
    there until the beast is HIDE_SAFE studs away from `spot` (across the ground) for HIDE_CALM s, then the caller
    flies back down to the same spot. False when it could not hide, the beast stayed HIDE_LIMIT s, or stop().
]]
local HIDE_SAFE = 55 -- studs across the ground between the beast and the spot to come back to
local HIDE_CALM = 2 -- s the beast has to stay that far
local HIDE_LIMIT = 45 -- s up there at most, then the computer is left for later

local function hidingWorks()
    return Config.get("farm.mode") == "Blatant" and Config.get("farm.avoid")
end

local function hide(spot, stop)
    local up, kind = Travel.hideSpot()
    if not up then
        return false
    end
    say(kind == "roof" and "Beast close: on the roof" or "Beast close: up in the air")
    Logger.info(("Autofarm: beast close, hiding %d studs up (%s)"):format(math.floor(up.Y - (myPosition() or up).Y), kind))
    if not Travel.hide(up, stop) then
        return false
    end
    local started, calm = os.clock(), nil
    while not stop() do
        local beast = beastAt()
        local away = not beast or Vector3.new(beast.X - spot.X, 0, beast.Z - spot.Z).Magnitude >= HIDE_SAFE
        if away then
            calm = calm or os.clock()
            if os.clock() - calm >= HIDE_CALM then
                return true
            end
        else
            calm = nil
        end
        if os.clock() - started > HIDE_LIMIT then
            Logger.info("Autofarm: the beast stayed below, trying another computer")
            return false -- the movers stay on: the next flight starts from up here
        end
        task.wait(0.2)
    end
    Travel.land() -- stopped (round over, switched off, frozen ...): no hovering left behind
    return false
end

local function hack(computer, stop)
    local triggers = byDistance(Facility.triggers(computer.model, "ComputerTrigger"), myPosition(), function(part)
        return part.Position
    end)
    for _, trigger in ipairs(triggers) do
        if not taken(trigger) then
            local ok, why
            local hides = 0
            repeat
                say("Hacking a computer")
                ok, why = useTrigger(trigger, function()
                    return hackedState(computer.model) or beastTooClose()
                end, stop, HACK_LIMIT)
                local hidden = false
                if ok and not hackedState(computer.model) and hidingWorks() and hides < 3 and not stop() then
                    hides += 1
                    hidden = hide(trigger.Position, stop) -- true: the beast went away, back down to this computer
                end
            until not hidden
            if ok and hackedState(computer.model) then
                Autofarm.hacked += 1
                Logger.info("Autofarm: computer hacked")
                return true
            elseif ok then -- the beast came (and stayed, or hiding did not work)
                skipped[computer.model] = os.clock() + SKIP_FOR
                say("Beast close, going to another computer")
                return false
            elseif why ~= "stopped" then
                Logger.info("Autofarm: " .. why)
                skipped[computer.model] = os.clock() + UNREACHABLE_FOR -- behind a closed door, say
            end
            return false
        end
    end
    skipped[computer.model] = os.clock() + 5 -- all its seats are taken
    return false
end

local function exitOpen(model)
    for _, exit in ipairs(Facility.exits(Facility.map())) do
        if exit.model == model then
            return exit.open
        end
    end
    return false
end

local function escape(stop)
    local mine = myPosition()
    local exits = {}
    for _, exit in ipairs(Facility.exits(Facility.map())) do
        if (skipped[exit.model] or 0) < os.clock() then
            table.insert(exits, exit)
        end
    end
    if #exits == 0 or not mine then
        say("No exit found")
        return
    end
    table.sort(exits, function(a, b) -- an open one first, then the nearest
        if a.open ~= b.open then
            return a.open
        end
        return (a.part.Position - mine).Magnitude < (b.part.Position - mine).Magnitude
    end)
    local exit = exits[1]
    if not exit.open then
        local trigger = Facility.triggers(exit.model, "ExitDoorTrigger")[1]
        if not trigger then
            say("Waiting for an exit")
            return
        end
        say("Opening the exit")
        local ok, why = useTrigger(trigger, function()
            return exitOpen(exit.model)
        end, stop, OPEN_LIMIT)
        if not ok then
            Logger.info("Autofarm: exit not opened, " .. why)
            if why ~= "stopped" then
                skipped[exit.model] = os.clock() + UNREACHABLE_FOR
            end
            return
        end
    end
    local area = Facility.exitArea(exit.model)
    if area then
        say("Escaping")
        Travel.to(area.Position, stop)
        local started = os.clock()
        while Facility.stat(me(), "Escaped") ~= true and os.clock() - started < 4 and not stop() do
            Travel.hold(area.Position)
            task.wait(0.2)
        end
        if Facility.stat(me(), "Escaped") ~= true then
            skipped[exit.model] = os.clock() + UNREACHABLE_FOR
        end
    end
end

local function free(player, stop)
    local pod = Facility.podOf(player, Facility.map())
    local trigger = pod and pod.trigger
    if not trigger then
        return false, "no pod trigger"
    end
    say("Freeing " .. player.DisplayName)
    local ok, why = useTrigger(trigger, function()
        return Facility.stat(player, "Captured") ~= true
    end, stop, FREE_LIMIT)
    if ok then
        Autofarm.freed += 1
        Logger.info("Autofarm: freed " .. player.DisplayName)
    end
    return ok, why
end

local function frozenTeammates()
    local list = {}
    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= me() and Facility.stat(player, "Captured") == true and Facility.podOf(player, Facility.map()) then
            table.insert(list, player)
        end
    end
    local mine = myPosition()
    if mine then
        byDistance(list, mine, function(player)
            local pod = Facility.podOf(player, Facility.map())
            return pod and pod.part.Position or mine
        end)
    end
    return list
end

local function farmLoop()
    local function stop()
        return not running or rescuing or not canPlay()
    end
    while running do
        local ok, why = canPlay()
        if rescuing then
            task.wait(0.5)
        elseif not ok then
            Travel.land() -- a hover from hiding is not left on while the round is over, you are frozen ...
            say(why)
            task.wait(0.5)
        else
            local left = Facility.round().computersLeft
            if left and left > 0 then
                local computer = pickComputer()
                if computer then
                    hack(computer, stop)
                elseif beastTooClose() then
                    if hidingWorks() then
                        hide(myPosition(), stop)
                    else
                        flee(stop)
                    end
                else
                    say(beastAt() and Config.get("farm.avoid") and "Waiting: the beast is by every computer left" or "No free computer")
                    task.wait(0.5)
                end
            elseif Config.get("farm.escape") then
                escape(stop)
                task.wait(0.3)
            else
                say("All computers done")
                task.wait(0.5)
            end
        end
    end
end

function Autofarm.setEnabled(on)
    running = on
    TaskManager:Cancel("autofarm")
    Travel.land() -- the cancelled thread may have been in the middle of a flight
    if on then
        if not Input.available() then
            Logger.warn("Autofarm: VirtualInputManager is not there on this executor, E cannot be pressed")
        end
        TaskManager:Spawn("autofarm", farmLoop)
    else
        say("Off")
    end
end

local function rescue(all)
    if rescuing then
        return
    end
    local ok, why = canPlay()
    if not ok then
        Logger.warn("Free: " .. why)
        return
    end
    rescuing = true
    TaskManager:Spawn("rescue", function()
        local function stop()
            return not canPlay()
        end
        local done, problem = pcall(function()
            local list = frozenTeammates()
            if #list == 0 then
                Logger.info("Free: nobody is frozen")
            end
            for _, player in ipairs(list) do
                local freed, why = free(player, stop)
                if not freed then
                    Logger.info(("Free: %s not freed, %s"):format(player.DisplayName, why))
                end
                if not all or stop() then
                    break
                end
            end
        end)
        if not done then
            Logger.error("Free: " .. tostring(problem))
        end
        rescuing = false
        say(running and "Back to the computers" or "Off")
    end)
end

function Autofarm.freeNearest()
    rescue(false)
end

function Autofarm.freeAll()
    rescue(true)
end

function Autofarm.frozenCount()
    return #frozenTeammates()
end

return Autofarm
