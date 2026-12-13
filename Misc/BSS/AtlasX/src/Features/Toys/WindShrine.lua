--[[
    Features/Toys/WindShrine.lua
    Donates an item to the Wind Shrine on a timer (Atlas "Wind Shrine
    donations": WindShrineDonation(item, amount) then WindShrineTrigger).

    When a "Wind Shrine" object exists in workspace.NPCs or workspace.Toys
    the character walks there first; otherwise only the remotes are used.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Runner = require("Features/Runner")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")

local WindShrine = {}

local nextDonation = 0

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

function WindShrine.donate(job)
    local item = Config.get("toys.windshrineitem")
    local amount = math.max(math.floor(Config.get("toys.windshrineamount")), 1)
    local position = shrinePosition()
    if position and job then
        Runner.setStatus("Donating to Wind Shrine")
        Movement.to(position, {
            tolerance = 8,
            shouldContinue = function()
                return Runner.shouldContinue(job)
            end,
        })
    end
    local ok, err = Remotes.event("WindShrineDonation", item, amount)
    if ok then
        task.wait(0.5)
        Remotes.event("WindShrineTrigger")
        Logger.info(("Donating x%d %s to the Wind Shrine"):format(amount, tostring(item)))
    else
        Logger.warn("Wind Shrine donation failed: " .. tostring(err))
    end
    nextDonation = os.clock() + math.max(Config.get("toys.windshrineinterval"), 1) * 60
    return ok
end

function WindShrine.init()
    Runner.register({
        Name = "Wind Shrine",
        Priority = 85,
        StuckWatch = true,
        Flag = "toys.windshrine",
        Ready = function()
            return Config.get("toys.windshrine") == true and os.clock() >= nextDonation
        end,
        Run = WindShrine.donate,
    })
end

return WindShrine
