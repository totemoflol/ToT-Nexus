--[[
    Features/Misc/Performance.lua
    Anti-lag options (Atlas "anti-lag" handlers):

      misc.disablepopups  PlayerSettingsEvent("PollenPopUps", false), the
                          same call Atlas makes; restored when switched off.
      misc.hideparticles  disables ParticleEmitters (except puffshroom
                          spores, which Atlas also kept). Reversible: the
                          emitters are re-enabled when switched off.
      antilag.disable3d   Atlas "Disable 3D Rendering":
                          RunService:Set3dRenderingEnabled(false).
      antilag.hideplayers Atlas "Hide Other Players": other characters get
                          LocalTransparencyModifier 1 (only for you).
      antilag.hidebssui   Atlas "Hide BSS UI": the game's own ScreenGuis are
                          disabled; Atlas X's window stays.
      antilag.hidetokens / hidebees / hideflowers / hideballoons /
      hidedecorations     Atlas "Hide Tokens", "Hide Bees", "Hide Flowers",
                          "Destroy Balloons", "Destroy Decorations": the
                          parts and decals in workspace.Collectibles / Bees /
                          Flowers / Balloons / Decorations are made
                          invisible for you only (LocalTransparencyModifier).
                          They are hidden rather than destroyed so switching
                          off brings them back; features still see them.
      antilag.textures    Atlas "Destroy Textures": every Texture and Decal
                          outside the token folder is made transparent.
      antilag.enabled     Atlas "Anti Lag" (readable handler 18): rendering
                          quality Level01, still water, no shadows, no fog,
                          brightness 0, kept that way while on.
    Every option is undone when it is switched off.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Remotes = require("Game/Remotes")
local Services = require("Core/Services")
local Player = require("Game/Player")

local Performance = {}

local disabledEmitters = setmetatable({}, { __mode = "k" })

local function disableEmitter(instance)
    if instance:IsA("ParticleEmitter") and instance.Name ~= "PuffshroomSpores" and instance.Enabled then
        instance.Enabled = false
        disabledEmitters[instance] = true
    end
end

local hiddenParts = setmetatable({}, { __mode = "k" })

local function hideCharacter(character)
    if not character then
        return
    end
    for _, part in ipairs(character:GetDescendants()) do
        if (part:IsA("BasePart") or part:IsA("Decal")) and part.LocalTransparencyModifier < 1 then
            part.LocalTransparencyModifier = 1
            hiddenParts[part] = true
        end
    end
end

local disabledGuis = setmetatable({}, { __mode = "k" })

local function playerGui()
    local ok, gui = pcall(function()
        return Player.get():FindFirstChild("PlayerGui")
    end)
    return ok and gui or nil
end

local LIGHTING = { GlobalShadows = false, FogEnd = math.huge, FogStart = math.huge, Brightness = 0 }
local savedLighting = nil
local savedQuality = nil
local savedWater = nil

local function applyLighting(lighting)
    for property, value in pairs(LIGHTING) do
        pcall(function()
            if lighting[property] ~= value then
                lighting[property] = value
            end
        end)
    end
end

-- Hides everything under workspace[folderName] for the local player and
-- keeps hiding what is added; returns start, stop for Binder.toggle.
local function folderHider(key, folderName)
    local hidden = setmetatable({}, { __mode = "k" })
    local function hide(instance)
        if instance:IsA("BasePart") or instance:IsA("Decal") then
            pcall(function()
                if instance.LocalTransparencyModifier < 1 then
                    instance.LocalTransparencyModifier = 1
                    hidden[instance] = true
                end
            end)
        end
    end
    local function start()
        local folder = workspace:FindFirstChild(folderName)
        if not folder then
            return
        end
        task.spawn(function()
            for index, instance in ipairs(folder:GetDescendants()) do
                hide(instance)
                if index % 2000 == 0 then
                    task.wait()
                end
            end
        end)
        TaskManager:Add(key, folder.DescendantAdded:Connect(hide))
    end
    local function stop()
        TaskManager:Cancel(key)
        for instance in pairs(hidden) do
            if instance.Parent then
                pcall(function()
                    instance.LocalTransparencyModifier = 0
                end)
            end
        end
        table.clear(hidden)
    end
    return start, stop
end

local HIDERS = {
    { "antilag.hidetokens", "Collectibles" },
    { "antilag.hidebees", "Bees" },
    { "antilag.hideflowers", "Flowers" },
    { "antilag.hideballoons", "Balloons" },
    { "antilag.hidedecorations", "Decorations" },
}

local clearedTextures = setmetatable({}, { __mode = "k" })

local function clearTexture(instance)
    if (instance:IsA("Texture") or instance:IsA("Decal")) and instance.Transparency < 1 then
        local tokens = workspace:FindFirstChild("Collectibles")
        if tokens and instance:IsDescendantOf(tokens) then
            return
        end
        clearedTextures[instance] = instance.Transparency
        instance.Transparency = 1
    end
end

function Performance.init()
    Binder.toggle("misc.disablepopups", function()
        Remotes.setPlayerSetting("PollenPopUps", false)
    end, function()
        Remotes.setPlayerSetting("PollenPopUps", true)
    end, { automation = false })

    Binder.toggle("misc.hideparticles", function()
        task.spawn(function()
            for index, instance in ipairs(workspace:GetDescendants()) do
                disableEmitter(instance)
                if index % 2000 == 0 then
                    task.wait() -- spread the scan over frames
                end
            end
        end)
        TaskManager:Add("misc.hideparticles", workspace.DescendantAdded:Connect(disableEmitter))
    end, function()
        TaskManager:Cancel("misc.hideparticles")
        for emitter in pairs(disabledEmitters) do
            if emitter.Parent then
                emitter.Enabled = true
            end
        end
        table.clear(disabledEmitters)
    end, { automation = false })

    for _, hider in ipairs(HIDERS) do
        local start, stop = folderHider(hider[1], hider[2])
        Binder.toggle(hider[1], start, stop, { automation = false })
    end

    Binder.toggle("antilag.textures", function()
        task.spawn(function()
            for index, instance in ipairs(workspace:GetDescendants()) do
                pcall(clearTexture, instance)
                if index % 2000 == 0 then
                    task.wait()
                end
            end
        end)
        TaskManager:Add("antilag.textures", workspace.DescendantAdded:Connect(function(instance)
            pcall(clearTexture, instance)
        end))
    end, function()
        TaskManager:Cancel("antilag.textures")
        for instance, transparency in pairs(clearedTextures) do
            if instance.Parent then
                instance.Transparency = transparency
            end
        end
        table.clear(clearedTextures)
    end, { automation = false })

    Binder.toggle("antilag.enabled", function()
        local lighting = Services.Lighting
        savedLighting = {}
        for property in pairs(LIGHTING) do
            pcall(function()
                savedLighting[property] = lighting[property]
            end)
        end
        pcall(function()
            local rendering = settings().Rendering
            savedQuality = rendering.QualityLevel
            rendering.QualityLevel = Enum.QualityLevel.Level01
        end)
        pcall(function()
            local terrain = workspace.Terrain
            savedWater = {
                WaterWaveSize = terrain.WaterWaveSize,
                WaterWaveSpeed = terrain.WaterWaveSpeed,
                WaterReflectance = terrain.WaterReflectance,
                WaterTransparency = terrain.WaterTransparency,
            }
            for property in pairs(savedWater) do
                terrain[property] = 0
            end
        end)
        applyLighting(lighting)
        TaskManager:Add("antilag.lighting", lighting.Changed:Connect(function()
            applyLighting(lighting)
        end))
    end, function()
        TaskManager:Cancel("antilag.lighting")
        local lighting = Services.Lighting
        for property, value in pairs(savedLighting or {}) do
            pcall(function()
                lighting[property] = value
            end)
        end
        pcall(function()
            if savedQuality then
                settings().Rendering.QualityLevel = savedQuality
            end
        end)
        pcall(function()
            for property, value in pairs(savedWater or {}) do
                workspace.Terrain[property] = value
            end
        end)
    end, { automation = false })

    Binder.toggle("antilag.disable3d", function()
        pcall(function()
            Services.RunService:Set3dRenderingEnabled(false)
        end)
    end, function()
        pcall(function()
            Services.RunService:Set3dRenderingEnabled(true)
        end)
    end, { automation = false })

    Binder.toggle("antilag.hideplayers", function()
        local me = Player.get()
        TaskManager:Loop("antilag.hideplayers", 2, function()
            for _, other in ipairs(Services.Players:GetPlayers()) do
                if other ~= me then
                    hideCharacter(other.Character)
                end
            end
        end)
    end, function()
        TaskManager:Cancel("antilag.hideplayers")
        for part in pairs(hiddenParts) do
            if part.Parent then
                part.LocalTransparencyModifier = 0
            end
        end
        table.clear(hiddenParts)
    end, { automation = false })

    Binder.toggle("antilag.hidebssui", function()
        local gui = playerGui()
        if not gui then
            return
        end
        for _, child in ipairs(gui:GetChildren()) do
            if child:IsA("ScreenGui") and child.Enabled then
                child.Enabled = false
                disabledGuis[child] = true
            end
        end
    end, function()
        for child in pairs(disabledGuis) do
            if child.Parent then
                child.Enabled = true
            end
        end
        table.clear(disabledGuis)
    end, { automation = false })
end

return Performance
