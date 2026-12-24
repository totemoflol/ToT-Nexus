--[[
    Features/Misc/Lite.lua
    Lite Mode (Settings > Performance, special.lite): the game as light as it gets while it still farms
    and still shows what matters. Nothing is deleted; switched off, everything comes back.

      graphics       quality level 1, no shadows, fog, post effects, lamps or grass, still water
      map            not drawn, but as solid as before (Game/Scenery): flowers, trees, buildings,
                     leaderboards, other players' hives. Bears, machines, shops, gates, tokens,
                     planters and your hive stay in sight, every field is one flat plate
      players        other players' characters are out of this client's world (Game/Characters)
      bees           none are drawn or worked out here, yours neither (Game/BeeModels): the server
                     flies them and they collect as before
      animations     what the game moves every frame for the eye alone stands still (Game/Calm)
      effects        particles, beams and trails off; the game's own effects are not played (the
                     filter in Features/Misc/Performance.lua reads special.lite). ToT Hub still sees
                     them, so bubbles and flames keep working
      numbers        no pollen and honey numbers over the field
      this window    no animated background, no turning logo rings, no turning border

    Measured 2026-12-24 with five accounts (222 bees) on one server, before -> after: scripts 318 ->
    121 ms a second, physics 5.0 -> 1.9 ms a frame, moving parts 1,880 -> 340, 38 -> 60 frames a second
    (the most that screen shows). The Lite Mode before this one: 304 -> 289 ms.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binder = require("Features/Binder")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Services = require("Core/Services")
local Overrides = require("Core/Overrides")
local Util = require("Core/Util")
local BeeModels = require("Game/BeeModels")
local Calm = require("Game/Calm")
local Characters = require("Game/Characters")
local GameSettings = require("Game/GameSettings")
local Scenery = require("Game/Scenery")

local Lite = {}

local SCAN_CHUNK = 2000 -- instances looked at per frame during the first sweep

local active = false
local mapBack = nil -- puts the map back
local looks = Util.instanceMap() -- emitter / beam / trail / lamp -> true

local function isLook(instance)
    return (instance:IsA("ParticleEmitter") and instance.Name ~= "PuffshroomSpores")
        or instance:IsA("Beam")
        or instance:IsA("Trail")
        or instance:IsA("Light")
        or instance:IsA("Fire")
        or instance:IsA("Smoke")
        or instance:IsA("Sparkles")
end

local function switchOff(instance)
    if active and isLook(instance) and instance.Enabled then
        looks[instance] = true
        instance.Enabled = false
    end
end

local function hold(instance, property, value)
    Overrides.set("lite", instance, property, value)
end

local function graphics()
    local lighting = Services.Lighting
    pcall(function()
        hold(settings().Rendering, "QualityLevel", Enum.QualityLevel.Level01)
    end)
    hold(lighting, "GlobalShadows", false)
    hold(lighting, "FogEnd", math.huge)
    hold(lighting, "FogStart", math.huge)

    -- post effects and haze
    local function lightsOut(parent)
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("PostEffect") then
                hold(child, "Enabled", false)
            elseif child:IsA("Atmosphere") then
                hold(child, "Density", 0)
                hold(child, "Haze", 0)
                hold(child, "Glare", 0)
            end
        end
    end
    lightsOut(lighting)
    if workspace.CurrentCamera then
        lightsOut(workspace.CurrentCamera)
    end

    -- water and grass
    local terrain = workspace:FindFirstChildOfClass("Terrain")
    if terrain then
        hold(terrain, "WaterWaveSize", 0)
        hold(terrain, "WaterWaveSpeed", 0)
        hold(terrain, "WaterReflectance", 0)
        hold(terrain, "Decoration", false)
    end
end

-- Lights, particles and the like, now and as they appear.
local function particles()
    TaskManager:Add("lite.particles", workspace.DescendantAdded:Connect(function(instance)
        if isLook(instance) then
            task.defer(switchOff, instance)
        end
    end))
    task.spawn(function()
        for index, instance in ipairs(workspace:GetDescendants()) do
            if not active then
                return -- switched off while sweeping
            end
            switchOff(instance)
            if index % SCAN_CHUNK == 0 then
                task.wait()
            end
        end
    end)
end

local function particlesBack()
    TaskManager:Cancel("lite.particles")
    for instance in pairs(looks) do
        if instance.Parent then
            pcall(function()
                instance.Enabled = true
            end)
        end
    end
    table.clear(looks)
end

-- { what, on, off }: switched on one after the other, a frame each, the ones that save the most first.
-- Every `off` may also be called when its `on` never ran or was cut short.
local STAGES = {
    { "graphics", graphics, function()
        Overrides.release("lite")
    end },
    { "other players' bees", function()
        BeeModels.hideOthers("lite")
    end, function()
        BeeModels.showOthers("lite")
    end },
    { "your bees", function()
        BeeModels.hideMine("lite")
    end, function()
        BeeModels.showMine("lite")
    end },
    { "other players", function()
        Characters.hide("lite")
    end, function()
        Characters.show("lite")
    end },
    { "pollen numbers", function()
        GameSettings.hold("lite", "PollenPopUps", false)
    end, function()
        GameSettings.release("lite", "PollenPopUps")
    end },
    { "animations", Calm.on, Calm.off },
    { "the map", function()
        mapBack = Scenery.map()
    end, function()
        if mapBack then
            mapBack()
            mapBack = nil
        end
    end },
    { "particles", particles, particlesBack },
}

local function try(stage, step)
    local ok, problem = pcall(stage[step])
    if not ok then
        Logger.warn(("Lite Mode, %s: %s"):format(stage[1], tostring(problem)))
    end
end

local function start()
    active = true
    TaskManager:Spawn("lite.start", function()
        for _, stage in ipairs(STAGES) do
            try(stage, 2)
            task.wait()
        end
    end)
end

local function stop()
    if not active then
        return
    end
    active = false
    TaskManager:Cancel("lite.start")
    for index = #STAGES, 1, -1 do
        try(STAGES[index], 3)
    end
end

function Lite.active()
    return active
end

function Lite.init()
    Binder.toggle("special.lite", start, stop, { automation = false })
end

return Lite
