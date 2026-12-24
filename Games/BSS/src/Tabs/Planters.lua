--[[
    Tabs/Planters.lua
    Atlas's Planters tab. There is no screenshot of it, so the controls come
    from Atlas's planters.* config keys and handlers ("Auto Planters",
    "Auto Quest Planters", planters.method / cycles / nectar); ToT Hub's
    three manual slots follow, each with up to three cycle steps.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Data = require("Game/Data")
local Fields = require("Game/Fields")
local AutoPlanters = require("Features/Planters/AutoPlanters")

-- "Same" (as the slot's first), then the list.
local function withSame(source)
    return function()
        local list = { "Same" }
        for _, name in ipairs(type(source) == "function" and source() or source) do
            table.insert(list, name)
        end
        return list
    end
end

return function(window)
    local tab = window:AddTab({ Name = "Planters", Split = true })

    local main = tab:AddSection("Planters")
    main:AddSwitch({ Text = "Use Planters", Flag = "planters.enabled", Tooltip = "Plant and harvest the enabled slots" })
    main:AddDropdown({
        Text = "Field Chosen By",
        Flag = "planters.method",
        Options = { "Manual", "Nectar" },
        Wide = true,
        Tooltip = "Manual: each slot's own field. Nectar: the field of the nectar (from Nectars To Keep Up) with the least buff time left; the slot keeps its planter and harvest time",
    })
    main:AddSwitch({
        Text = "Quests First",
        Flag = "planters.quests",
        Tooltip = "Plant first in the field a quest task asks for (nectar or pollen)",
    })
    local nectarNames = {}
    for _, nectar in ipairs(Data.Nectars) do
        table.insert(nectarNames, nectar[1])
    end
    main:AddModal({ Text = "Nectars To Keep Up", Flag = "planters.nectars", Options = nectarNames })
    main:AddSlider({
        Text = "Steps Per Slot",
        Flag = "planters.cycles",
        Min = 1,
        Max = 3,
        Tooltip = "After each harvest a slot goes on to its next planter and field, then starts over. 1 = always its first",
    })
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

    -- ToT Hub manual slots (Atlas planters.manual)
    for index = 1, 3 do
        local prefix = "planters.slot" .. index
        local section = tab:AddSection("Planter " .. index, index ~= 1)
        section:AddSwitch({ Text = "Use This Slot", Flag = prefix .. ".enabled" })
        section:AddDropdown({ Text = "Planter", Flag = prefix .. ".planter", Options = Data.Planters })
        section:AddDropdown({ Text = "Field", Flag = prefix .. ".field", Options = Fields.names })
        for step = 2, 3 do
            section:AddDropdown({ Text = ("Step %d Planter"):format(step), Flag = prefix .. ".planter" .. step, Options = withSame(Data.Planters) })
            section:AddDropdown({ Text = ("Step %d Field"):format(step), Flag = prefix .. ".field" .. step, Options = withSame(Fields.names) })
        end
        section:AddSlider({ Text = "Harvest After", Flag = prefix .. ".hours", Min = 0.5, Max = 24, Step = 0.5, Suffix = "h", Tooltip = "At the latest. A planter that is fully grown sooner is harvested then" })
    end

    return tab
end
