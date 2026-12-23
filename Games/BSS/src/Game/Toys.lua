--[[
    Game/Toys.lua
    Toys and dispensers in workspace.Toys.

    Atlas claimed toys by walking to the toy's Platform and pressing the
    Activate (E) button ("Claiming ... Platform.Position ...
    pressActivateButton"). ToT Hub does the same and falls back to the
    ToyEvent remote only when the toy has no platform.

    Whether a toy can be used is the game's own rule: each toy holds a
    Requirements module (a StatReqs list such as "Have 20 Bees" or "Join the
    Group"). Toys behind a gate also need that gate's (workspace.Gates).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Movement = require("Game/Movement")
local Input = require("Game/Input")
local Remotes = require("Game/Remotes")
local Logger = require("Core/Logger")
local GameModules = require("Game/GameModules")

local Toys = {}

-- Toys that stand beyond a gate (two gates are called "Red HQ Gate": one open one is enough).
local BEHIND_GATE = {
    ["Blender"] = "Badge Build Gate", -- the Badge Bearers Guild's door
    ["Strawberry Dispenser"] = "Red HQ Gate",
    ["Treat Dispenser"] = "10 Bee Gate",
    ["Coconut Dispenser"] = "35 Bee Gate",
}
-- Toys ToT Hub has no way to get to.
local NO_ROUTE = {
    ["Glue Dispenser"] = "it is in the Gummy Bear's lair, which ToT Hub cannot reach",
}

-- The first of `instance`'s Requirements the player does not meet (the game's text), or nil.
local function unmetRequirement(instance)
    local module = instance and instance:FindFirstChild("Requirements")
    local statReqs = GameModules.get("StatReqs")
    local stats = GameModules.stats()
    if not (module and statReqs and type(statReqs.Check) == "function" and stats) then
        return nil -- cannot tell: the trip will
    end
    local ok, requirements = Env.gameCall(require, module)
    if not ok or type(requirements) ~= "table" then
        return nil
    end
    for _, requirement in ipairs(requirements) do
        local checked, met = Env.gameCall(statReqs.Check, stats, { requirement })
        if checked and met == false then
            local described, text = Env.gameCall(statReqs.Description, requirement)
            return described and type(text) == "string" and text or tostring(requirement.Type)
        end
    end
    return nil
end

--[[
    Why `name` cannot be used or reached (a short text), or nil. It reads game
    modules, so call it from a job, never while the window is being built.
]]
function Toys.blockedReason(name)
    if NO_ROUTE[name] then
        return NO_ROUTE[name]
    end
    local reason = unmetRequirement(Toys.get(name))
    local gateName = BEHIND_GATE[name]
    if reason or not gateName then
        return reason
    end
    return Toys.gateReason(gateName)
end

-- "behind the <gate> (what it asks for)" when no gate of that name is open, else nil.
-- Reads game modules like blockedReason.
function Toys.gateReason(gateName)
    local gates = workspace:FindFirstChild("Gates")
    local need = nil
    for _, gate in ipairs(gates and gates:GetChildren() or {}) do
        if gate.Name == gateName then
            local unmet = unmetRequirement(gate)
            if not unmet then
                return nil
            end
            need = unmet
        end
    end
    return need and ("behind the %s (%s)"):format(gateName, need) or nil
end

function Toys.get(name)
    local toys = workspace:FindFirstChild("Toys")
    return toys and toys:FindFirstChild(name)
end

-- Seconds until the player can use `name` again, by the game's own count (0 = now, or not known).
function Toys.cooldownLeft(name)
    local toy = Toys.get(name)
    local cooldown = toy and toy:FindFirstChild("Cooldown")
    local stats = GameModules.stats()
    local times = stats and stats.ToyTimes
    local last = type(times) == "table" and tonumber(times[name])
    if not (cooldown and cooldown:IsA("ValueBase") and last) then
        return 0
    end
    return math.max(last + (tonumber(cooldown.Value) or 0) - workspace:GetServerTimeNow(), 0)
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
