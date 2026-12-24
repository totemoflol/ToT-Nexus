--[[
    Features/Hive/HiveEditor.lua
    The world's side of planning on the real hive (the screen is UI/HiveEditor):

        HiveEditor.hold(true)    everything that moves the character stops and it goes to the hive,
                                 where nothing attacks it, until hold(false). Settings stay as they are.
        hive.ghost               Show Plan On My Hive: the bees still missing stand in the hive as
                                 honeycomb cells, for whoever walks up to it
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local HivePlans = require("Features/Hive/HivePlans")
local Runner = require("Features/Runner")
local HiveCells = require("Game/HiveCells")
local HiveSpace = require("Game/HiveSpace")
local Movement = require("Game/Movement")
local Player = require("Game/Player")
local HiveOverlay = require("UI/HiveOverlay")

local HiveEditor = {}

local PRIORITY = 300 -- above everything
local NEAR = 14 -- studs from the hive's pad
local PIXELS = 24 -- per stud, on the preview
local SEEN_FROM = 130 -- studs
local GHOST_EVERY = 2 -- s

local held = false

function HiveEditor.hold(on)
    held = on == true
end

function HiveEditor.held()
    return held
end

local function stay(job)
    local home, position = Player.hivePosition(), Player.position()
    if home and position and (home - position).Magnitude > NEAR then
        Movement.to(home, {
            tolerance = 6,
            label = "the hive",
            shouldContinue = function()
                return Runner.shouldContinue(job)
            end,
        })
    end
    Runner.setStatus("Editing the hive")
    while Runner.shouldContinue(job) do
        task.wait(0.25)
    end
end

-- The preview in the world -------------------------------------------------------------------------

local ghost = nil -- { hive's middle, part, gui, cells, overlay }

local function removeGhost()
    if ghost then
        ghost.Gui:Destroy()
        ghost.Part:Destroy()
        if ghost.Cells then
            ghost.Cells:Destroy()
        end
        ghost = nil
    end
end

local function updateGhost()
    local wall = HiveSpace.read()
    if not wall or held then
        return removeGhost()
    end
    if not (ghost and ghost.Part.Parent and ghost.Center == wall.center) then
        removeGhost()
        local part = Instance.new("Part")
        part.Name = "HivePlan"
        part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
        part.Transparency = 1
        part.Size = Vector3.new(wall.width, wall.height, 0.05)
        local before = wall.center + wall.normal * (HiveCells.FRONT - HiveSpace.FRONT) -- its edges and names lie before the cells
        part.CFrame = CFrame.lookAt(before, before + wall.normal)
        part.Parent = workspace.CurrentCamera -- only on this screen, and no obstacle for the route planner
        local gui = Instance.new("SurfaceGui")
        gui.Name = "AtlasXHivePlan"
        gui.Adornee = part
        gui.Face = Enum.NormalId.Front
        gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
        gui.PixelsPerStud = PIXELS
        gui.LightInfluence = 0
        gui.MaxDistance = SEEN_FROM
        gui.ResetOnSpawn = false
        Env.protectGui(gui)
        gui.Parent = Env.guiParent()
        local cells = HiveCells.new(wall)
        ghost = {
            Cells = cells,
            Center = wall.center,
            Part = part,
            Gui = gui,
            Overlay = HiveOverlay.new(gui, wall, { CellHeight = wall.cellHeight * PIXELS, Cells = cells }),
        }
    end
    ghost.Overlay:Update((HivePlans.view()))
end

function HiveEditor.init()
    Runner.register({
        Name = "Hive Editor",
        Priority = PRIORITY,
        TripPauseMax = 0, -- if it cannot get there it stays where it is
        Ready = HiveEditor.held,
        Run = stay,
    })
    Binder.toggle("hive.ghost", function()
        TaskManager:Loop("hive.ghost", GHOST_EVERY, updateGhost)
    end, function()
        TaskManager:Cancel("hive.ghost")
        removeGhost()
    end, { automation = false })
    HivePlans.onChanged(function()
        if ghost then -- a change shows at once
            updateGhost()
        end
    end)
end

return HiveEditor
