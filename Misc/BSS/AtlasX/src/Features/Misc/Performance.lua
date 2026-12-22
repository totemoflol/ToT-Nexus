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
    Removal options cannot be switched off (the switch flips back on) and
    only undo when you rejoin. Two kinds, chosen by whether the game's own
    scripts keep using the object (deleting those made the game throw
    "X is not a valid member of Y" errors hundreds of times a second, which
    froze it):
      deleted (Instance:Destroy): Flowers, Balloons, Decorations, particle
        emitters, textures and decals on the static map, mark towers (never
        built: the StationsListener Spawn hook, as in Atlas)
      hidden for good (drawn invisible, emitters off, kept so the game's
        scripts keep working): Tokens (they must stay collectable), Bees,
        Other Players, Fuzz Bombs
    Mode options (Anti Lag graphics, Disable 3D Rendering, Hide BSS UI,
    Hide Precise, Pollen Pop-ups) are still undone when switched off.
      antilag.hidemarks   Atlas "stations": mark towers are not built.
                          Precise-mark towers are built while Farm Precise
                          Mark is on.
      antilag.hideprecisetargets  Precise "Crosshair" targets drawn invisible
      antilag.hidefuzz    Fuzz bombs (Particles DustBunnyInstance); kept
                          visible while Farm Fuzz Bombs is on.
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
local GameModules = require("Game/GameModules")
local Logger = require("Core/Logger")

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

-- Hidden for good: parts drawn invisible for you (LocalTransparencyModifier)
-- and emitters off, nothing deleted, so the game's scripts keep working.
local function hideLooks(instance)
    if instance:IsA("BasePart") or instance:IsA("Decal") or instance:IsA("Texture") then
        pcall(function()
            instance.LocalTransparencyModifier = 1
        end)
    elseif instance:IsA("ParticleEmitter") or instance:IsA("Beam") or instance:IsA("Trail") then
        pcall(function()
            instance.Enabled = false
        end)
    end
end

-- Hides `root` and everything in it now (spread over frames) and as new
-- things appear, for those descendants `wanted` accepts.
local function hideDescendants(key, root, wanted)
    local function consider(instance)
        if not wanted or wanted(instance) then
            hideLooks(instance)
        end
    end
    task.spawn(function()
        consider(root)
        for index, instance in ipairs(root:GetDescendants()) do
            consider(instance)
            if index % 500 == 0 then
                task.wait()
            end
        end
    end)
    TaskManager:Add(key, root.DescendantAdded:Connect(function(instance)
        task.defer(consider, instance)
    end))
end

-- Tokens must stay collectable: hidden, never deleted.
local function hideTokens()
    local tokens = inFolder("Collectibles")
    if tokens then
        hideDescendants("antilag.hidetokens", tokens)
    end
end

-- Mark towers (Stations) ----------------------------------------------------------
-- Atlas hooks StationsListener.Actions.* so a tower is never built; Atlas X
-- does the same. Spawn gets { Id, Radius, Targets, Model }. Towers that are
-- skipped are remembered by Id and their later calls (AnimDestroy ...) are
-- skipped too, since the game would look for parts that were never built.
-- Towers that already stand are left to the game.
local PRECISE_MARK_DECAL = "http://www.roblox.com/asset/?id=8173559749"
local STATION_ACTIONS = { "Spawn", "AnimCreate", "AnimDestroy", "Destroy", "Activate", "Deactivate" }
local stationHooks = {} -- action name -> { fn, original }
local skippedStations = {} -- Id -> true

local function keepStation(data)
    if not Config.get("autofarm.farmprecisemark") then
        return false
    end
    local model = type(data) == "table" and data.Model
    local sign = model and model:FindFirstChild("Sign")
    local decal = sign and sign:FindFirstChild("FrontDecal")
    return decal == nil or decal.Texture == PRECISE_MARK_DECAL -- unknown sign: build it, to be safe
end

local function unhookStations()
    for name, hook in pairs(stationHooks) do
        pcall(hookfunction, hook.fn, hook.original)
        stationHooks[name] = nil
    end
end

local function hideMarks()
    local listener = GameModules.get("ClientScripts/Listeners/StationsListener")
    local actions = listener and listener.Actions
    if type(actions) ~= "table" or type(hookfunction) ~= "function" then
        Logger.warn("Hide Marks: the game's mark towers cannot be intercepted on this executor")
        return
    end
    local wrap = type(newcclosure) == "function" and newcclosure or function(f)
        return f
    end
    for _, name in ipairs(STATION_ACTIONS) do
        local fn = actions[name]
        if type(fn) == "function" then
            local original
            local ok, previous = pcall(hookfunction, fn, wrap(function(data, ...)
                local id = type(data) == "table" and data.Id
                if name == "Spawn" and id ~= nil and not keepStation(data) then
                    skippedStations[id] = true
                    local model = data.Model
                    if model then
                        task.defer(destroyNow, model) -- the empty shell the game made
                    end
                    return nil
                end
                if id ~= nil and skippedStations[id] then
                    if name == "AnimDestroy" or name == "Destroy" then
                        skippedStations[id] = nil
                    end
                    return nil
                end
                return original(data, ...)
            end))
            if ok then
                original = previous
                stationHooks[name] = { fn = fn, original = previous }
            end
        end
    end
    TaskManager:Add("antilag.marks", unhookStations)
end

-- Fuzz bombs: hidden for good (their script keeps using them).
local function hideFuzzBombs()
    local particles = inFolder("Particles")
    if not particles then
        return
    end
    local function consider(child)
        if child.Name == "DustBunnyInstance" and not Config.get("autofarm.farmfuzzbombs") then
            hideDescendants("antilag.fuzz." .. tostring(child), child)
        end
    end
    for _, child in ipairs(particles:GetChildren()) do
        consider(child)
    end
    TaskManager:Add("antilag.fuzzbombs", particles.ChildAdded:Connect(function(child)
        task.delay(0.05, consider, child)
    end))
end

-- Duped tokens (Digital Bee): drawn under the camera. Hidden for good, not deleted: the
-- game's animator keeps them and Farm Duped Tokens still reads their positions and rings.
local function hideDupedTokens()
    local camera = workspace.CurrentCamera
    if not camera then
        return
    end
    local function wanted(instance)
        if instance:IsA("BillboardGui") then
            pcall(function()
                instance.Enabled = false
            end)
        end
        return true
    end
    local folder = camera:FindFirstChild("DupedTokens")
    if folder then
        hideDescendants("antilag.hideduped", folder, wanted)
        return
    end
    -- the folder appears with the first duped token
    TaskManager:Add("antilag.hideduped.folder", camera.ChildAdded:Connect(function(child)
        if child.Name == "DupedTokens" then
            hideDescendants("antilag.hideduped", child, wanted)
        end
    end))
end

-- Precise targets: the "Crosshair" parts the Precise bee's token makes in
-- workspace.Particles. They are only drawn invisible (LocalTransparencyModifier);
-- Atlas X's own Precise tracking reads the game's effect events, not these
-- parts, so Autofarm still touches and stands in the targets. Each crosshair
-- lives only a few seconds, so no per-part connection is kept.
local function hidePreciseTargets()
    local particles = inFolder("Particles")
    if not particles then
        return
    end
    local function consider(child)
        if child.Name == "Crosshair" and child.Parent then
            hideLooks(child)
            for _, descendant in ipairs(child:GetDescendants()) do
                hideLooks(descendant)
            end
        end
    end
    for _, child in ipairs(particles:GetChildren()) do
        consider(child)
    end
    TaskManager:Add("antilag.crosshairs", particles.ChildAdded:Connect(function(child)
        task.defer(consider, child)
    end))
end

-- Textures and decals on the static map only. Anything under the game's
-- moving parts (Particles, Stations, Collectibles, Gadgets ...) is left
-- alone: its scripts read those decals and threw errors when they went.
local TEXTURE_ROOTS = {
    "Map", "Decorations", "FieldDecos", "HiveDeco", "Honeycombs", "Platforms",
    "HivePlatforms", "Territories", "Paths", "Cave", "Models", "Campsite",
}

local function wipeTextures()
    for _, rootName in ipairs(TEXTURE_ROOTS) do
        local root = inFolder(rootName)
        if root then
            wipeDescendants("antilag.textures." .. rootName, root, function(instance)
                return instance:IsA("Texture") or instance:IsA("Decal")
            end)
        end
    end
end

-- Other players: hidden for good (their characters' scripts keep running).
local function hideCharacter(character)
    if character then
        for _, part in ipairs(character:GetDescendants()) do
            hideLooks(part)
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

-- Falling coconuts, stars and meteors (FallingCoconut, FallingStar, MythicMeteor ...) make the
-- warning disks Atlas X farms them by.
local function fallingWanted()
    for _, flag in ipairs({
        "autofarm.farmshowers", "autofarm.farmmeteorshowers", "autofarm.farmcoconuts", "autofarm.farmcombococonuts",
        "convert.coconut", "detected.fastshowertween", "detected.fastcoconuttween",
    }) do
        if Config.get(flag) == true then
            return true
        end
    end
    return false
end

local function effectAllowed(name)
    local lite = Config.get("special.lite")
    if PRECISE_EFFECTS[name] then
        return not (lite or Config.get("antilag.hideprecise"))
    end
    if not (lite or Config.get("misc.hideparticles")) or ALWAYS_SHOWN[name] then
        return true
    end
    -- Atlas X finds bubbles and fires as objects, so keep them while it
    -- farms or faces them.
    if name == "Bubble" then
        return Config.get("autofarm.farmbubbles") or Config.get("face.bubbles") or Config.get("face.gbubbles")
    elseif name == "LocalFlames" then
        return Config.get("autofarm.farmflames") or Config.get("face.fires")
    elseif type(name) == "string" and (string.find(name, "Falling", 1, true) or string.find(name, "Meteor", 1, true)) then
        return fallingWanted()
    end
    return false
end

local function effectFilter(name)
    return effectAllowed(name)
end

local function updateEffectHook()
    if Config.get("misc.hideparticles") or Config.get("antilag.hideprecise") or Config.get("special.lite") then
        Effects.setFilter(effectFilter)
    else
        Effects.setFilter(nil)
    end
end

function Performance.init()
    Config.onChanged("antilag.hideprecise", updateEffectHook)
    Config.onChanged("misc.hideparticles", updateEffectHook)
    Config.onChanged("special.lite", updateEffectHook)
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
    permanent("antilag.hidetokens", "Hide Tokens", hideTokens)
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
    permanent("antilag.textures", "Destroy Textures", wipeTextures)
    permanent("antilag.hidebees", "Hide Bees", function()
        local bees = inFolder("Bees")
        if bees then
            hideDescendants("antilag.hidebees", bees)
        end
    end)
    permanent("antilag.hidemarks", "Hide Marks", hideMarks)
    permanent("antilag.hidefuzz", "Hide Fuzz Bombs", hideFuzzBombs)
    permanent("antilag.hideprecisetargets", "Hide Precise Targets", hidePreciseTargets)
    permanent("antilag.hideduped", "Hide Duped Tokens", hideDupedTokens)
    permanent("antilag.hideplayers", "Hide Other Players", function()
        local me = Player.get()
        TaskManager:Loop("antilag.hideplayers", 2, function()
            for _, other in ipairs(Services.Players:GetPlayers()) do
                if other ~= me then
                    hideCharacter(other.Character)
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
