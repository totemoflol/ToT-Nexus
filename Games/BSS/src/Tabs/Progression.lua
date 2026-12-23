--[[
    Tabs/Progression.lua
    Auto Progression (Features/Progression/): the route, what it farms and what it does with
    the bees. In Atlas this is a folder of the Toys tab.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local AutoProgression = require("Features/Progression/AutoProgression")

return function(window)
    local tab = window:AddTab({ Name = "Progression", Split = true })

    local function notify(message)
        window:Notify("Auto Progression", message)
    end

    -- Left column ------------------------------------------------------------
    local main = tab:AddSection("Auto Progression")
    main:AddSwitch({
        Text = "Auto Progression",
        Flag = "progression.enabled",
        Tooltip = "Works through the route in order: purchases, bees (hive slots + basic eggs), fields, codes. A route is built in; paste your own under Route",
    })
    local status = main:AddLabel({ Text = AutoProgression.status(), Sub = true })
    main:AddSwitch({ Text = "Equip After Buying", Flag = "progression.equip", Tooltip = "Put on a bought collector or accessory when it beats what you wear in that slot" })
    main:AddTextbox({ Text = "Keep Honey", Flag = "progression.keephoney", Numeric = true, Min = 0, Placeholder = "0" })
    main:AddSlider({ Text = "Check Every", Flag = "progression.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
    main:AddSwitch({ Text = "Show Blender Messages", Flag = "progression.blendermessages", Tooltip = "A message on screen when the Blender takes, finishes or refuses an order" })

    local route = tab:AddSection("Route")
    local routeBox
    routeBox = route:AddTextbox({
        Placeholder = "Import Route",
        Tooltip = "Paste a route (JSON) and press Enter",
        Callback = function(text)
            if type(text) ~= "string" or text == "" then
                return
            end
            local _, message = AutoProgression.importRoute(text)
            notify(message)
            routeBox:Set("")
        end,
    })
    local buttons = route:AddRow()
    buttons:AddButton({
        Text = "Export Route",
        Callback = function()
            local json = AutoProgression.exportRoute()
            if Env.setclipboard and json then
                Env.setclipboard(json)
                notify("Exported route to clipboard")
            else
                notify("Clipboard is not available in this executor")
            end
        end,
    })
    buttons:AddButton({
        Text = "Reset Route",
        Callback = function()
            AutoProgression.resetRoute()
            notify("Using the built-in route")
        end,
    })
    route:AddButton({
        Text = "Reset Progress",
        Callback = function()
            AutoProgression.resetProgress()
            notify("Route progress reset")
        end,
    })

    -- Right column -----------------------------------------------------------
    local field = tab:AddSection("Field", true)
    field:AddSwitch({
        Text = "Farm Best Field",
        Flag = "progression.bestfield",
        Tooltip = "Send Autofarm to the best field your bee count allows (quest farming comes first)",
    })
    field:AddDropdown({ Text = "Field Colour", Flag = "progression.fieldcolor", Options = { "Any", "White", "Red", "Blue" } })

    local bees = tab:AddSection("Bees", true)
    bees:AddSwitch({ Text = "No Basic Bees", Flag = "progression.nobasic", Tooltip = "A Royal Jelly on every plain Basic Bee, bought when the honey is there (250k each). Gifted Basic Bees are left alone" })
    bees:AddSwitch({ Text = "Roll Gifted Basic Bee", Flag = "progression.giftedbasic", Tooltip = "Alternates Basic eggs and Royal Jelly on one low bee until a Gifted Basic Bee comes out. Uses what you own, and buys only with honey above 10M" })
    bees:AddSlider({ Text = "Gifted Basic From Bees", Flag = "progression.giftedbasicbees", Min = 10, Max = 50, Step = 1 })

    tab:Loop("ui.progression", 2, function()
        status:Set(AutoProgression.status())
    end)

    return tab
end
