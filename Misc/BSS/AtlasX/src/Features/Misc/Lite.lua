--[[
    Features/Misc/Lite.lua
    Lite Mode (Special tab, setting special.lite): one switch that makes the
    game as light as it can be made WITHOUT deleting anything, so it can be
    switched off again and everything comes back:

      graphics       quality level 1, no shadows, no fog
      post effects   Bloom, Blur, SunRays, DepthOfField, ColorCorrection and
                     the Atmosphere haze in Lighting are turned off
      water / grass  flat still water, no grass decoration on the terrain
      particles      every ParticleEmitter, Beam and Trail is turned off
                     (and new ones as they appear)
      effects        the game's own effects are not played (the filter in
                     Features/Misc/Performance.lua reads special.lite);
                     Atlas X still sees them, so Precise tracking, bubbles
                     and flames keep working
      pop-ups        pollen pop-ups off (PollenPopUps player setting)
      this window    no animated background, no turning logo rings, no
                     turning border (Tabs/Special.lua)

    What it cannot do: remove the work the game itself does when tokens are
    picked up. The permanent clean-ups (Hide Flowers, Hide Bees, ...) stay in
    Debug > Anti Lag, because they cannot be undone before a rejoin.

    Every changed value is saved first and put back when Lite is turned off.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binder = require("Features/Binder")
local TaskManager = require("Core/TaskManager")
local Services = require("Core/Services")
local Overrides = require("Core/Overrides")
local Util = require("Core/Util")
local Config = require("Configuration/ConfigManager")
local Remotes = require("Game/Remotes")

local Lite = {}

local SCAN_CHUNK = 2000 -- instances looked at per frame during the first sweep

local active = false
local looks = Util.instanceMap() -- emitter / beam / trail -> true

local function isLook(instance)
    return (instance:IsA("ParticleEmitter") and instance.Name ~= "PuffshroomSpores")
        or instance:IsA("Beam")
        or instance:IsA("Trail")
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

local function start()
    active = true
    local lighting = Services.Lighting

    -- graphics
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

    -- pollen pop-ups
    Remotes.setPlayerSetting("PollenPopUps", false)

    -- particles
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
    TaskManager:Add("lite.particles", workspace.DescendantAdded:Connect(function(instance)
        if isLook(instance) then
            task.defer(switchOff, instance)
        end
    end))
end

local function stop()
    TaskManager:Cancel("lite.particles")
    if not active then
        return
    end
    active = false
    Overrides.release("lite")
    -- the bees' trails stay off while Hide Bees hides them for good
    local bees = Config.get("antilag.hidebees") == true and workspace:FindFirstChild("Bees") or nil
    for instance in pairs(looks) do
        if instance.Parent and not (bees and instance:IsDescendantOf(bees)) then
            pcall(function()
                instance.Enabled = true
            end)
        end
    end
    table.clear(looks)
    Remotes.setPlayerSetting("PollenPopUps", Config.get("misc.disablepopups") ~= true)
end

function Lite.active()
    return active
end

function Lite.init()
    Binder.toggle("special.lite", start, stop, { automation = false })
    TaskManager:Add("lite.restore", stop) -- unload gives everything back
end

return Lite
