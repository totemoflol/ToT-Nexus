--[[
    Tabs/Farming.lua
    Autofarm, field rotation, collection, sprinklers, convert and custom
    patterns. Every control is bound to a setting in Configuration/Defaults.lua.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Patterns = require("Features/Farming/Patterns")
local Sprinklers = require("Features/Farming/Sprinklers")
local Convert = require("Features/Farming/Convert")
local Config = require("Configuration/ConfigManager")

return function(window)
    local tab = window:AddTab({ Name = "Farming", Icon = "F", Split = true })

    -- Left column ------------------------------------------------------------
    local farm = tab:AddSection("Autofarm")
    farm:AddSwitch({ Text = "Enabled", Flag = "autofarm.enabled", Tooltip = "Farm the selected field and convert when full" })
    farm:AddDropdown({ Text = "Field", Flag = "autofarm.field1", Options = Fields.names })
    farm:AddDropdown({ Text = "Pattern", Flag = "autofarm.pattern", Options = Patterns.allNames })
    farm:AddSlider({ Text = "Pattern size", Flag = "autofarm.patternsize", Min = 10, Max = 100, Step = 5, Suffix = "%" })
    farm:AddDropdown({ Text = "Move in field", Flag = "autofarm.movement", Options = { "Walk", "Tween" } })
    farm:AddSwitch({ Text = "Auto dig", Flag = "autofarm.autodig", Tooltip = "Swing the collector while farming" })

    local rotation = tab:AddSection("Field Rotation")
    rotation:AddSwitch({ Text = "Rotate fields", Flag = "autofarm.rotate", Tooltip = "Cycle Field 1 -> 2 -> 3" })
    rotation:AddDropdown({ Text = "Field 2", Flag = "autofarm.field2", Options = Fields.namesWithNone })
    rotation:AddDropdown({ Text = "Field 3", Flag = "autofarm.field3", Options = Fields.namesWithNone })
    rotation:AddSlider({ Text = "Minutes per field", Flag = "autofarm.fieldinterval", Min = 1, Max = 60, Suffix = "m" })

    local patterns = tab:AddSection("Custom Patterns")
    patterns:AddLabel({ Text = 'Paste JSON: {"name":"Zigzag","points":[[-1,-1],[1,0],[-1,1]]} (x, z from -1 to 1)', Sub = true })
    local patternInput = patterns:AddTextbox({ Placeholder = "Pattern JSON..." })
    local patternRow = patterns:AddRow()
    patternRow:AddButton({
        Text = "Import",
        Callback = function()
            local ok, result = Patterns.import(patternInput:Get())
            window:Notify("Patterns", ok and ("Imported " .. result) or result)
        end,
    })
    patternRow:AddButton({
        Text = "Export",
        Callback = function()
            local name = Config.get("autofarm.pattern")
            local json = Patterns.export(name)
            if Env.setclipboard and json then
                Env.setclipboard(json)
                window:Notify("Patterns", "Copied " .. name .. " to clipboard")
            else
                patternInput:Set(json or "")
                window:Notify("Patterns", "Clipboard unavailable; JSON placed in the box")
            end
        end,
    })
    patternRow:AddButton({
        Text = "Delete",
        Danger = true,
        Callback = function()
            local name = Config.get("autofarm.pattern")
            local ok, err = Patterns.deleteCustom(name)
            if ok then
                Config.set("autofarm.pattern", "Snake")
            end
            window:Notify("Patterns", ok and ("Deleted " .. name) or tostring(err))
        end,
    })

    -- Right column -----------------------------------------------------------
    local collect = tab:AddSection("Collect", true)
    collect:AddSwitch({ Text = "Tokens", Flag = "autofarm.farmtokens" })
    collect:AddSlider({ Text = "Token radius", Flag = "autofarm.tokenradius", Min = 10, Max = 100, Suffix = " studs" })
    collect:AddSwitch({ Text = "Bubbles", Flag = "autofarm.farmbubbles" })
    collect:AddSwitch({ Text = "Flames", Flag = "autofarm.farmflames" })
    collect:AddSwitch({ Text = "Clouds", Flag = "autofarm.farmclouds" })

    local sprinklers = tab:AddSection("Sprinklers", true)
    sprinklers:AddSwitch({ Text = "Auto sprinkler", Flag = "autofarm.autosprinkler" })
    sprinklers:AddDropdown({ Text = "Sprinkler", Flag = "autofarm.sprinkler", Options = Data.SprinklerNames })
    sprinklers:AddButton({
        Text = "Place on next field visit",
        Callback = function()
            Sprinklers.reset()
            window:Notify("Sprinklers", "Sprinklers will be placed when Autofarm reaches the field")
        end,
    })

    local convert = tab:AddSection("Convert", true)
    convert:AddSlider({ Text = "Convert at", Flag = "convert.convertHoneyAt", Min = 5, Max = 100, Step = 5, Suffix = "%" })
    convert:AddSlider({ Text = "Wait before converting", Flag = "convert.waitBeforeConverting", Min = 0, Max = 60, Suffix = "s" })
    convert:AddSlider({ Text = "Stay at hive after", Flag = "convert.timeToWait", Min = 0, Max = 30, Suffix = "s" })
    convert:AddSwitch({ Text = "Convert hive balloon", Flag = "convert.convertHiveBalloon" })
    convert:AddTextbox({ Text = "Balloon minimum", Flag = "convert.convertHiveBalloonAt", Numeric = true, Min = 0 })
    convert:AddSwitch({ Text = "Instant converter", Flag = "convert.instantToggle" })
    convert:AddDropdown({ Text = "Converter", Flag = "convert.instantType", Options = Data.InstantConverters })
    convert:AddSwitch({ Text = "Honey Mask while converting", Flag = "convert.autoHoneyMask" })
    convert:AddDropdown({ Text = "Default mask", Flag = "convert.defaultMask", Options = Data.Masks })
    convert:AddButton({
        Text = "Convert Now",
        Callback = function()
            local ok, err = Convert.convertNow()
            window:Notify("Convert", ok and "Converting" or ("Failed: " .. tostring(err)))
        end,
    })

    return tab
end
