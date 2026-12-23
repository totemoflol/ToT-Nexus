--[[
    Game/PreciseTargets.lua
    The Precise Bee's targets ("Target Practice"), read from the game's own
    effect calls (Game/Effects), as Atlas does (Atlas handler 326, its
    "precise2" table):

        LocalTargetPracticeBeam { Action = "Make", Player, ID, FEID, Pos }
            one target; a Precise token makes three with the same FEID
        LocalTargetPracticeBeam { Action = "Touch", ID }
            the player touched it: one Precise boost per target
        Precise Shot { Start, Goal }
            the bee's shot at a touched target

    Seen live: each target is a workspace.Particles "Crosshair" at exactly Pos,
    growing in from size 0 and gone 2.6-3.6 s after Make. Targets are kept
    for TARGET_LIFETIME s (the Crosshair going away ends one sooner).

    A target is a table that the farmer treats like a token part:
        { ID, Group, Position, Made, Touched, Parent }   (Parent = nil when gone)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Effects = require("Game/Effects")
local Player = require("Game/Player")

local PreciseTargets = {}

local TARGET_LIFETIME = 3.6 -- s; the longest a Crosshair was seen to live
local CROSSHAIR_MATCH = 1 -- studs between Pos and its Crosshair
local LISTEN_KEY = "PreciseTargets"

local GROUP_SIZE = 3 -- targets per Precise token (seen live)
local GROUP_SPREAD = 1.2 -- s; a group's three Makes came up to 0.8 s apart

local targets = {} -- ID -> target
local groupCount = {} -- FEID -> targets made
local shots = {} -- recent "Precise Shot" goals: { Goal, Time }
local SHOT_MATCH = 3 -- studs between a shot's Goal and a target
local SHOT_KEEP = 6 -- seconds
local listening = false

local function findCrosshair(position)
    local particles = workspace:FindFirstChild("Particles")
    if not particles then
        return nil
    end
    for _, child in ipairs(particles:GetChildren()) do
        if child.Name == "Crosshair" and child:IsA("BasePart") and (child.Position - position).Magnitude <= CROSSHAIR_MATCH then
            return child
        end
    end
    return nil
end

local function onEffect(name, data)
    if type(data) ~= "table" then
        return
    end
    if name == "LocalTargetPracticeBeam" then
        if data.Action == "Make" and data.Player == Player.get() and typeof(data.Pos) == "Vector3" and data.ID ~= nil then
            local target = {
                ID = data.ID,
                Group = data.FEID,
                Position = data.Pos,
                Made = os.clock(),
                Touched = false,
                Parent = true,
            }
            targets[data.ID] = target
            if data.FEID ~= nil then
                groupCount[data.FEID] = (groupCount[data.FEID] or 0) + 1
                task.delay(10, function()
                    groupCount[data.FEID] = nil
                end)
            end
            task.defer(function()
                target.Crosshair = findCrosshair(target.Position)
            end)
        elseif data.Action == "Touch" and targets[data.ID] then
            targets[data.ID].Touched = true
        elseif data.Action == "TurnPurple" and targets[data.ID] then
            -- Seen live: after the first touches the whole group of three turns
            -- purple at once, and the bee shoots the three goals within ~0.7 s.
            targets[data.ID].Purple = true
        end
    elseif name == "Precise Shot" and typeof(data.Goal) == "Vector3" then
        local now = os.clock()
        table.insert(shots, { Goal = data.Goal, Time = now })
        for index = #shots, 1, -1 do
            if now - shots[index].Time > SHOT_KEEP then
                table.remove(shots, index)
            end
        end
        for _, target in pairs(targets) do
            if (target.Position - data.Goal).Magnitude <= SHOT_MATCH then
                target.Shot = true
            end
        end
    end
end

local function alive(target)
    if not target.Parent then
        return false
    end
    local gone = os.clock() - target.Made > TARGET_LIFETIME
        or (target.Crosshair ~= nil and target.Crosshair.Parent == nil)
    if gone then
        target.Parent = nil
        targets[target.ID] = nil
        return false
    end
    return true
end

-- Starts or stops reading the game's Precise effects.
function PreciseTargets.setEnabled(enabled)
    if enabled == listening then
        return
    end
    listening = enabled
    Effects.listen(LISTEN_KEY, enabled and onEffect or nil)
    if not enabled then
        targets = {}
        groupCount = {}
        shots = {}
    end
end

-- True when targets come from the game's events (the hook is in place).
function PreciseTargets.tracking()
    return listening and Effects.active()
end

-- Live targets not yet touched.
function PreciseTargets.untouched()
    local list = {}
    for _, target in pairs(targets) do
        if alive(target) and not target.Touched then
            table.insert(list, target)
        end
    end
    return list
end

function PreciseTargets.isAlive(target)
    return alive(target)
end

-- True once every target of `target`'s group has been made.
function PreciseTargets.groupComplete(target)
    return (groupCount[target.Group] or 0) >= GROUP_SIZE or os.clock() - target.Made >= GROUP_SPREAD
end

-- The other live, untouched targets of `target`'s group.
function PreciseTargets.othersLeft(target)
    local count = 0
    for _, other in pairs(targets) do
        if other ~= target and other.Group == target.Group and alive(other) and not other.Touched then
            count = count + 1
        end
    end
    return count
end

-- True when a Precise Shot landed on `position` since `since`.
function PreciseTargets.shotAt(position, since)
    for _, shot in ipairs(shots) do
        if shot.Time >= since and (shot.Goal - position).Magnitude <= SHOT_MATCH then
            return true
        end
    end
    return false
end

-- Purple targets the bee has not shot yet (alive): standing on one when its
-- shot arrives gives the Precise boost.
function PreciseTargets.purple()
    local list = {}
    for _, target in pairs(targets) do
        if alive(target) and target.Purple and not target.Shot then
            table.insert(list, target)
        end
    end
    return list
end

return PreciseTargets
