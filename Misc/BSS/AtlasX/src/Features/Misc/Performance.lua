--[[
    Features/Misc/Performance.lua
    Anti-lag options (Atlas "anti-lag" handlers):

      misc.disablepopups  PlayerSettingsEvent("PollenPopUps", false), the
                          same call Atlas makes; restored when switched off.
      misc.hideparticles  Atlas "particles" (handler 326): the game's
                          effects (fires, ripples, ability effects ...)
                          are not drawn, by filtering
                          LocalFX.ClientRun(name, data) as Atlas does, and
                          ParticleEmitters are disabled (except puffshroom
                          spores, which Atlas also kept). Precise effects
                          pass unless Hide Precise is on. Atlas X lets
                          bubbles and fires through while it farms or
                          faces them (it needs those objects; Atlas tracks
                          them itself in its protected part).
      antilag.hideprecise Atlas "precise": the Precise marks
                          (LocalTargetPracticeBeam, Precise Shot,
                          PrecisionPopUp) are not drawn.
                          Both are reversible (the hook is removed).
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
    Removal options (Hide/Destroy Tokens, Bees, Flowers, Balloons,
    Decorations, Textures, Particles, Other Players, Marks, Fuzz Bombs)
    really delete the objects (Instance:Destroy) and cannot be undone: the
    switch flips back on, and they only return when you rejoin. Mode options
    (Anti Lag graphics, Disable 3D Rendering, Hide BSS UI, Hide Precise,
    Pollen Pop-ups) are still undone when switched off.
      antilag.hidemarks   Atlas "stations": the mark towers (workspace.Stations
                          SignStation poles) and the mark rings (AreaRing).
                          Kept while Farm Precise Mark / Farm Marks need them.
      antilag.hidefuzz    Fuzz bombs (Particles DustBunnyInstance); kept
                          while Farm Fuzz Bombs is on.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Remotes = require("Game/Remotes")
local Services = require("Core/Services")
local Player = require("Game/Player")
local Config = require("Configuration/ConfigManager")
local Effects = require("Game/Effects")
local Notify = require("UI/Notify")

local Performance = {}

local function isEmitter(instance)
    return instance:IsA("ParticleEmitter") and instance.Name ~= "PuffshroomSpores"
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

-- Permanent removal ------------------------------------------------------------

local DESTROY_CHUNK = 150 -- objects destroyed per frame, so a big folder does not freeze the game
local SETTLE_SECONDS = 0.3 -- a new object gets this long to fill in its children / owner before it is judged

local function destroyNow(instance)
    pcall(function()
        instance:Destroy()
    end)
end

-- Destroys every child of `root` that `wanted(child)` accepts, now (spread
-- over frames) and as new ones appear, until unload.
local function wipeChildren(key, root, wanted)
    local function consider(child)
        local ok, yes = pcall(wanted, child)
        if ok and yes and child.Parent then
            destroyNow(child)
        end
    end
    task.spawn(function()
        for index, child in ipairs(root:GetChildren()) do
            consider(child)
            if index % DESTROY_CHUNK == 0 then
                task.wait()
            end
        end
    end)
    TaskManager:Add(key, root.ChildAdded:Connect(function(child)
        task.delay(SETTLE_SECONDS, consider, child)
    end))
end

-- Destroys every descendant of `root` that `wanted(instance)` accepts.
local function wipeDescendants(key, root, wanted)
    local function consider(instance)
        local ok, yes = pcall(wanted, instance)
        if ok and yes and instance.Parent then
            destroyNow(instance)
        end
    end
    task.spawn(function()
        for index, instance in ipairs(root:GetDescendants()) do
            consider(instance)
            if index % 2000 == 0 then
                task.wait()
            end
        end
    end)
    TaskManager:Add(key, root.DescendantAdded:Connect(function(instance)
        task.defer(consider, instance)
    end))
end

-- Binds `flag` to a removal that cannot be taken back: `start` runs once
-- when the switch goes on; switching it off puts it straight back on.
local function permanent(flag, label, start)
    local started = false
    Binder.toggle(flag, function()
        if not started then
            started = true
            start()
        end
    end, nil, { automation = false })
    Config.onChanged(flag, function(value)
        if value == false and started then
            task.defer(function()
                Config.set(flag, true)
                Notify.show(label, "Removed for good: it only comes back when you rejoin", 4)
            end)
        end
    end)
end

local function inFolder(name)
    return workspace:FindFirstChild(name)
end

-- Folder wipes: { flag, label, folder, wanted(child) }
local function ownsBalloon(balloon)
    local owner = balloon:FindFirstChild("PlayerName")
    return owner ~= nil and owner.Value == Player.get().Name
end

local FOLDER_WIPES = {
    { "antilag.hidebees", "Hide Bees", "Bees", function()
        return true
    end },
    { "antilag.hideflowers", "Hide Flowers", "Flowers", function()
        -- Farm Leaves finds its flowers here
        return not Config.get("autofarm.farmleaves")
    end },
    { "antilag.hidedecorations", "Destroy Decorations", "Decorations", function(child)
        return child.Name ~= "Diamond Mask Hall" and child.Name ~= "30BeeZone" -- Safe Triggers' parts
    end },
    { "antilag.hideballoons", "Destroy Balloons", "Balloons", function(child)
        return child.Name ~= "HiveBalloons" and child.Name ~= "FieldBalloons" -- hive balloon conversion / Farm Balloons
    end },
}

local function wipeFieldBalloons()
    local balloons = inFolder("Balloons")
    local field = balloons and balloons:FindFirstChild("FieldBalloons")
    if field then
        -- your own balloons stay while Farm Balloons needs them
        wipeChildren("antilag.fieldballoons", field, function(balloon)
            return not (Config.get("autofarm.farmballoons2") and ownsBalloon(balloon))
        end)
    end
end

-- Tokens must stay collectable, so only what is drawn is destroyed: their
-- decals and sounds go, the part stays (and is invisible for you).
local function wipeTokenLooks()
    local tokens = inFolder("Collectibles")
    if not tokens then
        return
    end
    local function strip(instance)
        if instance:IsA("Decal") or instance:IsA("Texture") or instance:IsA("Sound") or instance:IsA("ParticleEmitter") then
            destroyNow(instance)
        elseif instance:IsA("BasePart") then
            pcall(function()
                instance.LocalTransparencyModifier = 1
            end)
        end
    end
    task.spawn(function()
        for index, instance in ipairs(tokens:GetDescendants()) do
            strip(instance)
            if index % 500 == 0 then
                task.wait()
            end
        end
    end)
    TaskManager:Add("antilag.hidetokens", tokens.DescendantAdded:Connect(function(instance)
        task.defer(strip, instance)
    end))
end

-- Mark towers (Stations) and mark rings (Particles.AreaRing).
local PRECISE_MARK_DECAL = "http://www.roblox.com/asset/?id=8173559749"

local function isPreciseMarkStation(station)
    local sign = station:FindFirstChild("Sign")
    local decal = sign and sign:FindFirstChild("FrontDecal")
    return decal ~= nil and decal.Texture == PRECISE_MARK_DECAL
end

local function wipeMarks()
    local stations = inFolder("Stations")
    if stations then
        wipeChildren("antilag.marktowers", stations, function(station)
            -- Farm Precise Mark walks to these
            return not (Config.get("autofarm.farmprecisemark") and isPreciseMarkStation(station))
        end)
    end
    local particles = inFolder("Particles")
    if particles then
        wipeChildren("antilag.markrings", particles, function(child)
            return child.Name == "AreaRing" and not Config.get("autofarm.farmmarks")
        end)
    end
end

local function wipeFuzzBombs()
    local particles = inFolder("Particles")
    if particles then
        wipeChildren("antilag.fuzzbombs", particles, function(child)
            return child.Name == "DustBunnyInstance" and not Config.get("autofarm.farmfuzzbombs")
        end)
    end
end

-- Textures and decals everywhere except on tokens.
local function isLooseTexture(instance)
    if not (instance:IsA("Texture") or instance:IsA("Decal")) then
        return false
    end
    local tokens = workspace:FindFirstChild("Collectibles")
    return not (tokens and instance:IsDescendantOf(tokens))
end

-- Other players: everything drawn is destroyed; the root part and humanoid stay.
local function destroyCharacter(character)
    if not character then
        return
    end
    for _, part in ipairs(character:GetDescendants()) do
        if part.Name ~= "HumanoidRootPart" and not part:IsA("Humanoid") and (part:IsA("BasePart") or part:IsA("Decal") or part:IsA("Accessory")) then
            destroyNow(part)
        end
    end
end

-- Effect filter (LocalFX.ClientRun hook) ---------------------------------------

-- [Atlas handler 326] Precise effects: shown unless antilag.precise.
local PRECISE_EFFECTS = {
    LocalTargetPracticeBeam = true,
    ["Precise Shot"] = true,
    PrecisionPopUp = true,
}
local ALWAYS_SHOWN = { CogSawProjectile = true } -- [Atlas] RBC cog saws stay

local function effectAllowed(name)
    if PRECISE_EFFECTS[name] then
        return not Config.get("antilag.hideprecise")
    end
    if not Config.get("misc.hideparticles") or ALWAYS_SHOWN[name] then
        return true
    end
    -- Atlas X finds bubbles and fires as objects, so keep them while it
    -- farms or faces them.
    if name == "Bubble" then
        return Config.get("autofarm.farmbubbles") or Config.get("face.bubbles") or Config.get("face.gbubbles")
    elseif name == "LocalFlames" then
        return Config.get("autofarm.farmflames") or Config.get("face.fires")
    end
    return false
end

local function effectFilter(name)
    return effectAllowed(name)
end

local function updateEffectHook()
    if Config.get("misc.hideparticles") or Config.get("antilag.hideprecise") then
        Effects.setFilter(effectFilter)
    else
        Effects.setFilter(nil)
    end
end

function Performance.init()
    Config.onChanged("antilag.hideprecise", updateEffectHook)
    Config.onChanged("misc.hideparticles", updateEffectHook)
    updateEffectHook()
    TaskManager:Add("antilag.effects", Effects.shutdown) -- unload removes the hook
    Binder.toggle("misc.disablepopups", function()
        Remotes.setPlayerSetting("PollenPopUps", false)
    end, function()
        Remotes.setPlayerSetting("PollenPopUps", true)
    end, { automation = false })

    -- Hide Particles: the effects are filtered above; emitters are destroyed.
    permanent("misc.hideparticles", "Hide Particles", function()
        wipeDescendants("misc.hideparticles", workspace, isEmitter)
    end)
    permanent("antilag.hidetokens", "Hide Tokens", wipeTokenLooks)
    for _, wipe in ipairs(FOLDER_WIPES) do
        local flag, label, folderName, wanted = wipe[1], wipe[2], wipe[3], wipe[4]
        permanent(flag, label, function()
            local folder = inFolder(folderName)
            if folder then
                wipeChildren(flag, folder, wanted)
            end
            if flag == "antilag.hideballoons" then
                wipeFieldBalloons()
            end
        end)
    end
    permanent("antilag.textures", "Destroy Textures", function()
        wipeDescendants("antilag.textures", workspace, isLooseTexture)
    end)
    permanent("antilag.hidemarks", "Hide Marks", wipeMarks)
    permanent("antilag.hidefuzz", "Hide Fuzz Bombs", wipeFuzzBombs)
    permanent("antilag.hideplayers", "Hide Other Players", function()
        local me = Player.get()
        TaskManager:Loop("antilag.hideplayers", 2, function()
            for _, other in ipairs(Services.Players:GetPlayers()) do
                if other ~= me then
                    destroyCharacter(other.Character)
                end
            end
        end)
    end)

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
