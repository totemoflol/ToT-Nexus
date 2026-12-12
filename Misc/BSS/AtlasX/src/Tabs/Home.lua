--[[
    Tabs/Home.lua
    Status overview, session stats and quick actions (Stop Everything).
    There is no screenshot of Atlas's Home tab, so this is Atlas X's own.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Runner = require("Features/Runner")
local Stats = require("Features/Home/Stats")
local Convert = require("Features/Farming/Convert")
local Autofarm = require("Features/Farming/Autofarm")

return function(window)
    local tab = window:AddTab({ Name = "Home", Icon = "H", Split = true })

    local status = tab:AddSection("Status")
    local taskLabel = status:AddLabel("Task: Idle")
    local fieldLabel = status:AddLabel({ Text = "Field: -", Sub = true })
    local statLabels = {}
    for _, line in ipairs(Stats.summary()) do
        statLabels[line[1]] = status:AddLabel({ Text = line[1] .. ": " .. line[2], Sub = true })
    end

    local function refresh()
        taskLabel:Set("Task: " .. Runner.status())
        fieldLabel:Set("Field: " .. tostring(Autofarm.currentField() or "-"))
        for _, line in ipairs(Stats.summary()) do
            local label = statLabels[line[1]]
            if label then
                label:Set(line[1] .. ": " .. line[2])
            end
        end
    end
    tab:Loop("ui.home", 1, refresh)

    local quick = tab:AddSection("Quick Actions", true)
    -- [Atlas] "Stop Everything" is a switch (runtimeFlags.stop): it pauses
    -- everything while on and leaves every setting as it is.
    local stopSwitch = quick:AddSwitch({
        Text = "Stop Everything",
        Default = Runner.isPaused(),
        Tooltip = "Pauses everything while on: nothing moves the character and automation stops. Your settings stay as they are; turn it off to carry on.",
        Callback = Runner.setPaused,
    })
    Runner.onPause(function(paused)
        if stopSwitch:Get() ~= paused then
            stopSwitch:Set(paused)
        end
    end)
    -- [QoL] Config > Interface > Stop Everything Key
    window.OnStopKey = function()
        Runner.setPaused(not Runner.isPaused())
        window:Notify("Stop Everything", Runner.isPaused() and "Paused" or "Resumed", 2)
    end
    quick:AddSwitch({ Text = "Autofarm", Flag = "autofarm.enabled", Tooltip = "Same switch as Farming > Autofarm" })
    quick:AddSwitch({ Text = "Auto Dispensers", Flag = "toys.enabled" })
    quick:AddSwitch({ Text = "Auto Quest", Flag = "autoquest.enabled" })
    quick:AddButton({
        Text = "Convert Now",
        Tooltip = "Go to the hive and start making honey",
        Callback = function()
            local ok, err = Convert.convertNow()
            window:Notify("Convert", ok and "Converting" or ("Failed: " .. tostring(err)))
        end,
    })
    quick:AddButton({
        Text = "Reset Session Stats",
        Callback = function()
            Stats.reset()
            refresh()
        end,
    })

    local about = tab:AddSection("About", true)
    about:AddLabel({
        Text = ("%s v%s - readable, modular rebuild of Atlas for Bee Swarm Simulator. Press %s or the AX button to hide/show."):format(
            Info.Name,
            Info.Version,
            tostring(Config.get("ui.togglekey"))
        ),
        Sub = true,
    })

    return tab
end
