--[[
    Features/Toys/WindShrine.lua
    Donates an item to the Wind Shrine on a timer (Atlas "Wind Shrine
    donations": WindShrineDonation(item, amount) then WindShrineTrigger).

    A quest that wants a donation (Quests > Wind Shrine) gets exactly what it asks for; the item and
    amount set in the tab are for the timer. The game takes its own item names ("CloudVial") and one
    donation an hour, whatever it is: there is no trip before that hour is over.

    When a "Wind Shrine" object exists in workspace.NPCs or workspace.Toys
    the character walks there first; otherwise only the remotes are used.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")
local GameModules = require("Game/GameModules")
local QuestFarming = require("Features/Quests/QuestFarming")

local WindShrine = {}

local nextDonation = 0
local given, givenAt = nil, 0 -- the last donation for a quest (QuestFarming.donation), and when
local nextVials = 0
local VIAL_ITEM = "CloudVial"
local VIAL_MIN = 3 -- Atlas donates Cloud Vials once it has 3
local VIAL_RECHECK = 300 -- seconds between two vial donations
local REST_LOOK = 60 -- seconds between two looks at how long the shrine still rests
local COUNT_SECONDS = 60 -- the quest shows a donation long before that
local TRIP_WAIT = 15 -- seconds before another try when the shrine was not reached

local function shrinePosition()
    for _, folderName in ipairs({ "NPCs", "Toys" }) do
        local folder = workspace:FindFirstChild(folderName)
        local shrine = folder and folder:FindFirstChild("Wind Shrine")
        if shrine then
            local part = shrine:IsA("BasePart") and shrine or shrine:FindFirstChildWhichIsA("BasePart", true)
            if part then
                return part.Position + Vector3.new(0, 3, 0)
            end
        end
    end
    return nil
end

-- Seconds until the shrine takes something again; 0 too when that cannot be told.
local function restSeconds()
    local length = game:GetService("ReplicatedStorage"):FindFirstChild("WindShrineCooldown")
    local module, stats = GameModules.get("StatTools"), GameModules.stats()
    if not (length and stats and module and type(module.GetLastCooldownTime) == "function") then
        return 0
    end
    local ok, last = Env.gameCall(module.GetLastCooldownTime, stats, "WindShrine")
    if not ok or type(last) ~= "number" then
        return 0
    end
    return math.max(length.Value - (workspace:GetServerTimeNow() - last), 0)
end

-- os.clock() of the next look at the shrine's hour: Ready is asked all the time.
local restsUntil = 0
local function takesDonation()
    if os.clock() < restsUntil then
        return false
    end
    local rest = restSeconds()
    restsUntil = rest > 0 and os.clock() + math.min(rest + 1, REST_LOOK) or 0
    return rest <= 0
end

-- Donates `amount` of `item` (walking to the shrine first when it can be found).
-- Nothing is given away unless the character got there: returns false, "trip".
function WindShrine.donateItem(job, item, amount)
    local position = shrinePosition()
    if position and job then
        Runner.setStatus("Donating to Wind Shrine")
        local arrived = Movement.to(position, {
            tolerance = 8,
            label = "Wind Shrine",
            shouldContinue = function()
                return Runner.shouldContinue(job)
            end,
        })
        if not arrived then
            return false, "trip"
        end
    end
    local ok, err = Remotes.event("WindShrineDonation", (GameModules.item(item)), amount)
    if ok then
        task.wait(0.5)
        Remotes.event("WindShrineTrigger")
        Logger.info(("Donating x%d %s to the Wind Shrine"):format(amount, tostring(item)))
    else
        Logger.warn("Wind Shrine donation failed: " .. tostring(err))
    end
    return ok
end

function WindShrine.donate(job)
    local wait = math.max(Config.get("toys.windshrineinterval"), 1) * 60
    local quest = QuestFarming.donation()
    if quest and given and given.item == quest.item and given.have == quest.have and os.clock() - givenAt < COUNT_SECONDS then
        given, nextDonation = nil, os.clock() + wait -- it did not count: not the same again right away
        Logger.warn(("Wind Shrine: the quest did not count the %s, trying again in %d min"):format(quest.item, wait // 60))
        return false
    end
    local item = quest and quest.item or Config.get("toys.windshrineitem")
    local amount = quest and quest.amount or math.max(math.floor(Config.get("toys.windshrineamount")), 1)
    local ok, why = WindShrine.donateItem(job, item, amount)
    given, givenAt = ok and quest or nil, os.clock()
    -- a quest can want several things (the shrine's hour comes in between); after a failed trip the
    -- Runner adds its own, growing wait
    nextDonation = os.clock() + ((why == "trip" or given) and TRIP_WAIT or wait)
    return ok
end

-- Combat > Donate Vials: with 3 or more Cloud Vials, give all of them to the shrine.
local function vialCount()
    return (GameModules.itemCount("CloudVial"))
end

function WindShrine.donateVials(job)
    local count = vialCount()
    if count >= VIAL_MIN then
        local _, why = WindShrine.donateItem(job, VIAL_ITEM, count)
        if why == "trip" then
            nextVials = os.clock() + TRIP_WAIT
            return
        end
    end
    nextVials = os.clock() + VIAL_RECHECK
end

function WindShrine.init()
    Runner.register({
        Name = "Wind Shrine",
        Priority = 85,
        StuckWatch = true,
        Ready = function()
            return (Config.get("toys.windshrine") == true or QuestFarming.wants("windshrine"))
                and os.clock() >= nextDonation and takesDonation()
        end,
        Run = WindShrine.donate,
    })
    Runner.register({
        Name = "Wind Shrine (Cloud Vials)",
        Priority = 85,
        StuckWatch = true,
        Ready = function()
            return Config.get("combat.donatevials") == true and os.clock() >= nextVials and vialCount() >= VIAL_MIN and takesDonation()
        end,
        Run = WindShrine.donateVials,
    })
end

return WindShrine
