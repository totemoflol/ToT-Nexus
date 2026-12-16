--[[
    Features/Farming/Convert.lua
    Converts pollen to honey when the bag is full (Atlas "honey conversion +
    hive balloon conversion").

    Flow (same as Atlas):
      1. Bag reaches convert.convertHoneyAt % (and, with Wait Before Converting on,
         timeToWait seconds later: Atlas's switch + seconds are one feature).
      2. Optional instant converter (PlayerActivesCommand).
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
      convertField          use the instant converter from the field; off
                            walks to a converter toy (Instant Converter ...)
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
local GameModules = require("Game/GameModules")
local Player = require("Game/Player")
local Hive = require("Game/Hive")
local Input = require("Game/Input")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")

local Convert = {}

local converting = false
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

-- Instant converters that are toys stand somewhere on the map (workspace.Toys[name].Platform);
-- Atlas goes within 20 studs of one unless Convert In Field is on. Items such as the
-- Micro-Converter have no platform and work anywhere.
local TOY_REACH = 12

local function approachConverterToy(converter, job)
    if Config.get("convert.convertField") == true then
        return true
    end
    local toys = workspace:FindFirstChild("Toys")
    local toy = toys and toys:FindFirstChild(converter)
    local platform = toy and toy:FindFirstChild("Platform")
    if not platform or not platform:IsA("BasePart") then
        return true
    end
    if Movement.distanceTo(platform.Position) <= TOY_REACH then
        return true
    end
    Runner.setStatus("Walking to the " .. converter)
    local ok = Movement.to(platform.Position + Vector3.new(0, 3, 0), {
        tolerance = TOY_REACH - 4,
        label = converter,
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    return ok == true
end

local function tryInstantConverter(job)
    local converter = Config.get("convert.instantType")
    if not approachConverterToy(converter, job) then
        return false
    end
    local before = Player.pollen()
    local ok = Remotes.useItem(converter)
    if not ok then
        return false
    end
    local deadline = os.clock() + 3
    while os.clock() < deadline and Runner.shouldContinue(job) do
        if Player.pollen() < before * 0.5 then
            Logger.info("Converted with " .. converter)
            return true
        end
        task.wait(0.25)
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
    local deadline = os.clock() + RESPAWN_WAIT
    while os.clock() < deadline do
        local character = Player.character()
        if character and character ~= before and Player.alive() then
            task.wait(0.6) -- let the new character settle
            return true
        end
        task.wait(0.1)
    end
    return false
end

function Convert.run(job)
    converting = true
    local okRun, err = pcall(function()
        if Config.get("convert.instantToggle") and tryInstantConverter(job) then
            Stats.increment("conversions")
            return
        end

        local hivePosition = Player.hivePosition()
        if not hivePosition or not Hive.owned() then
            Logger.warn("No hive to convert at (enable Hive > Auto claim hive)")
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
        if not Movement.to(hivePosition, { tolerance = 5 }) then
            return
        end
        task.wait(0.4)

        local deadline = os.clock() + MAX_CONVERT_SECONDS
        local lastPress = 0
        while Player.pollen() > 0 and os.clock() < deadline do
            if not Player.alive() or not FarmState.wantsConvert() then
                return
            end
            -- Re-check the button every few seconds (honey making can stop
            -- when bees return or the player is bumped off the hive pad).
            if os.clock() - lastPress > 4 then
                if Movement.distanceTo(hivePosition) > 8 then
                    Movement.to(hivePosition, { tolerance = 5 })
                end
                startHoneyMaking()
                lastPress = os.clock()
            end
            task.wait(0.5)
        end

        task.wait(0.5) -- let the last pollen count settle before the balloon check

        if Config.get("convert.convertHiveBalloon") then
            Runner.setStatus("Converting hive balloon")
            local threshold = Config.get("convert.convertHiveBalloonAt")
            local balloonDeadline = os.clock() + MAX_CONVERT_SECONDS
            local balloon = Hive.balloonPollen()
            local always = Config.get("convert.alwaysConvertBalloon") == true
            local bloatAtSix = Config.get("convert.convert6xBubbleBloat") == true and Hive.bubbleBloatFill() > 0.8
            if balloon > 0 and (always or bloatAtSix or balloon > threshold) then
                while balloon > 0 and os.clock() < balloonDeadline do
                    if not Player.alive() or not FarmState.wantsConvert() then
                        return
                    end
                    startHoneyMaking()
                    task.wait(2)
                    balloon = Hive.balloonPollen()
                end
            end
        end

        Stats.increment("conversions")
        Logger.info("Converted honey (" .. Stats.get("conversions") .. " this session)")
    end)

    if Config.get("convert.autoHoneyMask") then
        wearMask(Config.get("convert.defaultMask"))
    end
    converting = false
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
    local stats = GameModules.stats()
    local count = stats and type(stats.Eggs) == "table" and tonumber(stats.Eggs.Coconut) or 0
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
        Ready = function()
            return FarmState.wantsConvert() and not FarmState.noConvert() and (converting or bagIsFull())
        end,
        Run = Convert.run,
    })
end

-- Manual convert button (Farming tab): converts once even when Autofarm is off.
function Convert.convertNow()
    local hivePosition = Player.hivePosition()
    if not hivePosition then
        return false, "No hive"
    end
    Movement.to(hivePosition, { tolerance = 5 })
    task.wait(0.4)
    return startHoneyMaking()
end

return Convert
