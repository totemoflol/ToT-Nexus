--[[
    Features/Farming/Convert.lua
    Converts pollen to honey when the bag is full (Atlas "honey conversion +
    hive balloon conversion").

    Flow (same as Atlas):
      1. Bag reaches convert.convertHoneyAt % (after waitBeforeConverting s).
      2. Optional instant converter (PlayerActivesCommand).
      3. Otherwise travel to the hive (LocalPlayer.SpawnPos), read the
         Activate button and press E when it says "Make Honey".
      4. Wait until pollen is 0, then optionally wait for the hive balloon.
      5. Optional Honey Mask while converting; puts the default mask back.

    Runs as a Runner job with the highest farming priority, so Autofarm
    hands over the character automatically when the bag is full.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local FarmState = require("Features/Farming/FarmState")
local Stats = require("Features/Home/Stats")
local Player = require("Game/Player")
local Hive = require("Game/Hive")
local Input = require("Game/Input")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")

local Convert = {}

local converting = false
local fullSince = nil
local MAX_CONVERT_SECONDS = 600

local function bagIsFull()
    local full = Player.pollenPercent() >= Config.get("convert.convertHoneyAt") and Player.pollen() > 0
    if not full then
        fullSince = nil
        return false
    end
    fullSince = fullSince or os.clock()
    return os.clock() - fullSince >= Config.get("convert.waitBeforeConverting")
end

function Convert.isConverting()
    return converting
end

local function wearMask(name)
    if name and name ~= "None" and name ~= "" then
        Remotes.equip(name, "Accessory")
    end
end

local function tryInstantConverter(job)
    local converter = Config.get("convert.instantType")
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

        task.wait(Config.get("convert.timeToWait"))

        if Config.get("convert.convertHiveBalloon") then
            Runner.setStatus("Converting hive balloon")
            local threshold = Config.get("convert.convertHiveBalloonAt")
            local balloonDeadline = os.clock() + MAX_CONVERT_SECONDS
            local balloon = Hive.balloonPollen()
            if balloon > threshold then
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

function Convert.init()
    Runner.register({
        Name = "Converting",
        Priority = 100,
        Ready = function()
            return FarmState.wantsConvert() and (converting or bagIsFull())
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
