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
