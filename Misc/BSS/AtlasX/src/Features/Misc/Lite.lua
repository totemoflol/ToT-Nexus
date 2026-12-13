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
local Remotes = require("Game/Remotes")

local Lite = {}

local SCAN_CHUNK = 2000 -- instances looked at per frame during the first sweep

local saved = nil
local looks = setmetatable({}, { __mode = "k" }) -- emitter / beam / trail -> true

local function isLook(instance)
    return (instance:IsA("ParticleEmitter") and instance.Name ~= "PuffshroomSpores")
        or instance:IsA("Beam")
        or instance:IsA("Trail")
end

local function switchOff(instance)
    if isLook(instance) and instance.Enabled then
        looks[instance] = true
        instance.Enabled = false
    end
end

local function remember(instance, properties)
    local record = { instance = instance, values = {} }
    for _, property in ipairs(properties) do
        local ok, value = pcall(function()
            return instance[property]
        end)
        if ok then
            record.values[property] = value
        end
    end
    table.insert(saved.records, record)
    return record
end

local function set(instance, property, value)
    pcall(function()
        instance[property] = value
    end)
end

local function start()
    saved = { records = {} }
    local lighting = Services.Lighting

    -- graphics
    pcall(function()
        local rendering = settings().Rendering
        saved.quality = rendering.QualityLevel
        rendering.QualityLevel = Enum.QualityLevel.Level01
    end)
    remember(lighting, { "GlobalShadows", "FogEnd", "FogStart" })
    set(lighting, "GlobalShadows", false)
    set(lighting, "FogEnd", math.huge)
    set(lighting, "FogStart", math.huge)

    -- post effects and haze
    local function lightsOut(parent)
        for _, child in ipairs(parent:GetChildren()) do
            if child:IsA("PostEffect") then
                remember(child, { "Enabled" })
                set(child, "Enabled", false)
            elseif child:IsA("Atmosphere") then
                remember(child, { "Density", "Haze", "Glare" })
                set(child, "Density", 0)
                set(child, "Haze", 0)
                set(child, "Glare", 0)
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
        remember(terrain, { "WaterWaveSize", "WaterWaveSpeed", "WaterReflectance", "WaterTransparency", "Decoration" })
        set(terrain, "WaterWaveSize", 0)
        set(terrain, "WaterWaveSpeed", 0)
        set(terrain, "WaterReflectance", 0)
        set(terrain, "Decoration", false)
    end

    -- pollen pop-ups
    Remotes.setPlayerSetting("PollenPopUps", false)
    saved.popups = true

    -- particles
    task.spawn(function()
        for index, instance in ipairs(workspace:GetDescendants()) do
            if saved == nil then
                return -- switched off while sweeping
            end
            switchOff(instance)
            if index % SCAN_CHUNK == 0 then
                task.wait()
            end
        end
    end)
    TaskManager:Add("lite.particles", workspace.DescendantAdded:Connect(function(instance)
        task.defer(switchOff, instance)
    end))
end

local function stop()
    TaskManager:Cancel("lite.particles")
    local state = saved
    saved = nil
    if not state then
        return
    end
    pcall(function()
        if state.quality then
            settings().Rendering.QualityLevel = state.quality
        end
    end)
    for _, record in ipairs(state.records) do
        if record.instance.Parent then
            for property, value in pairs(record.values) do
                set(record.instance, property, value)
            end
        end
    end
    for instance in pairs(looks) do
        if instance.Parent then
            set(instance, "Enabled", true)
        end
    end
    table.clear(looks)
    if state.popups then
        Remotes.setPlayerSetting("PollenPopUps", true)
    end
end

function Lite.active()
    return saved ~= nil
end

function Lite.init()
    Binder.toggle("special.lite", start, stop, { automation = false })
    TaskManager:Add("lite.restore", stop) -- unload gives everything back
end

return Lite
