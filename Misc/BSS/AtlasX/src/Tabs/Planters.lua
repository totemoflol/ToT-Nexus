--[[
    Tabs/Planters.lua
    Three planter slots with planter, field and growth time.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local Fields = require("Game/Fields")
local TaskManager = require("Core/TaskManager")
local AutoPlanters = require("Features/Planters/AutoPlanters")

return function(window)
    local tab = window:AddTab({ Name = "Planters", Icon = "P", Split = true })

    local main = tab:AddSection("Auto Planters")
    main:AddSwitch({ Text = "Auto Planters", Flag = "planters.enabled", Tooltip = "Plant and harvest the enabled slots" })
    local statusLabel = main:AddLabel({ Text = AutoPlanters.describe(), Sub = true })
    TaskManager:Loop("ui.planters", 2, function()
        statusLabel:Set(AutoPlanters.describe())
    end)
    main:AddButton({
        Text = "Reset Timers",
        Tooltip = "Forget planted planters (use after harvesting by hand)",
        Callback = function()
            AutoPlanters.resetTimers()
            statusLabel:Set(AutoPlanters.describe())
        end,
    })

    for index = 1, 3 do
        local prefix = "planters.slot" .. index
        local section = tab:AddSection("Planter " .. index, index ~= 1)
        section:AddSwitch({ Text = "Use This Slot", Flag = prefix .. ".enabled" })
        section:AddDropdown({ Text = "Planter", Flag = prefix .. ".planter", Options = Data.Planters })
        section:AddDropdown({ Text = "Field", Flag = prefix .. ".field", Options = Fields.names })
        section:AddSlider({ Text = "Harvest After", Flag = prefix .. ".hours", Min = 0.5, Max = 24, Step = 0.5, Suffix = "h" })
    end

    return tab
end
