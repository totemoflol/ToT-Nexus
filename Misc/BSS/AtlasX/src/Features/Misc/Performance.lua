--[[
    Features/Misc/Performance.lua
    Anti-lag options (Atlas "anti-lag" handlers):

      misc.disablepopups  PlayerSettingsEvent("PollenPopUps", false), the
                          same call Atlas makes; restored when switched off.
      misc.hideparticles  disables ParticleEmitters (except puffshroom
                          spores, which Atlas also kept). Reversible: the
                          emitters are re-enabled when switched off.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Remotes = require("Game/Remotes")

local Performance = {}

local disabledEmitters = setmetatable({}, { __mode = "k" })

local function disableEmitter(instance)
    if instance:IsA("ParticleEmitter") and instance.Name ~= "PuffshroomSpores" and instance.Enabled then
        instance.Enabled = false
        disabledEmitters[instance] = true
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
end

return Performance
