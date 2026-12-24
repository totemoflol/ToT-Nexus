--[[
    Features/Farming/Convert.lua
    Converts pollen to honey when the bag is full (Atlas "honey conversion +
    hive balloon conversion").

    Flow (same as Atlas):
      1. Bag reaches convert.convertHoneyAt % (and, with Wait Before Converting on,
         timeToWait seconds later: Atlas's switch + seconds are one feature).
      2. Optional instant converter: an item (PlayerActivesCommand) or a machine on the map.
      3. Otherwise travel to the hive (LocalPlayer.SpawnPos), read the
         Activate button and press E when it says "Make Honey".
      4. Wait until pollen is 0, then optionally wait for the hive balloon.
      5. Optional Honey Mask while converting; puts the default mask back.

    Runs as a Runner job with the highest farming priority, so Autofarm
    hands over the character automatically when the bag is full.

    Options (Atlas convert.*, from its handlers 119-123; see CLAUDE.md):
      convertHoney          master switch (off: only the hive balloon, if on)
      alwaysConvertBalloon  empty the hive balloon on every trip
      convert6xBubbleBloat  empty the hive balloon while Bubble Bloat is x6
      instantType           the Micro-Converter item, a machine on the map (1 ticket, 15 min
                            each) or the nearest one that is ready (Convert.readyMachine)
      keeptickets           the machines leave this many tickets
      coconut / coconutAt   use a Coconut item at that bag % (a separate loop,
                            Convert.coconutStep; Autofarm catches the coconut)
      resetWhenConverting   respawn (Health = 0) when more than 9 studs from
                            the hive, to arrive at once
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local FarmState = require("Features/Farming/FarmState")
local Stats = require("Features/Home/Stats")
local Binder = require("Features/Binder")
local TaskManager = require("Core/TaskManager")
local Pace = require("Core/Pace")
local GameModules = require("Game/GameModules")
local Player = require("Game/Player")
local Hive = require("Game/Hive")
local Input = require("Game/Input")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")
local Data = require("Game/Data")
local Toys = require("Game/Toys")

local Convert = {}

local converting = false
local requested = false -- Convert Now was pressed
local fullSince = nil
local MAX_CONVERT_SECONDS = 600

-- Convert Honey off still allows the hive balloon.
local function conversionWanted()
    return Config.get("convert.convertHoney") ~= false or Config.get("convert.convertHiveBalloon") == true
end

-- Wait Before Converting (a switch, as in Atlas) with Time To Wait (its seconds).
local function waitSeconds()
    if Config.get("convert.waitBeforeConverting") ~= true then
        return 0
    end
    return math.max(tonumber(Config.get("convert.timeToWait")) or 0, 0)
end

local function bagIsFull()
    if not conversionWanted() then
        fullSince = nil
        return false
    end
    local full = Player.pollenPercent() >= Config.get("convert.convertHoneyAt") and Player.pollen() > 0
    if not full then
        fullSince = nil
        return false
    end
    fullSince = fullSince or os.clock()
    return os.clock() - fullSince >= waitSeconds()
end

function Convert.isConverting()
    return converting
end

local function wearMask(name)
    if name and name ~= "None" and name ~= "" then
        Remotes.equip(name, "Accessory")
    end
end

-- Instant Converter: an item (Micro-Converter, works anywhere) or one of the machines on the map
-- (workspace.Toys: 1 ticket, 15 minutes each, used like any toy: stand there and press Activate).
local function bagEmptied(before, job)
    local deadline = Pace.clock() + 3
    while Pace.clock() < deadline and Runner.shouldContinue(job) do
        if Player.pollen() < before * 0.5 then
            return true
        end
        task.wait(0.25)
    end
    return false
end

-- The nearest machine that can be used now, of all or only `name`; nil when there is none.
function Convert.readyMachine(name)
    local tickets = GameModules.itemCount("Ticket")
    local best, bestDistance = nil, math.huge
    for _, machine in ipairs(Data.ConverterMachines) do
        local position = (name == Data.NEAREST_CONVERTER or name == machine) and Toys.platformPosition(machine)
        if position and not Movement.isBlocked(position) then
            local cost = Toys.get(machine):FindFirstChild("CostAmount")
            local price = cost and tonumber(cost.Value) or 1
            local distance = Movement.distanceTo(position)
            if distance < bestDistance and tickets - price >= (tonumber(Config.get("convert.keeptickets")) or 0)
                and Toys.cooldownLeft(machine) <= 0 and not Toys.blockedReason(machine) then
                best, bestDistance = machine, distance
            end
        end
    end
    return best
end

local function tryInstantConverter(job)
    local converter = Config.get("convert.instantType")
    local before = Player.pollen()
    if converter == Data.NEAREST_CONVERTER or table.find(Data.ConverterMachines, converter) then
        converter = Convert.readyMachine(converter)
        if not converter then
            return false -- cooling down or no tickets to spare: the hive
        end
        Runner.setStatus("Going to the " .. converter)
        if not Toys.activate(converter, function()
            return Runner.shouldContinue(job)
        end) then
            return false
        end
    elseif GameModules.itemCount(converter) < 1 or not Remotes.useItem(converter) then
        return false
    end
    if bagEmptied(before, job) then
        Logger.info("Converted with the " .. converter)
        return true
    end
    return false
end

local function startHoneyMaking()
    local text = Input.activateText(2)
    if text then
        local lower = string.lower(text)
        if string.find(lower, "stop making honey", 1, true) then
            return true -- already converting
        end
        if string.find(lower, "make honey", 1, true) then
            return Input.pressActivateButton(1)
        end
        return false
    end
    -- No Activate button visible: fall back to the hive command remote.
    local ok = Remotes.event("PlayerHiveCommand", "ToggleHoneyMaking")
    return ok
end

-- Reset When Converting: dying puts the character back on the hive's spawn pad, which is
-- quicker than walking when the field is far. Atlas does it when more than 9 studs from
-- the hive (Health = 0, then waits for CharacterAdded). Returns true when a new character
-- stands there.
local RESET_FROM = 9
local RESPAWN_WAIT = 12

local function resetToHive(hivePosition)
    if Movement.distanceTo(hivePosition) <= RESET_FROM then
        return false
    end
    local humanoid = Player.humanoid()
    local before = Player.character()
    if not humanoid or humanoid.Health <= 0 then
        return false
    end
    Runner.setStatus("Resetting to reach the hive")
    Logger.info("Reset: respawning at the hive to convert")
    humanoid.Health = 0
    local deadline = Pace.clock() + RESPAWN_WAIT
    while Pace.clock() < deadline do
        local character = Player.character()
        if character and character ~= before and Player.alive() then
            task.wait(0.6) -- let the new character settle
            return true
        end
        task.wait(0.1)
    end
    return false
end

-- The way to the hive is never given up as "locked", and when it fails HIVE_TRIES times in a row the
-- character respawns there: with a full bag nothing else can go on.
local HIVE_TRIES = 3
local failedTrips = 0

local function goToHive(hivePosition, go)
    local arrived, why = Movement.to(hivePosition, {
        tolerance = 5,
        label = "the hive",
        neverLocked = true,
        shouldContinue = go,
    })
    if arrived then
        failedTrips = 0
        return true
    end
    if why == "cancelled" then
        return false
    end
    failedTrips += 1
    if failedTrips >= HIVE_TRIES then
        failedTrips = 0
        Logger.warn(("Could not get to the hive %d times: respawning there"):format(HIVE_TRIES))
        return resetToHive(hivePosition)
    end
    Runner.setStatus("Could not get to the hive; trying again")
    local resume = os.clock() + 3
    while os.clock() < resume and go() do
        task.wait(0.5)
    end
    return false
end

-- Makes honey until the bag is empty (or MAX_CONVERT_SECONDS passed). False when it has to stop.
local STANDSTILL_SECONDS = 30

local function emptyBag(hivePosition, go)
    local deadline = os.clock() + MAX_CONVERT_SECONDS
    local lastPress = -math.huge
    local lowest, lowestAt = Player.pollen(), os.clock()
    while Player.pollen() > 0 and os.clock() < deadline do
        if not go() then
            return false
        end
        local now, pollen = os.clock(), Player.pollen()
        if pollen < lowest then
            lowest, lowestAt = pollen, now
        elseif now - lowestAt > STANDSTILL_SECONDS then
            Logger.warnEvery(300, "Converting stands still: stopping honey making and starting it again")
            Input.pressActivateButton(1)
            task.wait(1)
            lowestAt, lastPress = now, -math.huge
        end
        -- Re-check the button every few seconds (honey making can stop
        -- when bees return or the player is bumped off the hive pad).
        if now - lastPress > 4 then
            if Movement.distanceTo(hivePosition) > 8 and not goToHive(hivePosition, go) then
                return false
            end
            startHoneyMaking()
            lastPress = os.clock()
        end
        task.wait(0.5)
    end
    return go()
end

-- The hive balloon, when its settings ask for it. False when it has to stop.
local function emptyBalloon(go)
    if Config.get("convert.convertHiveBalloon") ~= true then
        return true
    end
    Runner.setStatus("Converting hive balloon")
    local balloon = Hive.balloonPollen()
    local wanted = Config.get("convert.alwaysConvertBalloon") == true
        or balloon > (tonumber(Config.get("convert.convertHiveBalloonAt")) or 0)
        or (Config.get("convert.convert6xBubbleBloat") == true and Hive.bubbleBloatFill() > 0.8)
    local deadline = os.clock() + MAX_CONVERT_SECONDS
    while wanted and balloon > 0 and os.clock() < deadline do
        if not go() then
            return false
        end
        startHoneyMaking()
        task.wait(2)
        balloon = Hive.balloonPollen()
    end
    return true
end

function Convert.run(job)
    converting = true
    local function go()
        return Runner.shouldContinue(job)
    end
    local okRun, err = pcall(function()
        if Config.get("convert.instantToggle") and tryInstantConverter(job) then
            Stats.increment("conversions")
            return
        end

        local hivePosition = Player.hivePosition()
        if not hivePosition or not Hive.owned() then
            Logger.warnEvery(120, "No hive to convert at (switch on Hive > Slots And Eggs > Claim A Hive)")
            Runner.setStatus("The bag is full, but you have no hive")
            task.wait(5)
            return
        end

        if Config.get("convert.autoHoneyMask") then
            wearMask("Honey Mask")
        end

        Runner.setStatus("Converting honey")
        if Config.get("convert.resetWhenConverting") == true then
            resetToHive(hivePosition)
        end
        if not goToHive(hivePosition, go) then
            return
        end
        Runner.setStatus("Converting honey")
        task.wait(0.4)
        if not emptyBag(hivePosition, go) then
            return
        end
        task.wait(0.5) -- let the last pollen count settle before the balloon check
        if not emptyBalloon(go) then
            return
        end

        Stats.increment("conversions")
        Logger.info("Converted honey (" .. Stats.get("conversions") .. " this session)")
    end)

    if Config.get("convert.autoHoneyMask") then
        wearMask(Config.get("convert.defaultMask"))
    end
    converting = false
    requested = false
    fullSince = nil
    if not okRun then
        error(err, 0)
    end
end

-- Use Coconuts: with the bag at coconutAt % and Autofarm working, use a Coconut item (it
-- drops a big coconut into the field; catching it turns pollen into honey tokens). The
-- item has a cooldown of 10 s in Atlas (it remembers the last use), and Autofarm catches
-- the falling coconut (Autofarm.targetKinds adds "coconuts" while this is on).
local COCONUT_COOLDOWN = 10
local lastCoconut = -math.huge

function Convert.coconutStep()
    if converting or os.clock() - lastCoconut < COCONUT_COOLDOWN then
        return
    end
    if not string.find(Runner.status() or "", "^Farming") then
        return
    end
    if Player.pollen() <= 0 or Player.pollenPercent() < (tonumber(Config.get("convert.coconutAt")) or 85) then
        return
    end
    local count = GameModules.itemCount("Coconut")
    if count <= 0 then
        return
    end
    lastCoconut = os.clock()
    Remotes.useItem("Coconut")
    Logger.info(("Used a Coconut at %d%% bag (%d left)"):format(Player.pollenPercent(), count - 1))
end

function Convert.init()
    Binder.toggle("convert.coconut", function()
        TaskManager:Loop("convert.coconut", 1, Convert.coconutStep)
    end, function()
        TaskManager:Cancel("convert.coconut")
    end)
    Runner.register({
        Name = "Converting",
        Priority = 100,
        TripPauseMax = 0, -- waits by itself (goToHive)
        Ready = function()
            return requested or (FarmState.wantsConvert() and not FarmState.noConvert() and (converting or bagIsFull()))
        end,
        Run = Convert.run,
    })
end

-- The Convert Now button: the next thing the character does, also with Autofarm off.
function Convert.convertNow()
    if Runner.isPaused() then
        return false, "Stop Everything is on"
    elseif not (Player.hivePosition() and Hive.owned()) then
        return false, "you have no hive"
    elseif Player.pollen() <= 0 then
        return false, "the bag is empty"
    end
    requested = true
    return true
end

return Convert
