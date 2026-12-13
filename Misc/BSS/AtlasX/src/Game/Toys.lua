--[[
    Game/Toys.lua
    Toys and dispensers in workspace.Toys.

    Atlas claimed toys by walking to the toy's Platform and pressing the
    Activate (E) button ("Claiming ... Platform.Position ...
    pressActivateButton"). Atlas X does the same and falls back to the
    ToyEvent remote only when the toy has no platform.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Movement = require("Game/Movement")
local Input = require("Game/Input")
local Remotes = require("Game/Remotes")
local Logger = require("Core/Logger")

local Toys = {}

function Toys.get(name)
    local toys = workspace:FindFirstChild("Toys")
    return toys and toys:FindFirstChild(name)
end

function Toys.exists(name)
    return Toys.get(name) ~= nil
end

function Toys.platformPosition(name)
    local toy = Toys.get(name)
    if not toy then
        return nil
    end
    local platform = toy:FindFirstChild("Platform")
    if platform and platform:IsA("BasePart") then
        return platform.Position + Vector3.new(0, 3, 0)
    end
    local part = toy:IsA("BasePart") and toy or toy:FindFirstChildWhichIsA("BasePart", true)
    return part and part.Position + Vector3.new(0, 3, 0)
end

--[[
    Travels to the toy and activates it. Returns true when the Activate
    button was pressed. `shouldContinue` aborts the trip when it returns false.
]]
function Toys.activate(name, shouldContinue)
    if not Toys.exists(name) then
        return false, "not found"
    end
    local position = Toys.platformPosition(name)
    if not position then
        local ok = Remotes.event("ToyEvent", name)
        if ok then
            return true
        end
        return false, "no platform"
    end
    local arrived, why = Movement.to(position, { tolerance = 5, shouldContinue = shouldContinue })
    if not arrived then
        -- "cancelled" = a higher-priority job took over: try again later at once.
        -- Anything else (timed out, sent back, zone locked) is a failed trip; the
        -- caller waits before trying again (a trip that fails forever kept the
        -- character away from farming for over an hour in one session).
        if why == "cancelled" then
            return false, "cancelled"
        end
        return false, "could not reach", why
    end
    task.wait(0.3)
    if Input.pressActivateButton(2) then
        Logger.debug("Activated " .. name)
        task.wait(1)
        return true
    end
    return false, "not ready"
end

return Toys
