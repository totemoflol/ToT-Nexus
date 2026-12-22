--[[
    Tabs/Planters.lua
    Atlas's Planters tab. There is no screenshot of it, so the controls come
    from Atlas's planters.* config keys and handlers ("Auto Planters",
    "Auto Quest Planters", planters.method / cycles / nectar); Atlas X's
    three manual slots follow. " !" marks Atlas features Atlas X does not
    have yet (planter cycles).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Theme = require("UI/Theme")
local AutoPlanters = require("Features/Planters/AutoPlanters")

return function(window)
    local tab = window:AddTab({ Name = "Planters", Split = true })

    local main = tab:AddSection("Planters")
    main:AddSwitch({ Text = "Auto Planters", Flag = "planters.enabled", Tooltip = "Plant and harvest the enabled slots" })
    main:AddDropdown({
        Text = "Planter Method",
        Flag = "planters.method",
        Options = { "Manual", "Nectar" },
        Width = Theme.Sizes.WideControlWidth,
        Tooltip = "Manual: each slot's own field. Nectar: the field of the nectar (from Nectar Priority) with the least buff time left; the slot keeps its planter and harvest time",
    })
    main:AddSwitch({
        Text = "Auto Quest Planters",
        Flag = "planters.quests",
        Tooltip = "Plant first in the field a quest task asks for (nectar or pollen)",
    })
    local nectarNames = {}
    for _, nectar in ipairs(Data.Nectars) do
        table.insert(nectarNames, nectar[1])
    end
    main:AddModal({ Text = "Nectar Priority", Flag = "planters.nectars", Options = nectarNames })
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
