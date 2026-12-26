--[[
    Features/Autofarm.lua
    Plays the survivor's side: hacks the computers one after another and, once none is left, opens an exit and
    escapes. Also frees teammates from the freeze pods (buttons in the Survivor tab).

    How the game does it (Character.LocalPlayerScript): standing in a part named "...Trigger" (ComputerTrigger1-3,
    ExitDoorTrigger, PodTrigger) sets the stat OnTrigger; E then starts its action and the game goes on by itself
    while the character stays. Hacking shows the timing check now and then: Auto Skill Check answers it (it runs
    while the autofarm does, also with its own switch off).
    Travel (Features/Travel.lua): Blatant = flight along the corridors (the walk's route, flown), Normal = walking it.
    With Avoid Beast, Blatant breaks off a trip, a hack or an exit the moment the beast is within 40 studs (asked every
    frame), goes straight up into the ceiling / onto the roof (or into the air), waits until the beast is 50 studs away
    and comes back to the same computer (owner, 2026-12-25: a long flight to another computer gets him kicked);
    Normal leaves at 25 studs for another computer or as far from the beast as it can walk.

        Autofarm.setEnabled(on)  Autofarm.freeNearest()  Autofarm.freeAll()  Autofarm.status
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Facility = require("Game/Facility")
local Input = require("Game/Input")
local Alerts = require("Features/Alerts")
local HideSpots = require("Game/HideSpots")
local NavGrid = require("Game/NavGrid")
local NavLinks = require("Game/NavLinks")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Travel = require("Features/Travel")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local BEAST_NEAR_COMPUTER = 50 -- studs: such a computer is left for later (Avoid Beast)
local BEAST_TOO_CLOSE = 25 -- studs: stop and go elsewhere (Avoid Beast)
local SKIP_FOR = 20 -- s a computer left because of the beast is not chosen again
local UNREACHABLE_FOR = 30 -- s a computer or exit that could not be reached or used is left alone
local HACK_LIMIT = 120 -- s on one computer at most
local OPEN_LIMIT = 30 -- s to open an exit
local FREE_LIMIT = 20 -- s to free one teammate

local Autofarm = { status = "Off", hacked = 0, freed = 0, escaped = 0, hidden = 0 } -- counts for this session
local running = false
local rescuing = false
local skipped = {} -- computer model -> os.clock() until it may be chosen again
local opened = setmetatable({}, { __mode = "k" }) -- exit model -> where it was opened from (the inside of its door)
local ESCAPE_RUNUP = 8 -- studs back towards the inside before walking through an exit's area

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
    elseif Facility.stat(player, "Ragdoll") == true then
        -- before the settle: a downed body is never flown, also not by a copy that has just started (seen live
        -- 2026-12-25: an update right after a hit flew the downed character around while the beast tied it up)
        return false, "Down"
    elseif os.clock() - arrived < SETTLE then
        return false, "Round starting"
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
    local limit = Config.get("farm.mode") == "Blatant" and Config.get("farm.hiderange") or BEAST_TOO_CLOSE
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

local waitOutBeast -- set below: over the trigger out of the beast's reach until it is gone, then down onto it

-- Stands in the trigger, presses E and waits for done(). Returns true, or false and why. The beast is waited out
-- above the trigger (Blatant + Avoid Beast), the time up there does not count against `limit`.
--[[
    A freeze pod's trigger (read live 2026-12-25): an 8 x 3 x 8 part, not solid, round the pod, whose glass IS solid and
    about 5.6 studs across; the trigger's middle is inside the glass and reaches only 2 studs above the floor. The game
    takes a trigger by the TORSO touching it (LocalPlayerScript: Torso.Touched / TouchEnded). Flying to the middle got
    the character pushed out of the glass and flown back, over and over: touched, not touched, so the press of E fell
    into the gaps (seen live as the beast: OnTrigger true for 0.1 s, the carry ran out). So at a pod the character holds a
    spot on a ring POD_RING studs out, the torso POD_UP over the trigger's middle (inside it, outside the glass), in
    the air (any mode: the last few studs are a short flight). Measured live: a held torso inside a trigger keeps
    OnTrigger true the whole time (18 of 18 samples).
]]
local POD_RING, POD_UP = 3.4, 1.8

local function podSpot(trigger)
    local root = Facility.root(me())
    local from = root and root.Position or trigger.Position + Vector3.new(1, 0, 0)
    local away = Vector3.new(from.X - trigger.Position.X, 0, from.Z - trigger.Position.Z)
    away = away.Magnitude > 0.1 and away.Unit or Vector3.new(1, 0, 0)
    return trigger.Position + away * POD_RING + Vector3.new(0, POD_UP, 0)
end

local function useTrigger(trigger, done, stop, limit)
    local pod = trigger.Name == "PodTrigger"
    local spot = pod and podSpot(trigger) or trigger.Position
    if pod then
        -- near it the usual way, then the short flight onto the ring spot, held there
        if (Facility.root(me()).Position - spot).Magnitude > 12 and not Travel.to(spot, stop) then
            return false, stop() and "stopped" or "could not get there"
        end
        if not Travel.hover(spot, stop) then
            return false, stop() and "stopped" or "could not get onto the pod's ring"
        end
    elseif not Travel.to(trigger.Position, stop) then
        return false, stop() and "stopped" or "could not get there"
    end
    local function hold()
        if pod then
            if not Travel.flying() or not Travel.near(spot, 1.5) then
                Travel.hover(spot, stop)
            end
        else
            Travel.hold(trigger.Position)
        end
    end
    local function finish(...)
        if pod then
            Travel.land()
        end
        return ...
    end
    local player = me()
    local started = os.clock()
    while Facility.stat(player, "OnTrigger") ~= true do
        if stop() then
            return finish(false, "stopped")
        end
        if waitOutBeast(trigger, stop) then
            started = os.clock()
        elseif os.clock() - started > 1.5 then
            -- standing in it already gives no new touch: out and in again
            if pod then
                local out = Vector3.new(spot.X - trigger.Position.X, 0, spot.Z - trigger.Position.Z).Unit * 3
                Travel.hover(spot + out, stop)
                Travel.hover(spot, stop)
            else
                Travel.step(trigger.Position + Vector3.new(0, 0, 5))
                Travel.step(trigger.Position)
            end
            task.wait(0.3)
            if Facility.stat(player, "OnTrigger") ~= true then
                return finish(false, "the game did not take the trigger")
            end
            break
        end
        hold()
        RunService.Heartbeat:Wait()
    end
    Input.pressE()
    local lastPress, began = os.clock(), os.clock()
    while not done() do
        if stop() then
            return finish(false, "stopped")
        elseif os.clock() - began > limit then
            return finish(false, "took too long")
        end
        local up = os.clock()
        if waitOutBeast(trigger, stop) then
            began += os.clock() - up
            lastPress = 0 -- press again as soon as it stands in the trigger
        end
        hold()
        local timing = Facility.timing(player)
        local checking = timing and timing.circle.Visible
        -- not started (or pushed off and back): press again, never while the timing check is up
        local quick = pod and 0.6 or 1.5 -- a pod's action is one press: again soon when it did not take
        if not checking and Facility.stat(player, "CurrentAnimation") ~= "Typing" and os.clock() - lastPress > quick
            and Facility.stat(player, "OnTrigger") == true then
            Input.pressE()
            lastPress = os.clock()
        end
        RunService.Heartbeat:Wait() -- every frame: the beast is noticed at once
    end
    return finish(true)
end

local function hackedState(model)
    local screen = model:FindFirstChild("Screen")
    return screen and Facility.screenState(screen.Color) == "hacked"
end

local function pickComputer()
    local mine, beast = myPosition(), beastAt()
    -- a computer nearer the beast than this is left for later; in Blatant never one it would hide from at once
    local near = BEAST_NEAR_COMPUTER
    if Config.get("farm.mode") == "Blatant" then
        near = math.max(near, Config.get("farm.hiderange") + 10)
    end
    local open = {}
    for _, computer in ipairs(Facility.computers(Facility.map())) do
        local safe = not (Config.get("farm.avoid") and beast and (computer.screen.Position - beast).Magnitude < near)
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
    Beast lift (Blatant with Avoid Beast; owner, 2026-12-25: "it tweens up and continues on the route and once it gets far
    enough it goes back down, it doesnt have to tween so high, aslong as the beast cant reach u"). Watched every frame:
    the beast within Hide Range (across the ground) starts it, HIDE_MARGIN studs further for HIDE_CALM s ends it. While
    it lasts the root is kept above the beast's reach, measured from the beast itself every frame: the top of its body
    + its jump (its own Humanoid) + REACH_MARGIN + 3 (the root to the feet). On a floor below it that is no lift at all,
    on a crate it is more. Every flight rises that far and goes on along its route (Travel.liftFor), and comes down
    when it ends; at a computer or an exit it goes straight up over the trigger, waits, comes down and goes on. It never
    goes to another computer because of the beast (owner). The earlier version hid on the roof and waited there.
]]
local HIDE_MARGIN = 10 -- studs past Hide Range (`farm.hiderange`, 40) before coming down, so it does not go up again at once
local HIDE_CALM = 1 -- s the beast has to stay that far
--[[
    A beast that camps (seen live 2026-12-25, Homestead: lifted over the same computer four times in 90 s; each time the
    beast walked 50 studs off, waited for the character to come down and came back within 3 to 5 s; the fourth time it hit).
    Each lift at the same place within CAMP_WINDOW s makes the next coming down harder: the beast must be CAMP_STEP studs
    farther and stay away n^2 s (1, 4, 9 ... at most CAMP_CALM_MAX).
]]
local CAMP_WINDOW, CAMP_STEP, CAMP_CALM_MAX, CAMP_PLACE = 90, 20, 15, 12
local liftsHere = {} -- { at = os.clock(), position = Vector3 } of recent lifts
local function campCount(mine)
    local count = 0
    for i = #liftsHere, 1, -1 do
        local entry = liftsHere[i]
        if os.clock() - entry.at > CAMP_WINDOW then
            table.remove(liftsHere, i)
        elseif Vector3.new(entry.position.X - mine.X, 0, entry.position.Z - mine.Z).Magnitude < CAMP_PLACE then
            count += 1
        end
    end
    return count
end
local REACH_MARGIN = 8 -- studs over the beast's jumps that its hammer is assumed to reach: NOT measured, a guess
-- The beast has the double jump too (the game's LocalPlayerScript gives it to every character; nothing there is for
-- survivors only). Seen live 2026-12-25: knocked down while lifted about 19 studs over the beast's feet with one jump
-- counted. Both jumps count now.
local JUMPS = 2
local FEET = 3 -- studs from the root down to the feet (R6)
local lifting, calmSince, liftRootY, liftStatus, liftShown = false, nil, nil, nil, 0

local function hidingWorks()
    return Config.get("farm.mode") == "Blatant" and Config.get("farm.avoid")
end

local function across(a, b)
    return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function watchBeast()
    local beast = Facility.beast()
    local character = beast and beast ~= me() and beast.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    local mine = myPosition()
    local was = lifting
    local ok, why = canPlay()
    local movable = ok or why == "Round starting" -- frozen, down, escaped, the beast: nothing to lift
    if not (running and hidingWorks() and root and mine and movable) then
        lifting, calmSince = false, nil
    else
        -- by the beast's own way to the floor under you (Features/Alerts): a beast that is near in a straight line but
        -- has no way up to you, or a long way round, is no reason to go up (owner, 2026-12-25)
        local range, away = Config.get("farm.hiderange"), Alerts.threat()
        local camped = math.max(campCount(Travel.ground or mine), 1) -- lifts here lately, this one counted
        local downAt = range + HIDE_MARGIN + CAMP_STEP * (camped - 1)
        local calm = math.min(HIDE_CALM * camped * camped, CAMP_CALM_MAX)
        if away < range then
            if not lifting then
                table.insert(liftsHere, { at = os.clock(), position = Travel.ground or mine })
            end
            lifting, calmSince = true, nil
        elseif lifting and away >= downAt then
            calmSince = calmSince or os.clock()
            if os.clock() - calmSince >= calm then
                lifting, calmSince = false, nil
            end
        else
            calmSince = nil
        end
        if lifting then
            Travel.rise() -- whatever the farm is busy with: up now (nothing happens while a flight runs)
            local measured, box, size = pcall(character.GetBoundingBox, character)
            local top = measured and box.Position.Y + size.Y / 2 or root.Position.Y + 3
            local human = character:FindFirstChildOfClass("Humanoid")
            local jump = 7.2
            if human then
                jump = human.UseJumpPower and human.JumpPower ^ 2 / (2 * workspace.Gravity) or human.JumpHeight
            end
            liftRootY = top + jump * JUMPS + REACH_MARGIN + FEET
            if os.clock() - liftShown > 0.25 then
                liftShown = os.clock()
                local reading = Alerts.reading
                say(("Above the beast: %s (down at %d%s)"):format(reading and reading.short or
                    ("%d studs"):format(math.floor(across(root.Position, mine))), downAt,
                    calm > HIDE_CALM and (", away %d s"):format(calm) or ""))
            end
        end
    end
    if lifting and not was then
        liftStatus = Autofarm.status:sub(1, 16) ~= "Above the beast:" and Autofarm.status or nil -- never an old lift line
        Autofarm.hidden += 1
        Logger.info(("Autofarm: beast close, up out of its reach (root at y %d)"):format(math.floor(liftRootY or 0)))
    elseif was and not lifting then
        say(liftStatus or "Going on")
    end
end

Alerts.landing = function()
    return Travel.ground -- the beast's way is asked to where the flight comes down, not to the roof it is over
end

Travel.liftFor = function(spot)
    if not lifting or not liftRootY then
        return 0
    end
    return math.max(0, liftRootY - spot.Y)
end

waitOutBeast = function(trigger, stop)
    if not lifting then
        return false
    end
    Travel.tween(trigger.Position, stop) -- holds over the trigger, lifted, and lands on it when the beast is gone
    return true
end

-- No computer is needed any more (ComputersLeft 0): seen live 2026-12-25, the farmer went on typing at a computer that
-- no longer counted after another survivor had finished the last one ("FIND AN EXIT").
local function allDone()
    local left = Facility.round().computersLeft
    return left ~= nil and left <= 0
end

local function hack(computer, stop)
    local triggers = byDistance(Facility.triggers(computer.model, "ComputerTrigger"), myPosition(), function(part)
        return part.Position
    end)
    for _, trigger in ipairs(triggers) do
        if not taken(trigger) then
            say("Hacking a computer")
            local ok, why = useTrigger(trigger, function()
                return hackedState(computer.model) or allDone() or (not hidingWorks() and beastTooClose())
            end, stop, HACK_LIMIT)
            if ok and hackedState(computer.model) then
                Autofarm.hacked += 1
                Logger.info("Autofarm: computer hacked")
                return true
            elseif ok and allDone() then -- the others finished the last one needed: on to the exit
                return false
            elseif ok then -- the beast came (Normal mode)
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

-- Opens an exit itself (owner, 2026-12-25: "so it doesnt rely on anyone for door opening") and, with `through`, escapes
-- through it. An open exit is used as it is; otherwise the nearest one whose trigger is free, never waiting at an
-- exit somebody else is opening (its trigger is gone meanwhile, its light yellow).
local function escape(stop, through)
    local mine = myPosition()
    if not mine then
        return
    end
    local open, closed = nil, nil
    for _, exit in ipairs(Facility.exits(Facility.map())) do
        if (skipped[exit.model] or 0) < os.clock() then
            local distance = (exit.part.Position - mine).Magnitude
            if exit.open then
                if not open or distance < open.distance then
                    open = { exit = exit, distance = distance }
                end
            else
                local trigger = Facility.triggers(exit.model, "ExitDoorTrigger")[1]
                if trigger and not taken(trigger) and (not closed or distance < closed.distance) then
                    closed = { exit = exit, distance = distance, trigger = trigger }
                end
            end
        end
    end
    if not open and not closed then
        say("Waiting for an exit")
        return
    end
    if not open then
        local exit, trigger = closed.exit, closed.trigger
        say("Opening the exit")
        opened[exit.model] = trigger.Position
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
        Logger.info("Autofarm: exit opened")
        open = { exit = exit }
    end
    if not through then
        say("All computers done, an exit is open")
        return
    end
    local exit = open.exit
    local area = Facility.exitArea(exit.model)
    if area then
        say("Escaping")
        local inside = opened[exit.model] or exit.part.Position -- where the exit was opened from, else its light
        Travel.to(area.Position, stop)
        if stop() or lifting then
            return -- the next pass waits the beast out first
        end
        -- The server counts an escape on a touch of ExitArea. Landed inside it after a flight and standing still, it
        -- was not counted (live 2026-12-25, twice): so a few studs back towards the inside on foot, then through it.
        local root, human = Facility.root(me()), me().Character and me().Character:FindFirstChildOfClass("Humanoid")
        if root and human then
            local away = Vector3.new(inside.X - area.Position.X, 0, inside.Z - area.Position.Z)
            away = away.Magnitude > 0.5 and away.Unit or -area.CFrame.LookVector
            local function walk(point, seconds)
                local started = os.clock()
                while os.clock() - started < seconds and Facility.stat(me(), "Escaped") ~= true and not stop()
                    and not lifting do
                    human:MoveTo(Vector3.new(point.X, root.Position.Y, point.Z))
                    if Vector3.new(point.X - root.Position.X, 0, point.Z - root.Position.Z).Magnitude < 1.5 then
                        return
                    end
                    task.wait(0.1)
                end
            end
            walk(area.Position + away * ESCAPE_RUNUP, 1.5)
            walk(area.Position - away * 4, 3)
        end
        if Facility.stat(me(), "Escaped") ~= true then
            skipped[exit.model] = os.clock() + UNREACHABLE_FOR
            Logger.info("Autofarm: walked through the exit, not escaped")
        else
            Autofarm.escaped += 1
            Logger.info("Autofarm: escaped")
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

--[[
    The beast (owner, 2026-12-25: "make it work as a beast, blatant and normal ... super smart pathfinding to make sure all
    players are caught"). The game's own beast code (Character.Hammer.LocalClubScript, read live): a click fires
    HammerEvent("HammerClick", true) and runs OnClick, which swings the hammer; its Handle touching another player sends
    HammerEvent("HammerHit", part). A survivor knocked down (stat Ragdoll, Health > 0) is tied up with
    HammerEvent("HammerTieUp", part, position) when the beast's head is within 6 studs of the part; the beast then carries
    them (its CarriedTorso value is set) and puts them in an empty freeze pod with the pod's trigger + E ("Trap",
    PodTrigger ActionSign 30). Each loop: carrying -> nearest empty pod; somebody down -> tie up; else the best survivor:
    the nearest, with those freeing a teammate, hacking (they stand still) or near an exit first, and the same target
    kept unless another is clearly better. With nobody to catch it waits by a pod with somebody in it (rescuers come).
]]
local HIT_REACH = 3.5 -- studs across the ground at which the swing starts (the hammer is a short reach)
local TIE_REACH = 4.5 -- studs: the game's tie-up ray is 6 long from the head
local KEEP_TARGET = 0.7 -- another survivor has to score this much better to take over
local GIVE_UP_CHASE = 45 -- s on one survivor before trying another for a while
local beastTarget, beastTargetSince, beastSkip = nil, 0, {}
-- The carry only lasts a while; when it breaks the survivor is still right there (owner, 2026-12-25): that survivor is
-- the target again at once, before anybody else, for DROPPED_FOR s.
local DROPPED_FOR = 12
local dropped, droppedAt = nil, 0
Autofarm.caught = 0

local function beastStat(player, name)
    return Facility.stat(player, name)
end

local function hammerParts()
    local character = me().Character
    local hammer = character and character:FindFirstChild("Hammer")
    return hammer, hammer and hammer:FindFirstChild("HammerEvent"), hammer and hammer:FindFirstChild("LocalClubScript")
end

local function carrying()
    local character = me().Character
    local value = character and character:FindFirstChild("CarriedTorso")
    return value ~= nil and value.Value ~= nil
end

-- Survivors still to catch: in the round, not frozen, not out.
local function prey()
    local list = {}
    local map = Facility.map()
    for _, player in ipairs(Players:GetPlayers()) do
        local root = player ~= me() and Facility.root(player)
        if root and not Facility.isBeast(player) and Facility.inRound(player) and beastStat(player, "Captured") ~= true
            and beastStat(player, "Escaped") ~= true and Facility.inMap(map, root.Position) then
            table.insert(list, { player = player, root = root, down = beastStat(player, "Ragdoll") == true })
        end
    end
    return list
end

local function score(entry, mine, map)
    local distance = (entry.root.Position - mine).Magnitude
    local factor = 1
    if beastStat(entry.player, "CurrentAnimation") == "Typing" then
        factor *= 0.6 -- standing still at a computer
    end
    for _, pod in ipairs(Facility.pods(map)) do
        if pod.occupied and (pod.part.Position - entry.root.Position).Magnitude < 15 then
            factor *= 0.4 -- about to free somebody
            break
        end
    end
    for _, exit in ipairs(Facility.exits(map)) do
        if (exit.part.Position - entry.root.Position).Magnitude < 30 then
            factor *= 0.6 -- about to get out
            break
        end
    end
    if entry.player == beastTarget then
        factor *= KEEP_TARGET
    end
    return distance * factor
end

local function pickPrey(list)
    local mine, map = myPosition(), Facility.map()
    if dropped and os.clock() - droppedAt < DROPPED_FOR then
        for _, entry in ipairs(list) do
            if entry.player == dropped then
                if beastTarget ~= dropped then
                    beastTarget, beastTargetSince = dropped, os.clock()
                end
                return entry
            end
        end
    end
    local best, bestScore = nil, math.huge
    for _, entry in ipairs(list) do
        if (beastSkip[entry.player] or 0) < os.clock() then
            local value = score(entry, mine, map)
            if value < bestScore then
                best, bestScore = entry, value
            end
        end
    end
    if best and best.player ~= beastTarget then
        beastTarget, beastTargetSince = best.player, os.clock()
    end
    return best
end

-- Faces the survivor and swings the way a click does (the game's own OnClick through getsenv).
local function swing(target)
    local hammer, event, club = hammerParts()
    local root = Facility.root(me())
    local human = me().Character and me().Character:FindFirstChildOfClass("Humanoid")
    if not (hammer and event and club and root and human) then
        return false
    end
    local look = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
    if look.Magnitude > 0.1 then
        human.AutoRotate = false
        root.CFrame = CFrame.lookAt(root.Position, root.Position + look)
    end
    local env = getsenv and select(2, pcall(getsenv, club))
    event:FireServer("HammerClick", true)
    if type(env) == "table" and type(env.OnClick) == "function" then
        pcall(env.OnClick)
    else
        Input.click() -- no getsenv: a real click in the middle of the screen
    end
    task.delay(0.6, function()
        if human.Parent then
            human.AutoRotate = true
        end
    end)
    return true
end

local function tieUp(entry)
    local _, event = hammerParts()
    local part = entry.player.Character and (entry.player.Character:FindFirstChild("Torso")
        or entry.player.Character:FindFirstChild("UpperTorso")) or entry.root
    if not event or not part then
        return false
    end
    event:FireServer("HammerTieUp", part, part.Position)
    local started = os.clock()
    while os.clock() - started < 1.5 and not carrying() do
        task.wait(0.1)
    end
    return carrying()
end

local function emptyPod(mine)
    local best, bestDistance = nil, math.huge
    for _, pod in ipairs(Facility.pods(Facility.map())) do
        if pod.trigger and not pod.occupied then
            local distance = (pod.trigger.Position - mine).Magnitude
            if distance < bestDistance then
                best, bestDistance = pod, distance
            end
        end
    end
    return best
end

local function beastCanPlay()
    local player = me()
    local root = Facility.root(player)
    return running and Config.get("farm.beast") and Facility.round().active and Facility.isBeast(player)
        and root ~= nil and Facility.inMap(Facility.map(), root.Position)
end

local function beastStep()
    local stop = function()
        return not beastCanPlay()
    end
    local mine = myPosition()
    if not mine then
        return
    end
    if carrying() then
        local pod = emptyPod(mine)
        if not pod then
            say("Beast: no empty freeze pod")
            task.wait(0.5)
            return
        end
        local torso = me().Character.CarriedTorso.Value
        local victim = torso and Players:GetPlayerFromCharacter(torso.Parent)
        say("Beast: to a freeze pod" .. (victim and (" with " .. victim.DisplayName) or ""))
        local ok, why = useTrigger(pod.trigger, function()
            return not carrying() or (victim ~= nil and beastStat(victim, "Captured") == true)
        end, function()
            return stop() or not carrying() -- dropped on the way: no trip to the pod for nobody
        end, 10)
        task.wait(0.3)
        if victim and beastStat(victim, "Captured") == true then
            Autofarm.caught += 1
            Logger.info("Autofarm: froze " .. victim.DisplayName)
        else
            Logger.info(("Autofarm: freezing did not work (%s, still carrying: %s)"):format(
                ok and "the carry ended" or tostring(why), tostring(carrying())))
            if victim and not carrying() then
                dropped, droppedAt = victim, os.clock() -- after them again, they are still close
                beastTarget, beastTargetSince = victim, os.clock()
                beastSkip[victim] = nil
            end
        end
        return
    end
    local list = prey()
    local downed = {}
    for _, entry in ipairs(list) do
        if entry.down then
            table.insert(downed, entry)
        end
    end
    local entry = pickPrey(#downed > 0 and downed or list)
    if not entry then
        -- nobody left to catch: wait by a pod with somebody in it, rescuers come there
        for _, pod in ipairs(Facility.pods(Facility.map())) do
            if pod.occupied then
                say("Beast: guarding a freeze pod")
                Travel.to(pod.part.Position + Vector3.new(0, 0, 6), stop)
                task.wait(0.5)
                return
            end
        end
        say("Beast: nobody to catch")
        task.wait(0.5)
        return
    end
    local name = entry.player.DisplayName
    if os.clock() - beastTargetSince > GIVE_UP_CHASE and not entry.down then
        beastSkip[entry.player] = os.clock() + 20 -- cannot get at them: another one for a while
        beastTarget = nil
        return
    end
    local reach = entry.down and TIE_REACH or HIT_REACH
    say((entry.down and "Beast: tying up " or "Beast: chasing ") .. name)
    local function where()
        local root = Facility.root(entry.player)
        local valid = root and beastStat(entry.player, "Captured") ~= true and beastStat(entry.player, "Escaped") ~= true
            and Facility.inRound(entry.player)
        return valid and root.Position or nil
    end
    if not Travel.chase(where, function()
        return stop() or carrying() or (not entry.down and beastStat(entry.player, "Ragdoll") == true)
    end, reach) then
        return
    end
    if entry.down or beastStat(entry.player, "Ragdoll") == true then
        if tieUp(entry) then
            Logger.info("Autofarm: tied up " .. name)
        end
    else
        local at = where()
        if at then
            swing(at)
            task.wait(0.5)
        end
    end
end

-- Can the character be moved at all right now? Also during the settle after arriving, when no task starts yet: the
-- beast lift must not wait for that (seen live 2026-12-25: the beast hit a freshly started copy in those 2 s).
local function canMove()
    local ok, why = canPlay()
    return ok or why == "Round starting"
end

--[[
    Wait before each computer (owner, 2026-12-25: "its getting to computers wayy too fast maybe get it to a safe spot
    before having a delay wait time like 5-20s"): `farm.delay` s (+-25 %, so it is never the same) before the trip to
    every computer, the first of the round too, standing where the beast is no danger by its way to you
    (Features/Alerts); when it is Close or Danger, Normal first goes to the computer or exit farthest from it, Blatant
    lets the lift deal with it. 0 = no wait. The wait is a few short loop steps, so the lift is never held up.
]]
local waitUntil = nil -- os.clock() when the next computer trip may start, nil = no wait running
--[[
    Down (owner, 2026-12-25: "when its down make it give up on tweening since its useless, wait until it gets up then
    tween it to safe spot if close to beast"): while knocked down nothing moves (canPlay says "Down": no flight, no
    lift, any flight is ended). When it is up again and the beast is Close or Danger by its way to you, it first goes
    to the computer or exit farthest from the beast (Blatant flies, lifted where it has to), then waits there as
    before the next computer.
]]
local wasDown = false

local function dangerNow()
    local reading = Alerts.reading
    return reading ~= nil and (reading.danger == "Danger" or reading.danger == "Close")
end

-- Not a moment for a restart (Settings' updates wait for it): down, lifted, or the beast close by its way.
function Autofarm.unsafe()
    if not running then
        return false
    end
    return lifting or Facility.stat(me(), "Ragdoll") == true or dangerNow()
end
--[[
    Hiding while it waits (owner, 2026-12-25: "when its waiting, make it hide somewhere safe bruh instead of just
    standing there"): Game/HideSpots picks the place (far from the beast, out of its sight, walled in, by the next
    computer; a vent in Blatant, where the beast cannot follow). Only a place a survivor can walk to counts (a route is
    planned to it; a vent is flown into). It goes there by the farm's mode and waits; when the beast comes Close or in
    Danger by its way to you, or can see you within SEEN studs, that place is left alone for AVOID_FOR s and another
    is taken.
]]
local SEEN = 70 -- studs: seen from closer than this, the hiding place does not hide
local AVOID_FOR = 25 -- s a place found unsafe is not taken again
local TRIES = 4 -- places checked for a way there
local HIDE_SEARCH = 8000 -- cells searched for the way to one (about a 180-stud radius): a place nobody can walk to ends early
local hide = { spot = nil, since = 0, avoid = {} }

local function beastRoot()
    local beast = Facility.beast()
    local root = beast and beast ~= me() and Facility.root(beast)
    return root and root.Position or nil
end

local function exposed()
    local reading = Alerts.reading
    return reading ~= nil and (reading.danger == "Danger" or reading.danger == "Close"
        or (reading.sees and reading.distance < SEEN))
end

-- The best hiding place you can get to, or nil.
local function findHideSpot(near)
    local root = Facility.root(me())
    if not root then
        return nil
    end
    local blatant = Config.get("farm.mode") == "Blatant"
    local list = HideSpots.pick({ from = root.Position, beast = beastRoot(), near = near, vents = blatant, avoid = hide.avoid })
    NavLinks.ensure(Facility.map())
    local tried = 0
    for _, spot in ipairs(list) do
        if spot.vent then
            return spot -- flown into; the beast cannot get in
        end
        tried += 1
        -- can a survivor walk there at all? Without the beast: the planner closes the cells round it, so from beside
        -- the beast every search fails (seen live). The steps are the trip there (no second search).
        local ok, steps = pcall(NavGrid.plan, root.Position, spot.position + Vector3.new(0, 3, 0), { maxNodes = HIDE_SEARCH })
        if ok and steps then
            spot.steps = steps
            return spot
        end
        hide.avoid[spot.key] = os.clock() + 30 -- no way there from here
        if tried >= TRIES then
            break
        end
    end
    return nil
end

local function delayDone(stop, computer)
    local seconds = Config.get("farm.delay") or 0
    if seconds <= 0 then
        return true
    end
    if not waitUntil then
        waitUntil = os.clock() + seconds * (0.75 + math.random() * 0.5)
        hide.spot = nil -- a new place for every wait
    end
    local left = waitUntil - os.clock()
    if left <= 0 then
        hide.spot = nil
        return true
    end
    HideSpots.ensure(Facility.map())
    local reading = Alerts.reading
    local beastText = reading and (" (beast: " .. reading.short .. ")") or ""
    if hide.spot and exposed() and os.clock() - hide.since > 1.5 then
        hide.avoid[hide.spot.key] = os.clock() + AVOID_FOR
        Logger.info("Autofarm: hiding place found out, another one")
        hide.spot = nil
    end
    if not hide.spot then
        local ready = HideSpots.ready()
        if ready then
            hide.spot = findHideSpot(computer and computer.screen.Position)
            hide.since = os.clock()
        end
    end
    local spot = hide.spot
    if spot then
        local function leave()
            return stop() or os.clock() >= waitUntil or (exposed() and os.clock() - hide.since > 1.5)
        end
        if spot.vent then
            if not Travel.near(spot.position, 2) then
                say("Hiding: to a vent" .. beastText)
                -- in by the nearer opening (a place to stand, so the route search ends), then straight into the middle
                local root = Facility.root(me())
                local via = spot.entries and root and spot.entries[1]
                if via and (spot.entries[2] - root.Position).Magnitude < (via - root.Position).Magnitude then
                    via = spot.entries[2]
                end
                Travel.hover(spot.position + Vector3.new(0, 1.5, 0), leave, via and via + Vector3.new(0, 3, 0))
            end
        elseif not Travel.near(spot.position + Vector3.new(0, 3, 0), 3) then
            say("Hiding: to a place " .. spot.why)
            if spot.steps and not spot.used then
                spot.used = true -- the planned steps once; after that (pushed off, a stop) the usual way
                Travel.along(spot.steps, leave)
            else
                Travel.to(spot.position + Vector3.new(0, 3, 0), leave)
            end
        end
        say(("Hiding%s, %d s before the next computer%s"):format(spot.vent and " in a vent" or "",
            math.ceil(math.max(left, 0)), beastText))
    else
        if exposed() and not hidingWorks() then
            flee(stop)
        end
        say(("Waiting %d s before the next computer%s"):format(math.ceil(left),
            HideSpots.ready() and beastText or " (looking for hiding places)"))
    end
    task.wait(0.25)
    return false
end

local function farmLoop()
    local function stop()
        return not running or rescuing or not canPlay()
    end
    local function moveStop()
        return not running or rescuing or not canMove()
    end
    while running do
        HideSpots.ensure(Facility.map()) -- the floors of a new map are surveyed while the round starts
        local ok, why = canPlay()
        if beastCanPlay() then
            beastStep()
        elseif rescuing then
            task.wait(0.5)
        elseif lifting and canMove() then -- whatever it is doing between tasks: up out of reach until the beast is gone
            Travel.tween(myPosition(), moveStop)
        elseif ok and wasDown then
            wasDown = false
            waitUntil = nil -- the safe spot first, then the usual wait
            if dangerNow() then
                say("Up again: away from the beast")
                Logger.info("Autofarm: up again with the beast close, to a safe spot")
                flee(stop)
            end
        elseif not ok then
            wasDown = why == "Down" or (wasDown and why == "Round starting")
            waitUntil = nil -- a new round, frozen, down: the wait starts over
            Travel.land() -- a hover from hiding is not left on while the round is over, you are frozen ...
            say(why)
            task.wait(0.5)
        else
            local left = Facility.round().computersLeft
            if left and left > 0 then
                local computer = pickComputer()
                if computer and not delayDone(stop, computer) then
                    continue -- standing safe for a while first; back round the loop so the lift can act
                elseif computer then
                    hack(computer, stop)
                    waitUntil = nil -- the next computer waits again
                elseif beastTooClose() and not hidingWorks() then
                    flee(stop)
                else
                    say(beastAt() and Config.get("farm.avoid") and "Waiting: the beast is by every computer left" or "No free computer")
                    task.wait(0.5)
                end
            else
                escape(stop, Config.get("farm.escape")) -- an exit is opened either way, walked through only with the switch
                task.wait(0.3)
            end
        end
    end
end

function Autofarm.setEnabled(on)
    running = on
    TaskManager:Cancel("autofarm")
    Travel.land() -- the cancelled thread may have been in the middle of a flight
    lifting, calmSince = false, nil
    TaskManager:Cancel("autofarm.beast")
    if on then
        TaskManager:Add("autofarm.beast", RunService.Heartbeat:Connect(watchBeast))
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
