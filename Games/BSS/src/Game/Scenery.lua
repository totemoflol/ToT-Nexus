--[[
    Game/Scenery.lua
    What of the map is only there to be looked at, off this screen. Whatever is solid stays solid
    and where it is (the ground, walls, a cactus): it is walked on, and the route planner goes by it.

        local back = Scenery.hide("Decorations")   -- one folder of workspace, not drawn any more
        local back = Scenery.flowers()             -- all flowers out of the world (not while Leaves are farmed)
        local back = Scenery.map()                 -- all of it: Lite Mode
        back()

    Kept in sight by Scenery.map(): bears and every other figure, the machines, shops, gates, tokens,
    planters, your own hive, monsters, players. The fields are drawn as one flat plate each, in the
    colour of their flowers, so that there is something under your feet.

    Hidden, not deleted: deleting all 41,000 flower objects gave back 9 MB of 1,870 (measured), so it
    would only cost the way back.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local Hive = require("Game/Hive")
local OffScreen = require("Game/OffScreen")

local Scenery = {}

-- Folders of workspace with nothing in them a player needs to see.
local LOOKS = {
    "Map", "FieldDecos", "Decorations", "HiveDeco", "Paths", "Cave", "Platforms", "Leaderboards",
    "ClassicMinigame", "RetroEvent", "BearShop1", "GummyBox", "Badge Guild",
}

-- Out of the world as a whole: nothing in them is solid, and no script of the game asks for them
-- once it runs. The server goes on changing them, which costs nothing out there.
local function parking(name)
    local folder, users = nil, 0
    local self = {}

    function self.find()
        return workspace:FindFirstChild(name) or folder
    end

    function self.update(wanted)
        if wanted and users > 0 then
            local there = workspace:FindFirstChild(name)
            if there then
                folder = there
                folder.Parent = nil
            end
        elseif folder then
            folder.Parent = workspace
            folder = nil
        end
    end

    function self.use(wanted)
        users += 1
        self.update(wanted())
        local done = false
        return function()
            if not done then
                done = true
                users -= 1
                self.update(wanted())
            end
        end
    end

    return self
end

local flowers = parking("Flowers")
local goo = parking("Goo")

local function always()
    return true
end

-- Leaves (Farming) are found on the flowers.
local function flowersNotNeeded()
    return Config.get("autofarm.farmleaves") ~= true
end

Config.onChanged("autofarm.farmleaves", function()
    flowers.update(flowersNotNeeded())
end)

function Scenery.flowers()
    return flowers.use(flowersNotNeeded)
end

-- The flowers' folder, also while it is out of the world.
function Scenery.flowerFolder()
    return flowers.find()
end

-- true for everything but figures (a bear in its room stays when the room goes)
local function notAFigure(root)
    local figures = {}
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("Humanoid") and object.Parent and object.Parent ~= root then
            table.insert(figures, object.Parent)
        end
    end
    if #figures == 0 then
        return nil
    end
    return function(object)
        for _, figure in ipairs(figures) do
            if object == figure or object:IsDescendantOf(figure) then
                return false
            end
        end
        return true
    end
end

local function nothing() end

function Scenery.hide(name)
    local root = workspace:FindFirstChild(name)
    if not root then
        return nothing
    end
    return OffScreen.hide(root, notAFigure(root), true)
end

-- Parts and models that lie in workspace itself: pieces of the ground, display stands.
local function isLoose(object)
    if object:IsA("Terrain") then
        return false
    elseif object:IsA("BasePart") or object:IsA("Accessory") or object:IsA("Tool") then
        return true
    end
    return object:IsA("Model") and object:FindFirstChildOfClass("Humanoid") == nil and Services.Players:GetPlayerFromCharacter(object) == nil
end

-- One plate per field, on the ground where its flowers stood (the zone parts begin there). Only on this
-- screen: nothing to stand on, run into or plan a route around.
local PLATES = { Red = Color3.fromRGB(150, 74, 70), Blue = Color3.fromRGB(70, 104, 150), White = Color3.fromRGB(150, 150, 138) }
local THICK = 0.2 -- studs

local function plates()
    local folder = Instance.new("Folder")
    folder.Name = "FieldPlates"
    local zones = workspace:FindFirstChild("FlowerZones")
    for _, zone in ipairs(zones and zones:GetChildren() or {}) do
        if zone:IsA("BasePart") then
            local best, most = PLATES.White, 0
            for color, plate in pairs(PLATES) do
                local share = zone:FindFirstChild(color)
                local value = share and tonumber(share.Value) or 0
                if value > most then
                    best, most = plate, value
                end
            end
            local part = Instance.new("Part")
            part.Name = zone.Name
            part.Anchored, part.CanCollide, part.CanQuery, part.CanTouch, part.CastShadow = true, false, false, false, false
            part.Material, part.Color = Enum.Material.SmoothPlastic, best
            part.Size = Vector3.new(zone.Size.X, THICK, zone.Size.Z)
            part.CFrame = zone.CFrame * CFrame.new(0, (THICK - zone.Size.Y) / 2, 0)
            part.Parent = folder
        end
    end
    folder.Parent = workspace.CurrentCamera
    return function()
        folder:Destroy()
    end
end

-- Other players' hives; which one is yours may only be known a while after joining.
local function hives()
    local shown = {} -- hive -> the function that shows it again
    TaskManager:Loop("scenery.hives", 5, function()
        local mine = Hive.owned()
        local combs = mine and workspace:FindFirstChild("Honeycombs")
        for _, hive in ipairs(combs and combs:GetChildren() or {}) do
            if hive == mine and shown[hive] then
                shown[hive]()
                shown[hive] = nil
            elseif hive ~= mine and not shown[hive] then
                shown[hive] = OffScreen.hide(hive, nil, true)
            end
        end
    end)
    return function()
        TaskManager:Cancel("scenery.hives")
        for _, show in pairs(shown) do
            show()
        end
        table.clear(shown)
    end
end

function Scenery.map()
    local back = { Scenery.flowers(), goo.use(always), hives() }
    for _, name in ipairs(LOOKS) do
        table.insert(back, Scenery.hide(name))
    end
    local loose = {}
    for _, object in ipairs(workspace:GetChildren()) do
        if isLoose(object) then
            table.insert(loose, object)
        end
    end
    table.insert(back, OffScreen.hideAll(loose))
    table.insert(back, plates())
    return function()
        for _, undo in ipairs(back) do
            undo()
        end
        table.clear(back)
    end
end

return Scenery
