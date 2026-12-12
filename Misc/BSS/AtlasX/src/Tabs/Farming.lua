--[[
    Tabs/Farming.lua
    Laid out like Atlas's Farming tab: "Farming" (field, Autofarm, sprinkler,
    dig) open, then Farm Settings, Convert Settings, Field Rotation and
    Custom Patterns closed; Puffshrooms on the right. Every control is bound
    to a setting in Configuration/Defaults.lua.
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

    -- Left column (Atlas: "Farming" open, the settings folders closed) --------
    local farm = tab:AddSection("Farming")
    farm:AddDropdown({ Text = "Field", Flag = "autofarm.field1", Options = Fields.names })
    farm:AddSwitch({ Text = "Autofarm", Flag = "autofarm.enabled", Tooltip = "Farm the selected field and convert when full" })
    farm:AddSwitch({ Text = "Auto Sprinkler", Flag = "autofarm.autosprinkler" })
    farm:AddSwitch({ Text = "Auto Dig", Flag = "autofarm.autodig", Tooltip = "Swing the collector while farming" })

    local settings = tab:AddSection("Farm Settings", false, true)
    settings:AddDropdown({ Text = "Pattern", Flag = "autofarm.pattern", Options = Patterns.allNames })
    settings:AddSlider({ Text = "Pattern Size", Flag = "autofarm.patternsize", Min = 10, Max = 100, Step = 5, Suffix = "%" })
    settings:AddDropdown({ Text = "Move In Field", Flag = "autofarm.movement", Options = { "Walk", "Tween" } })
    settings:AddSwitch({ Text = "Farm Tokens", Flag = "autofarm.farmtokens" })
    settings:AddSlider({ Text = "Token Radius", Flag = "autofarm.tokenradius", Min = 10, Max = 100, Suffix = " studs" })
    settings:AddSwitch({ Text = "Farm Bubbles", Flag = "autofarm.farmbubbles" })
    settings:AddSwitch({ Text = "Farm Flames", Flag = "autofarm.farmflames" })
    settings:AddSwitch({ Text = "Farm Clouds", Flag = "autofarm.farmclouds" })
    settings:AddDropdown({ Text = "Sprinkler", Flag = "autofarm.sprinkler", Options = Data.SprinklerNames })
    settings:AddButton({
        Text = "Place Sprinklers Again",
        Tooltip = "Sprinklers are placed again when Autofarm next reaches the field",
        Callback = function()
            Sprinklers.reset()
            window:Notify("Sprinklers", "Sprinklers will be placed when Autofarm reaches the field")
        end,
    })

    local convert = tab:AddSection("Convert Settings", false, true)
    convert:AddSlider({ Text = "Convert At", Flag = "convert.convertHoneyAt", Min = 5, Max = 100, Step = 5, Suffix = "%" })
    convert:AddSlider({ Text = "Wait Before Converting", Flag = "convert.waitBeforeConverting", Min = 0, Max = 60, Suffix = "s" })
    convert:AddSlider({ Text = "Stay At Hive After", Flag = "convert.timeToWait", Min = 0, Max = 30, Suffix = "s" })
    convert:AddSwitch({ Text = "Convert Hive Balloon", Flag = "convert.convertHiveBalloon" })
    convert:AddTextbox({ Text = "Balloon Minimum", Flag = "convert.convertHiveBalloonAt", Numeric = true, Min = 0 })
    convert:AddSwitch({ Text = "Instant Converter", Flag = "convert.instantToggle" })
    convert:AddDropdown({ Text = "Converter", Flag = "convert.instantType", Options = Data.InstantConverters })
    convert:AddSwitch({ Text = "Honey Mask While Converting", Flag = "convert.autoHoneyMask" })
    convert:AddDropdown({ Text = "Default Mask", Flag = "convert.defaultMask", Options = Data.Masks })
    convert:AddButton({
        Text = "Convert Now",
        Callback = function()
            local ok, err = Convert.convertNow()
            window:Notify("Convert", ok and "Converting" or ("Failed: " .. tostring(err)))
        end,
    })

    local rotation = tab:AddSection("Field Rotation", false, true)
    rotation:AddSwitch({ Text = "Rotate Fields", Flag = "autofarm.rotate", Tooltip = "Cycle Field 1 -> 2 -> 3" })
    rotation:AddDropdown({ Text = "Field 2", Flag = "autofarm.field2", Options = Fields.namesWithNone })
    rotation:AddDropdown({ Text = "Field 3", Flag = "autofarm.field3", Options = Fields.namesWithNone })
    rotation:AddSlider({ Text = "Minutes Per Field", Flag = "autofarm.fieldinterval", Min = 1, Max = 60, Suffix = "m" })

    local patterns = tab:AddSection("Custom Patterns", false, true)
    patterns:AddLabel({ Text = 'Paste JSON: {"name":"Zigzag","points":[[-1,-1],[1,0],[-1,1]]} (x, z from -1 to 1)', Sub = true })
    local patternInput = patterns:AddTextbox({ Placeholder = "Pattern JSON...", Wide = true })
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
        Callback = function()
            local name = Config.get("autofarm.pattern")
            local ok, err = Patterns.deleteCustom(name)
            if ok then
                Config.set("autofarm.pattern", "Snake")
            end
            window:Notify("Patterns", ok and ("Deleted " .. name) or tostring(err))
        end,
    })

    -- Right column (Atlas keeps Puffshrooms on the Farming tab) ---------------
    local puffs = tab:AddSection("Puffshrooms", true)
    puffs:AddSwitch({ Text = "Farm Puffshrooms", Flag = "puffshrooms.enabled", Tooltip = "Find puffshrooms and farm them down" })
    puffs:AddModal({ Text = "Rarities", Flag = "puffshrooms.rarities", Options = Data.PuffshroomRarities })
    puffs:AddSlider({ Text = "Min Level", Flag = "puffshrooms.minlevel", Min = 1, Max = 50 })
    puffs:AddSlider({ Text = "Max Level", Flag = "puffshrooms.maxlevel", Min = 1, Max = 50 })
    puffs:AddSwitch({ Text = "Highest Level First", Flag = "puffshrooms.highlvlpriority" })
    puffs:AddDropdown({ Text = "Priority Field", Flag = "puffshrooms.priorityfield", Options = Fields.namesWithNone })
    puffs:AddModal({ Text = "Ignore Fields", Flag = "puffshrooms.blacklist", Options = Data.Fields })
    puffs:AddSlider({ Text = "Give Up After", Flag = "puffshrooms.maxtime", Min = 1, Max = 20, Suffix = "m" })

    return tab
end
