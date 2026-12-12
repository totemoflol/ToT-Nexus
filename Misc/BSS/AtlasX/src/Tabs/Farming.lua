--[[
    Tabs/Farming.lua
    Atlas's Farming tab. Folder order and the open folders (Farming, Sprout
    Settings) are from screenshots of Atlas v1.0; the contents of folders
    that are closed in those screenshots come from Atlas's config keys and
    handlers. Controls marked " !" are Atlas features Atlas X does not have
    yet (UI/Controls/Missing.lua). Atlas X's own extras follow Atlas's
    controls in the same folder.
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
    -- [Atlas shot] Field, Autofarm, Auto Sprinkler, Auto Dig
    local farm = tab:AddSection("Farming")
    farm:AddDropdown({ Text = "Field", Flag = "autofarm.field1", Options = Fields.names })
    farm:AddSwitch({ Text = "Autofarm", Flag = "autofarm.enabled", Tooltip = "Farm the selected field and convert when full" })
    farm:AddSwitch({ Text = "Auto Sprinkler", Flag = "autofarm.autosprinkler" })
    farm:AddSwitch({ Text = "Auto Dig", Flag = "autofarm.autodig", Tooltip = "Swing the collector while farming" })

    -- Atlas autofarm.* keys
    local settings = tab:AddSection("Farm Settings", false, true)
    settings:AddDropdown({ Text = "Pattern", Flag = "autofarm.pattern", Options = Patterns.allNames })
    settings:AddMissing("Dropdown", "Pattern Start")
    settings:AddMissing("Dropdown", "Sprinkler Position")
    settings:AddDropdown({ Text = "Field 2", Flag = "autofarm.field2", Options = Fields.namesWithNone, Tooltip = "Used when Debug > Farm Multiple Fields is on" })
    settings:AddDropdown({ Text = "Field 3", Flag = "autofarm.field3", Options = Fields.namesWithNone, Tooltip = "Used when Debug > Farm Multiple Fields is on" })
    settings:AddSlider({ Text = "Field Interval", Flag = "autofarm.fieldinterval", Min = 1, Max = 60, Suffix = "m" })
    settings:AddMissing("Switch", "Priority Tokens")
    settings:AddSwitch({ Text = "Farm Bubbles", Flag = "autofarm.farmbubbles" })
    settings:AddMissing("Switch", "Farm Balloons")
    settings:AddSwitch({ Text = "Farm Fires", Flag = "autofarm.farmflames" })
    settings:AddSwitch({ Text = "Farm Clouds", Flag = "autofarm.farmclouds" })
    settings:AddMissing("Switch", "Farm Leaves")
    settings:AddMissing("Switch", "Farm Marks")
    settings:AddMissing("Switch", "Farm Precise")
    settings:AddMissing("Switch", "Farm Precise Mark")
    settings:AddMissing("Switch", "Farm Fuzz Bombs")
    settings:AddMissing("Switch", "Farm Fireflies")
    settings:AddMissing("Switch", "Farm Duped Tokens")
    settings:AddMissing("Switch", "Farm Blooms")
    settings:AddMissing("Switch", "Farm Petals")
    settings:AddMissing("Switch", "Farm Triangulate")
    settings:AddMissing("Switch", "Farm Coconuts")
    settings:AddMissing("Switch", "Farm Combo Coconuts")
    settings:AddMissing("Slider", "Combo Amount")
    settings:AddMissing("Switch", "Farm Showers")
    settings:AddMissing("Switch", "Farm Meteor Showers")
    settings:AddMissing("Switch", "Use Red Cannon")
    -- Atlas X
    settings:AddSlider({ Text = "Pattern Size", Flag = "autofarm.patternsize", Min = 10, Max = 100, Step = 5, Suffix = "%" })
    settings:AddDropdown({ Text = "Move In Field", Flag = "autofarm.movement", Options = { "Walk", "Tween" } })
    settings:AddSwitch({ Text = "Farm Tokens", Flag = "autofarm.farmtokens" })
    settings:AddSlider({ Text = "Token Radius", Flag = "autofarm.tokenradius", Min = 10, Max = 100, Suffix = " studs" })
    settings:AddDropdown({ Text = "Sprinkler", Flag = "autofarm.sprinkler", Options = Data.SprinklerNames })
    settings:AddButton({
        Text = "Place Sprinklers Again",
        Tooltip = "Sprinklers are placed again when Autofarm next reaches the field",
        Callback = function()
            Sprinklers.reset()
            window:Notify("Sprinklers", "Sprinklers will be placed when Autofarm reaches the field")
        end,
    })

    -- Atlas convert.* keys
    local convert = tab:AddSection("Convert Settings", false, true)
    convert:AddMissing("Switch", "Convert Honey")
    convert:AddSlider({ Text = "Convert At", Flag = "convert.convertHoneyAt", Min = 5, Max = 100, Step = 5, Suffix = "%" })
    convert:AddSlider({ Text = "Wait Before Converting", Flag = "convert.waitBeforeConverting", Min = 0, Max = 60, Suffix = "s" })
    convert:AddSlider({ Text = "Time To Wait", Flag = "convert.timeToWait", Min = 0, Max = 30, Suffix = "s" })
    convert:AddSwitch({ Text = "Convert Hive Balloon", Flag = "convert.convertHiveBalloon" })
    convert:AddTextbox({ Text = "Convert Balloon At", Flag = "convert.convertHiveBalloonAt", Numeric = true, Min = 0 })
    convert:AddMissing("Switch", "Always Convert Balloon")
    convert:AddMissing("Switch", "Convert At 6x Bubble Bloat")
    convert:AddMissing("Switch", "Convert In Field")
    convert:AddMissing("Switch", "Use Coconuts")
    convert:AddMissing("Slider", "Coconut At")
    convert:AddSwitch({ Text = "Instant Converter", Flag = "convert.instantToggle" })
    convert:AddDropdown({ Text = "Converter", Flag = "convert.instantType", Options = Data.InstantConverters })
    convert:AddSwitch({ Text = "Auto Honey Mask", Flag = "convert.autoHoneyMask", Tooltip = "Wear the Honey Mask while converting" })
    convert:AddDropdown({ Text = "Default Mask", Flag = "convert.defaultMask", Options = Data.Masks })
    convert:AddMissing("Switch", "Reset When Converting")
    convert:AddMissing("Switch", "Stand In Precise")
    convert:AddButton({
        Text = "Convert Now",
        Callback = function()
            local ok, err = Convert.convertNow()
            window:Notify("Convert", ok and "Converting" or ("Failed: " .. tostring(err)))
        end,
    })

    -- Atlas autofarm.auto*star keys
    local stars = tab:AddSection("Guiding Star Settings", false, true, { Missing = true })
    stars:AddMissing("Switch", "Auto Guiding Star")
    stars:AddMissing("Switch", "Auto Gummy Star")
    stars:AddMissing("Switch", "Auto Pop Star")
    stars:AddMissing("Switch", "Auto Scorching Star")

    -- Atlas misc.custompatterns. Atlas X's own patterns are JSON point lists.
    local patterns = tab:AddSection("Natro Patterns", false, true)
    patterns:AddMissing("Button", "Load Natro Patterns")
    patterns:AddLabel({ Text = 'Atlas X patterns (JSON): {"name":"Zigzag","points":[[-1,-1],[1,0],[-1,1]]} (x, z from -1 to 1)', Sub = true })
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

    -- Atlas face.* keys
    local face = tab:AddSection("Face Settings", false, true, { Missing = true })
    face:AddMissing("Dropdown", "Face Method")
    face:AddMissing("Switch", "Shift Lock")
    face:AddMissing("Dropdown", "Shift Lock Direction")
    face:AddMissing("Switch", "Face Center")
    face:AddMissing("Switch", "Face Balloons")
    face:AddMissing("Switch", "Face Gifted Balloons")
    face:AddMissing("Switch", "Face Bubbles")
    face:AddMissing("Switch", "Face Gifted Bubbles")
    face:AddMissing("Switch", "Face Blooms")
    face:AddMissing("Switch", "Face Fires")
    face:AddMissing("Slider", "Face Refresh")

    -- Right column -----------------------------------------------------------
    -- [Atlas shot] open, in this order
    local sprouts = tab:AddSection("Sprout Settings", true, false, { Missing = true })
    sprouts:AddMissing("Switch", "Farm Sprouts")
    sprouts:AddMissing("Dropdown", "Allowed Fields")
    sprouts:AddMissing("Dropdown", "Sprout Rarity")
    sprouts:AddMissing("Switch", "Auto Plant Sprouts")
    sprouts:AddMissing("Switch", "Collect Tokens")
    sprouts:AddMissing("Switch", "Plant During Day Only")
    sprouts:AddMissing("Switch", "Plant During Night Only")
    sprouts:AddMissing("Textbox", "Amount To Plant", { Wide = true })
    sprouts:AddMissing("Label", "Amount Left: ?")

    local puffs = tab:AddSection("Puffshrooms", true, true)
    puffs:AddSwitch({ Text = "Farm Puffshrooms", Flag = "puffshrooms.enabled", Tooltip = "Find puffshrooms and farm them down" })
    puffs:AddModal({ Text = "Rarities", Flag = "puffshrooms.rarities", Options = Data.PuffshroomRarities })
    puffs:AddSlider({ Text = "Min Level", Flag = "puffshrooms.minlevel", Min = 1, Max = 50 })
    puffs:AddSlider({ Text = "Max Level", Flag = "puffshrooms.maxlevel", Min = 1, Max = 50 })
    puffs:AddSwitch({ Text = "Highest Level First", Flag = "puffshrooms.highlvlpriority" })
    puffs:AddDropdown({ Text = "Priority Field", Flag = "puffshrooms.priorityfield", Options = Fields.namesWithNone })
    puffs:AddModal({ Text = "Ignore Fields", Flag = "puffshrooms.blacklist", Options = Data.Fields })
    puffs:AddSlider({ Text = "Give Up After", Flag = "puffshrooms.maxtime", Min = 1, Max = 20, Suffix = "m" })

    -- Atlas misc.follow / misc.followfieldblacklist
    local follow = tab:AddSection("Follow Player", true, true, { Missing = true })
    follow:AddMissing("Switch", "Follow Player")
    follow:AddMissing("Textbox", "Player Name")
    follow:AddMissing("Dropdown", "Field Blacklist")

    -- Atlas "Farm Badges"
    local badges = tab:AddSection("Badges", true, true, { Missing = true })
    badges:AddMissing("Switch", "Farm Badges")

    return tab
end
