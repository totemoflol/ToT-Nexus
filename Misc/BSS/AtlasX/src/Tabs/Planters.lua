--[[
    Tabs/Planters.lua
    Atlas's Planters tab. There is no screenshot of it, so the controls come
    from Atlas's planters.* config keys and handlers ("Auto Planters",
    "Auto Quest Planters", planters.method / cycles / nectar); Atlas X's
    three manual slots follow. " !" marks Atlas features Atlas X does not
    have yet.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local Fields = require("Game/Fields")
local AutoPlanters = require("Features/Planters/AutoPlanters")

return function(window)
    local tab = window:AddTab({ Name = "Planters", Icon = "P", Split = true })

    local main = tab:AddSection("Planters")
    main:AddSwitch({ Text = "Auto Planters", Flag = "planters.enabled", Tooltip = "Plant and harvest the enabled slots" })
    main:AddMissing("Dropdown", "Planter Method", { Note = "Atlas X plants the three manual slots below." })
    main:AddMissing("Switch", "Auto Quest Planters")
    main:AddMissing("Dropdown", "Nectar Priority")
    main:AddMissing("Slider", "Planter Cycles")
    local statusLabel = main:AddLabel({ Text = AutoPlanters.describe(), Sub = true })
    main:AddButton({
        Text = "Reset Timers",
        Tooltip = "Forget planted planters (use after harvesting by hand)",
        Callback = function()
            AutoPlanters.resetTimers()
            statusLabel:Set(AutoPlanters.describe())
        end,
    })
    tab:Loop("ui.planters", 2, function()
        statusLabel:Set(AutoPlanters.describe())
    end)

    -- Atlas X manual slots (Atlas planters.manual)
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
