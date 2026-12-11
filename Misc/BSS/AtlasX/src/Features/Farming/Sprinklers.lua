--[[
    Features/Farming/Sprinklers.lua
    Places sprinklers in the farmed field.

    Uses PlayerActivesCommand { Name = "Sprinkler Builder" } like Atlas's
    Sprinkler Builder handler. The number of placements comes from the
    selected sprinkler (Game/Data.lua Sprinklers table).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Movement = require("Game/Movement")
local Remotes = require("Game/Remotes")
local Input = require("Game/Input")

local Sprinklers = {}

-- Offsets (studs, field-relative) for 1..4 sprinklers.
local LAYOUTS = {
    [1] = { { 0, 0 } },
    [2] = { { -7, 0 }, { 7, 0 } },
    [3] = { { 0, -7 }, { -7, 6 }, { 7, 6 } },
    [4] = { { -7, -7 }, { 7, -7 }, { -7, 7 }, { 7, 7 } },
}

local lastField = nil
local lastPlaced = 0
local REPLACE_AFTER = 20 * 60 -- re-place in the same field after 20 minutes

function Sprinklers.needsPlacement(field)
    return field ~= lastField or os.clock() - lastPlaced > REPLACE_AFTER
end

function Sprinklers.reset()
    lastField = nil
end

function Sprinklers.place(field, shouldContinue)
    local sprinkler = Config.get("autofarm.sprinkler")
    local count = Data.Sprinklers[sprinkler] or 1
    local layout = LAYOUTS[math.clamp(count, 1, 4)]

    for _, offset in ipairs(layout) do
        if shouldContinue and not shouldContinue() then
            return false
        end
        local target = Fields.toWorld(field, offset[1], offset[2])
        if target then
            Movement.to(target, { mode = "Walk", tolerance = 3, timeout = 5, fallbackTween = true, shouldContinue = shouldContinue })
            Input.jump()
            task.wait(0.35)
            local ok, err = Remotes.useItem("Sprinkler Builder")
            if not ok then
                Logger.warn("Sprinkler placement failed: " .. tostring(err))
                return false
            end
            task.wait(1)
        end
    end
    lastField = field
    lastPlaced = os.clock()
    Logger.debug(("Placed %d sprinkler(s) in %s"):format(#layout, field))
    return true
end

return Sprinklers
