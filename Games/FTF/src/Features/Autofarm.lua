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
local function useTrigger(trigger, done, stop, limit)
    if not Travel.to(trigger.Position, stop) then
        return false, stop() and "stopped" or "could not get there"
    end
    local player = me()
    local started = os.clock()
    while Facility.stat(player, "OnTrigger") ~= true do
        if stop() then
            return false, "stopped"
        end
        if waitOutBeast(trigger, stop) then
            started = os.clock()
        elseif os.clock() - started > 1.5 then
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
        RunService.Heartbeat:Wait()
    end
    Input.pressE()
    local lastPress, began = os.clock(), os.clock()
    while not done() do
        if stop() then
            return false, "stopped"
        elseif os.clock() - began > limit then
            return false, "took too long"
        end
        local up = os.clock()
        if waitOutBeast(trigger, stop) then
            began += os.clock() - up
            lastPress = 0 -- press again as soon as it stands in the trigger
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
        RunService.Heartbeat:Wait() -- every frame: the beast is noticed at once
    end
    return true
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
local REACH_MARGIN = 7 -- studs over the beast's jump that its hammer is assumed to reach: NOT measured, a guess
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
        local range, away = Config.get("farm.hiderange"), across(root.Position, mine)
        if away < range then
            lifting, calmSince = true, nil
        elseif lifting and away >= range + HIDE_MARGIN then
            calmSince = calmSince or os.clock()
            if os.clock() - calmSince >= HIDE_CALM then
                lifting, calmSince = false, nil
            end
        else
            calmSince = nil
        end
        if lifting then
            local measured, box, size = pcall(character.GetBoundingBox, character)
            local top = measured and box.Position.Y + size.Y / 2 or root.Position.Y + 3
            local human = character:FindFirstChildOfClass("Humanoid")
            local jump = 7.2
            if human then
                jump = human.UseJumpPower and human.JumpPower ^ 2 / (2 * workspace.Gravity) or human.JumpHeight
            end
            liftRootY = top + jump + REACH_MARGIN + FEET
            if os.clock() - liftShown > 0.25 then
                liftShown = os.clock()
                say(("Above the beast: %d studs away (down at %d)"):format(math.floor(away), range + HIDE_MARGIN))
            end
        end
    end
    if lifting and not was then
        liftStatus = Autofarm.status
        Autofarm.hidden += 1
        Logger.info(("Autofarm: beast close, up out of its reach (root at y %d)"):format(math.floor(liftRootY or 0)))
    elseif was and not lifting then
        say(liftStatus or "Going on")
    end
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

-- Can the character be moved at all right now? Also during the settle after arriving, when no task starts yet: the
-- beast lift must not wait for that (seen live 2026-12-25: the beast hit a freshly started copy in those 2 s).
local function canMove()
    local ok, why = canPlay()
    return ok or why == "Round starting"
end

local function farmLoop()
    local function stop()
        return not running or rescuing or not canPlay()
    end
    local function moveStop()
        return not running or rescuing or not canMove()
    end
    while running do
        local ok, why = canPlay()
        if rescuing then
            task.wait(0.5)
        elseif lifting and canMove() then -- whatever it is doing between tasks: up out of reach until the beast is gone
            Travel.tween(myPosition(), moveStop)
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
