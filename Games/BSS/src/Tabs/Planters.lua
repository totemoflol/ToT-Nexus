--[[
    Tabs/Planters.lua
    left   Planters: the switch and one row per slot
    right  Growing: how far each planter is
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local AutoPlanters = require("Features/Planters/AutoPlanters")
local Widgets = require("UI/Widgets")

local SLOTS = 3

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

    local main = tab:AddCard("Planters")
    main:AddFeature({
        Text = "Use Planters",
        Flag = "planters.enabled",
        Tooltip = "Plants and harvests the slots that are switched on",
        Detail = function()
            return Config.get("planters.method") == "Nectar" and "by nectar" or ""
        end,
        Settings = function(page)
            page:AddDropdown({
                Text = "Field Chosen By",
                Flag = "planters.method",
                Options = { "Manual", "Nectar" },
                Wide = true,
                Tooltip = "Manual: each slot's own field. Nectar: the field of the nectar (from Nectars To Keep Up) with the least buff time left; the slot keeps its planter and harvest time",
            })
            local nectarNames = {}
            for _, nectar in ipairs(Data.Nectars) do
                table.insert(nectarNames, nectar[1])
            end
            page:AddModal({ Text = "Nectars To Keep Up", Flag = "planters.nectars", Options = nectarNames })
            page:AddSwitch({
                Text = "Quests First",
                Flag = "planters.quests",
                Tooltip = "Plant first in the field a quest task asks for (nectar or pollen)",
            })
            page:AddSlider({
                Text = "Steps Per Slot",
                Flag = "planters.cycles",
                Min = 1,
                Max = SLOTS,
                Tooltip = "After each harvest a slot goes on to its next planter and field, then starts over. 1 = always its first",
            })
            page:AddButton({
                Text = "Reset Timers",
                Tooltip = "Forget planted planters (use after harvesting by hand)",
                Callback = AutoPlanters.resetTimers,
            })
        end,
    })
    for index = 1, SLOTS do
        local prefix = "planters.slot" .. index
        main:AddFeature({
            Text = "Planter " .. index,
            Flag = prefix .. ".enabled",
            Detail = function()
                return tostring(Config.get(prefix .. ".planter"))
            end,
            Settings = function(page)
                page:AddDropdown({ Text = "Planter", Flag = prefix .. ".planter", Options = Data.Planters })
                page:AddDropdown({ Text = "Field", Flag = prefix .. ".field", Options = Fields.names })
                page:AddSlider({ Text = "Harvest After", Flag = prefix .. ".hours", Min = 0.5, Max = 24, Step = 0.5, Suffix = "h", Tooltip = "At the latest. A planter that is fully grown sooner is harvested then" })
                -- only with more steps
                local later = {}
                for step = 2, SLOTS do
                    later[step] = {
                        page:AddDropdown({ Text = ("Step %d Planter"):format(step), Flag = prefix .. ".planter" .. step, Options = withSame(Data.Planters) }),
                        page:AddDropdown({ Text = ("Step %d Field"):format(step), Flag = prefix .. ".field" .. step, Options = withSame(Fields.names) }),
                    }
                end
                page:Watch("planters.cycles", function()
                    for step, controls in pairs(later) do
                        for _, control in ipairs(controls) do
                            page:SetShown(control.Frame, step <= (tonumber(Config.get("planters.cycles")) or 1))
                        end
                    end
                end)
            end,
        })
    end

    local growing = tab:AddCard("Growing", true)
    local none = growing:AddLabel({ Text = "No planter is switched on", Sub = true })
    local names, meters = {}, {}
    for index = 1, SLOTS do
        meters[index] = Widgets.meter(growing, "Planter " .. index)
        names[index] = growing:AddLabel({ Text = "-", Sub = true })
    end
    tab:Loop("ui.planters", 2, function()
        local any = false
        for index, slot in ipairs(AutoPlanters.slots()) do
            any = any or slot.On
            meters[index]:Set(slot.Grown or 0, slot.Text)
            names[index]:Set(("%s in the %s"):format(slot.Name, slot.Field))
            growing:SetShown(meters[index].Frame, slot.On)
            growing:SetShown(names[index].Frame, slot.On)
        end
        growing:SetShown(none.Frame, not any)
    end)

    return tab
end
