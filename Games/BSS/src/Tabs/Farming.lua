--[[
    Tabs/Farming.lua
    Atlas's Farming tab. Folder order and the open folders (Farming, Sprout
    Settings) are from screenshots of Atlas v1.0; the contents of folders
    that are closed in those screenshots come from Atlas's config keys and
    handlers. ToT Hub's own extras follow Atlas's
    controls in the same folder.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Paused = require("Configuration/Paused")
local Env = require("Core/Env")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local TokenKinds = require("Game/TokenKinds")
local Patterns = require("Features/Farming/Patterns")
local NatroPatterns = require("Features/Farming/NatroPatterns")
local Sprinklers = require("Features/Farming/Sprinklers")
local Convert = require("Features/Farming/Convert")
local Config = require("Configuration/ConfigManager")
local FollowPlayer = require("Features/Misc/FollowPlayer")
local Sprouts = require("Features/Farming/Sprouts")
local Badges = require("Features/Farming/Badges")
local Face = require("Features/Farming/Face")
local Stand = require("Features/Farming/Stand")
local Branch = require("UI/Branch")
local Logger = require("Core/Logger")

return function(window)
    local tab = window:AddTab({ Name = "Farming", Split = true })

    -- Left column ------------------------------------------------------------
    -- [Atlas shot] Field, Autofarm, Auto Sprinkler, Auto Dig
    local farm = tab:AddSection("Farming")
    farm:AddSwitch({ Text = "Autofarm", Flag = "autofarm.enabled", Tooltip = "Farm the selected field and convert when full" })
    farm:AddDropdown({ Text = "Field", Flag = "autofarm.field1", Options = Fields.names })

    local treeOk, treeError = pcall(function()
        -- A tree under Field: options that only matter while the farm field is the Coconut
        -- Field (the Coconut Crab spawns there); it is only there while that field is chosen.
        local COCONUT = "Coconut Field"
        local coconut = Branch.group(farm)
        coconut:AddSwitch({
            Text = "Kill Coconut Crab",
            Flag = "combat.killcrab",
            Tooltip = "On: fight the Coconut Crab when it spawns (same switch as Combat > Coconut Crab). Off: farm the Fallback Field while it is up",
        })
        coconut:AddDropdown({
            Text = "Kill Method",
            Flag = "combat.crabmethod",
            Options = { "Walk", "Tween" },
            Tooltip = "Tween: fly above the field and stand on an invisible platform where the crab cannot hurt you while the bees fight it (measured: the crab spawns for you there and does no damage). Walk: fight on the field (the crab hurts a lot).",
        })
        coconut:AddDropdown({
            Text = "Fallback Field",
            Flag = "autofarm.crabfallback",
            Options = function()
                local list = { "Auto" }
                for _, name in ipairs(Data.Fields) do
                    if name ~= COCONUT then
                        table.insert(list, name)
                    end
                end
                return list
            end,
            Tooltip = "Field to farm while the Coconut Crab is up and Kill Coconut Crab is off; Auto = the best white field your bees allow. Back to the Coconut Field when the crab is gone",
        })
        coconut:Layout()
        local function refreshCoconut()
            farm:SetShown(coconut.Frame, Config.get("autofarm.field1") == COCONUT)
        end
        refreshCoconut()
        window.Maid:Give(Config.onChanged("autofarm.field1", refreshCoconut))
    end)
    if not treeOk then
        Logger.warn("Coconut Field options could not be built: " .. tostring(treeError))
    end
    farm:AddSwitch({ Text = "Auto Sprinkler", Flag = "autofarm.autosprinkler" })
    farm:AddSwitch({ Text = "Auto Dig", Flag = "autofarm.autodig", Tooltip = "Swing your collector (scythe, rake ...) the whole time this is on" })
    farm:AddSwitch({
        Text = "Leave Dangerous Fields",
        Flag = "autofarm.leavedanger",
        Tooltip = "Died twice in a field: farm the best other one for 15 minutes, then try it again. A mob that wins a fight (Avoid Mobs, Kill mob) gets its field left at once, for 30 minutes or until the hive has more bees",
    })

    -- ToT Hub: stand on one spot facing one way, for collectors that hit in front
    local stand = tab:AddSection("Stand and Face", false, true)
    stand:AddSwitch({
        Text = "Stand Still Farming",
        Flag = "autofarm.stand",
        Tooltip = "Autofarm stands on one spot and faces one way instead of walking the pattern, for collectors that hit in front (Tide Popper, Dark Scythe). Keep Auto Dig on",
    })
    stand:AddDropdown({
        Text = "Facing",
        Flag = "autofarm.standfacing",
        Options = Stand.Facings,
        Tooltip = "Auto: the way you faced when you saved the spot, else along the field. Face Settings targets (balloons, bubbles, blooms, fires) still come first",
    })
    stand:AddDropdown({
        Text = "Tokens",
        Flag = "autofarm.standtokens",
        Options = Stand.TokenModes,
        Tooltip = "Get Nearby: fetch tokens within Token Range of the spot, then come back. Get All: every token in the field, then come back. Ignore: never leave the spot",
    })
    stand:AddSlider({ Text = "Token Range", Flag = "autofarm.standradius", Min = 4, Max = 40, Step = 1, Suffix = " studs", Tooltip = "Get Nearby: how far from the spot a token may be" })
    local spotRow = stand:AddRow()
    spotRow:AddButton({
        Text = "Save Spot Here",
        Tooltip = "Remembers where you stand and which way you face, for this field and the collector you hold. Switch Stand Still Farming off, walk there, face that way (shift lock helps), press this",
        Callback = function()
            local ok, detail = Stand.save()
            window:Notify("Stand and Face", ok and ("Spot saved: " .. detail) or detail)
        end,
    })
    spotRow:AddButton({
        Text = "Forget Spot",
        Callback = function()
            local ok, detail = Stand.forget()
            window:Notify("Stand and Face", ok and ("Spot forgotten: " .. detail) or detail)
        end,
    })
    local spotLabel = stand:AddLabel({ Text = "Spot: ...", Sub = true })
    tab:Loop("farming.standspot", 2, function()
        spotLabel:Set(Stand.describe())
    end)

    -- Atlas autofarm.* keys
    local farmSettings = tab:AddSection("Farm Settings", false, true)
    farmSettings:AddHeading("Moving")
    farmSettings:AddDropdown({ Text = "Pattern", Flag = "autofarm.pattern", Options = Patterns.allNames })
    farmSettings:AddDropdown({
        Text = "Pattern Start",
        Flag = "autofarm.patternstart",
        Options = { "Top Left", "Top Right", "Bottom Left", "Bottom Right", "Closest" },
        Tooltip = "Corner of the field where the pattern begins; Closest starts at the corner nearest to you",
    })
    farmSettings:AddSlider({ Text = "Pattern Size", Flag = "autofarm.patternsize", Min = 10, Max = 100, Step = 5, Suffix = "%" })
    farmSettings:AddDropdown({ Text = "Move In Field", Flag = "autofarm.movement", Options = { "Walk", "Tween" } })
    farmSettings:AddHeading("Tokens")
    farmSettings:AddSwitch({ Text = "Farm Tokens", Flag = "autofarm.farmtokens" })
    farmSettings:AddSwitch({
        Text = "Ignore Honey Tokens",
        Flag = "autofarm.ignorehoneytokens",
        Tooltip = "Leaves the plain honey tokens alone so only the power tokens are picked up",
    })
    farmSettings:AddModal({
        Text = "Priority Tokens",
        Flag = "autofarm.prioritytokens",
        Options = TokenKinds.options(),
        Tooltip = "Tokens picked up before all others (after falling coconuts and precise targets), nearest first. Choose abilities, fruit, treats or other items",
    })
    farmSettings:AddSwitch({ Text = "Farm Duped Tokens", Flag = "autofarm.farmdupedtokens", Tooltip = "Stand on the tokens a Digital Bee duplicates until they are charged. Needs a Digital Bee" })
    farmSettings:AddHeading("In the field")
    farmSettings:AddSwitch({ Text = "Farm Bubbles", Flag = "autofarm.farmbubbles" })
    farmSettings:AddSwitch({ Text = "Farm Balloons", Flag = "autofarm.farmballoons2", Tooltip = "Stand under your field balloons" })
    farmSettings:AddSwitch({ Text = "Farm Fires", Flag = "autofarm.farmflames" })
    farmSettings:AddSwitch({ Text = "Farm Clouds", Flag = "autofarm.farmclouds" })
    farmSettings:AddSwitch({ Text = "Farm Leaves", Flag = "autofarm.farmleaves", Tooltip = "Walk to flowers with a leaf on them" })
    farmSettings:AddSwitch({ Text = "Farm Marks", Flag = "autofarm.farmmarks" })
    farmSettings:AddSwitch({ Text = "Farm Fuzz Bombs", Flag = "autofarm.farmfuzzbombs" })
    farmSettings:AddSwitch({ Text = "Farm Fireflies", Flag = "autofarm.farmfireflies" })
    farmSettings:AddSwitch({ Text = "Farm Blooms", Flag = "autofarm.farmblooms" })
    farmSettings:AddSwitch({ Text = "Farm Petals", Flag = "autofarm.farmpetals" })
    farmSettings:AddSwitch({ Text = "Farm Triangulate", Flag = "autofarm.farmtriangulate" })
    farmSettings:AddHeading("Falling")
    farmSettings:AddSwitch({ Text = "Farm Coconuts", Flag = "autofarm.farmcoconuts", Tooltip = "Stand where a coconut is about to land" })
    farmSettings:AddSwitch({ Text = "Farm Combo Coconuts", Flag = "autofarm.farmcombococonuts" })
    farmSettings:AddSlider({ Text = "Combo Amount", Flag = "autofarm.comboamount", Min = 0, Max = 50, Tooltip = "Only combo coconuts at this combo or higher (0 = any)" })
    farmSettings:AddSwitch({ Text = "Farm Showers", Flag = "autofarm.farmshowers" })
    farmSettings:AddSwitch({ Text = "Farm Meteor Showers", Flag = "autofarm.farmmeteorshowers" })
    farmSettings:AddHeading("Precise")
    if Paused.Precise then
        farmSettings:AddCrossed("Switch", "Farm Precise", Paused.Precise)
    else
        farmSettings:AddSwitch({ Text = "Farm Precise", Flag = "autofarm.farmprecise", Tooltip = "Touch every Precise target (one boost each)" })
    end
    farmSettings:AddSwitch({ Text = "Farm Precise Mark", Flag = "autofarm.farmprecisemark" })
    if Paused.Precise then
        farmSettings:AddCrossed("Switch", "Finish Precise Groups", Paused.Precise)
    else
        farmSettings:AddSwitch({
            Text = "Finish Precise Groups",
            Flag = "autofarm.precisegroup",
            Tooltip = "A Precise token makes three targets. Once the farmer goes for one, it finishes the other two before it goes for a target of another token (it gives up on a group after 5 s). Off: always the nearest target",
        })
    end
    if Paused.Precise then
        farmSettings:AddCrossed("Switch", "Pace Precise Targets", Paused.Precise)
    else
        farmSettings:AddSwitch({ Text = "Pace Precise Targets", Flag = "autofarm.precisepace", Tooltip = "Before running to a Precise target, wait so that distance divided by time stays within the game's own walk speed, however fast you run (the walk speed override can stay at 70; the Precise Speed Limit is a separate cap on the running speed). Reaching targets faster than the server expects is suspected of getting accounts kicked" })
    end
    farmSettings:AddSlider({
        Text = "Precise Refresh",
        Flag = "autofarm.preciserefresh",
        Min = 0,
        Max = 60,
        Step = 1,
        Suffix = "s",
        Tooltip = "Precise marks are only touched when the Precision buff is missing, below x10, or has this many seconds left or fewer (it lasts 60). At 60 they are always touched; at 0 only when the buff has run out.",
    })
    farmSettings:AddHeading("Sprinklers")
    farmSettings:AddDropdown({ Text = "Sprinkler Position", Flag = "autofarm.sprinklerpos", Options = { "Top", "Center", "Bottom" }, Tooltip = "Where a single sprinkler goes; sets of 2-4 are placed around the middle" })
    local sprinklerLabel = farmSettings:AddLabel({ Text = "Sprinkler: ...", Sub = true })
    tab:Loop("farming.sprinkler", 2, function()
        sprinklerLabel:Set("Sprinkler: " .. (Sprinklers.equipped() or "none equipped") .. " (detected)")
    end)
    farmSettings:AddButton({
        Text = "Place Sprinklers Again",
        Tooltip = "Sprinklers are placed again when Autofarm next reaches the field",
        Callback = function()
            Sprinklers.reset()
            window:Notify("Sprinklers", "Sprinklers will be placed when Autofarm reaches the field")
        end,
    })

    -- Atlas convert.* keys
    local convert = tab:AddSection("Convert Settings", false, true)
    convert:AddSwitch({ Text = "Convert Honey", Flag = "convert.convertHoney", Tooltip = "Convert pollen to honey when the bag is full. Off: only the hive balloon is converted (if that is on)" })
    convert:AddSlider({ Text = "Convert At", Flag = "convert.convertHoneyAt", Min = 5, Max = 100, Step = 5, Suffix = "%" })
    convert:AddSwitch({ Text = "Wait Before Converting", Flag = "convert.waitBeforeConverting", Tooltip = "When the bag is full, keep farming for Time To Wait seconds before going to convert" })
    convert:AddSlider({ Text = "Time To Wait", Flag = "convert.timeToWait", Min = 0, Max = 60, Suffix = "s" })
    convert:AddSwitch({ Text = "Reset When Converting", Flag = "convert.resetWhenConverting", Tooltip = "When the bag is full and you are away from the hive, respawn to get there at once, then go back to the field" })
    convert:AddHeading("Hive balloon")
    convert:AddSwitch({ Text = "Convert Hive Balloon", Flag = "convert.convertHiveBalloon" })
    convert:AddTextbox({ Text = "Convert Balloon At", Flag = "convert.convertHiveBalloonAt", Numeric = true, Min = 0 })
    convert:AddSwitch({ Text = "Always Convert Balloon", Flag = "convert.alwaysConvertBalloon", Tooltip = "Empty the hive balloon on every trip to the hive, whatever it holds (needs Convert Hive Balloon)" })
    convert:AddSwitch({ Text = "Convert At 6x Bubble Bloat", Flag = "convert.convert6xBubbleBloat", Tooltip = "Empty the hive balloon while Bubble Bloat is at x6, when the hive converts six times faster (needs Convert Hive Balloon)" })
    convert:AddHeading("Converting in the field")
    convert:AddSwitch({ Text = "Instant Converter", Flag = "convert.instantToggle" })
    convert:AddDropdown({ Text = "Converter", Flag = "convert.instantType", Options = Data.InstantConverters })
    convert:AddSwitch({ Text = "Convert In Field", Flag = "convert.convertField", Tooltip = "Use the instant converter from where you stand in the field. Off: walk to the converter first (needs Instant Converter)" })
    convert:AddSwitch({ Text = "Use Coconuts", Flag = "convert.coconut", Tooltip = "At Coconut At, use a Coconut item and catch the falling coconut: it turns pollen into honey tokens" })
    convert:AddSlider({ Text = "Coconut At", Flag = "convert.coconutAt", Min = 5, Max = 100, Step = 5, Suffix = "%" })
    if Paused.Precise then
        convert:AddCrossed("Switch", "Stand In Precise", Paused.Precise)
    else
        convert:AddSwitch({
            Text = "Stand In Precise",
            Flag = "convert.standInPrecise",
            Tooltip = "Once the bag reaches Precise At, stand on a purple Precise target until the bee shoots it, so the shot hits you",
        })
    end
    if Paused.Precise then
        convert:AddCrossed("Slider", "Precise At", Paused.Precise)
    else
        convert:AddSlider({ Text = "Precise At", Flag = "convert.standInPreciseAt", Min = 0, Max = 100, Step = 5, Suffix = "%" })
    end
    convert:AddHeading("Mask")
    convert:AddSwitch({ Text = "Auto Honey Mask", Flag = "convert.autoHoneyMask", Tooltip = "Wear the Honey Mask while converting" })
    convert:AddDropdown({ Text = "Default Mask", Flag = "convert.defaultMask", Options = Data.Masks })
    convert:AddButton({
        Text = "Convert Now",
        Callback = function()
            local ok, err = Convert.convertNow()
            window:Notify("Convert", ok and "Converting" or ("Failed: " .. tostring(err)))
        end,
    })

    -- Atlas autofarm.auto*star keys
    local stars = tab:AddSection("Star Settings", false, true)
    stars:AddSwitch({ Text = "Auto Guiding Star", Flag = "autofarm.autoguidingstar", Tooltip = "Farm the field a Guiding Star hangs over, yours or another player's" })
    stars:AddSwitch({ Text = "Auto Gummy Star", Flag = "autofarm.autogummystar", Tooltip = "Drops Gumdrops while farming to call the Gummy Star (up to 75 for one star), then stays in the field while it runs. Needs the ability on a worn Star Amulet" })
    stars:AddSwitch({ Text = "Auto Pop Star", Flag = "autofarm.autopopstar", Tooltip = "While the Pop Star runs: no trip to the hive, and bubbles are popped to make it grow" })
    stars:AddSwitch({ Text = "Auto Scorching Star", Flag = "autofarm.autoscorchingstar", Tooltip = "While the Scorching Star runs: no trip to the hive, and the farmer goes to the flames to make it grow. It empties the bag when it ends" })

    -- Atlas misc.custompatterns. ToT Hub's own patterns are JSON point lists.
    local patterns = tab:AddSection("Custom Patterns", false, true)
    patterns:AddButton({
        Text = "Load Natro Patterns",
        Tooltip = "Reads the .ahk pattern files in the executor's workspace folder " .. NatroPatterns.FOLDER .. " and adds them to the Pattern list",
        Callback = function()
            local loaded, problems = NatroPatterns.loadFolder()
            if #loaded == 0 and #problems == 0 then
                window:Notify("Natro Patterns", "Put .ahk files into workspace/" .. NatroPatterns.FOLDER .. " first")
                return
            end
            for _, problem in ipairs(problems) do
                Logger.warn("Natro pattern " .. problem)
            end
            window:Notify("Natro Patterns", ("Loaded %d%s"):format(#loaded, #problems > 0 and (", %d could not be read (see Console)"):format(#problems) or ": " .. table.concat(loaded, ", ")))
        end,
    })
    patterns:AddLabel({ Text = 'Custom patterns (JSON): {"name":"Zigzag","points":[[-1,-1],[1,0],[-1,1]]} (x, z from -1 to 1)', Sub = true })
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
        Kind = "danger",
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
    local face = tab:AddSection("Face Settings", false, true)
    face:AddDropdown({ Text = "Face Method", Flag = "face.method", Options = Face.Methods, Tooltip = "Shift Lock turns the camera; BodyGyro turns the character" })
    face:AddSwitch({ Text = "Shift Lock", Flag = "face.shiftlock", Tooltip = "Shift lock on when Autofarm reaches the field" })
    face:AddDropdown({ Text = "Shift Lock Direction", Flag = "face.sldirection", Options = Face.Directions })
    face:AddSwitch({ Text = "Face Center", Flag = "face.center", Tooltip = "Face the field centre when there is nothing else to face" })
    face:AddSwitch({ Text = "Face Balloons", Flag = "face.balloons" })
    face:AddSwitch({ Text = "Face Gifted Balloons", Flag = "face.gballoons" })
    face:AddSwitch({ Text = "Face Bubbles", Flag = "face.bubbles" })
    face:AddSwitch({ Text = "Face Gifted Bubbles", Flag = "face.gbubbles" })
    face:AddSwitch({ Text = "Face Blooms", Flag = "face.blooms" })
    face:AddSwitch({ Text = "Face Fires", Flag = "face.fires" })
    face:AddSwitch({ Text = "Face Refresh", Flag = "face.refresh", Tooltip = "With Face Fires: face flames older than 3 s, and stop swinging near fresh ones" })

    -- Right column -----------------------------------------------------------
    -- [Atlas shot] open, in this order
    local sprouts = tab:AddSection("Sprout Settings", true, false)
    sprouts:AddSwitch({ Text = "Farm Sprouts", Flag = "sprouts.enabled", Tooltip = "Farm the field a sprout is in until it is gone" })
    sprouts:AddDropdown({ Text = "Allowed Fields", Flag = "sprouts.fields", Multi = true, Options = Fields.names, Tooltip = "Fields to farm sprouts in (none ticked = all)" })
    sprouts:AddDropdown({ Text = "Sprout Rarity", Flag = "sprouts.rarities", Multi = true, Options = Sprouts.Rarities, Tooltip = "Sprouts to farm (none ticked = all)" })
    sprouts:AddSwitch({ Text = "Auto Plant Sprouts", Flag = "sprouts.plant", Tooltip = "Use Magic Beans in the main field while Amount Left is above 0" })
    sprouts:AddSwitch({ Text = "Collect Tokens", Flag = "sprouts.collect", Tooltip = "Keep farming the field for 20 seconds after the sprout is gone" })
    sprouts:AddSwitch({ Text = "Plant During Day Only", Flag = "sprouts.plantday" })
    sprouts:AddSwitch({ Text = "Plant During Night Only", Flag = "sprouts.plantnight" })
    sprouts:AddTextbox({
        Text = "Amount To Plant",
        Wide = true,
        Placeholder = "Amount...",
        Compute = {
            Flags = { "sprouts.amount" },
            Get = function()
                local amount = tonumber(Config.get("sprouts.amount")) or 0
                return amount > 0 and tostring(amount) or ""
            end,
            Set = Sprouts.setAmount,
        },
    })
    local leftLabel = sprouts:AddLabel(Sprouts.leftText())
    local function showLeft()
        leftLabel:Set(Sprouts.leftText())
    end
    window.Maid:Give(Config.onChanged("sprouts.left", showLeft))
    window.Maid:Give(Config.onChanged("sprouts.amount", showLeft))
    local sproutStatus = sprouts:AddLabel({ Text = "Status: " .. Sprouts.status(), Sub = true })
    tab:Loop("farming.sprouts", 1, function()
        sproutStatus:Set("Status: " .. Sprouts.status())
    end)

    local puffs = tab:AddSection("Puffshrooms", true, true)
    puffs:AddSwitch({ Text = "Farm Puffshrooms", Flag = "puffshrooms.enabled", Tooltip = "Find puffshrooms and farm them down" })
    puffs:AddModal({ Text = "Rarities", Flag = "puffshrooms.rarities", Options = Data.PuffshroomRarities })
    puffs:AddSlider({ Text = "Min Level", Flag = "puffshrooms.minlevel", Min = 1, Max = 50 })
    puffs:AddSlider({ Text = "Max Level", Flag = "puffshrooms.maxlevel", Min = 1, Max = 50 })
    puffs:AddSwitch({ Text = "Highest Level First", Flag = "puffshrooms.highlvlpriority" })
    puffs:AddDropdown({ Text = "Priority Field", Flag = "puffshrooms.priorityfield", Options = Fields.namesWithNone })
    puffs:AddModal({ Text = "Ignore Fields", Flag = "puffshrooms.blacklist", Options = Data.Fields })
    puffs:AddSlider({ Text = "Give Up After", Flag = "puffshrooms.maxtime", Min = 1, Max = 20, Suffix = "m" })

    -- Atlas misc.follow / misc.followfieldblacklist (Features/Misc/FollowPlayer.lua)
    local follow = tab:AddSection("Follow Player", true, true)
    follow:AddSwitch({
        Text = "Follow Player",
        Flag = "follow.enabled",
        Tooltip = "Walks or tweens after the chosen player (Config > Movement decides which)",
    })
    follow:AddDropdown({ Text = "Player", Flag = "follow.player", Options = FollowPlayer.playerNames })
    follow:AddModal({ Text = "Field Blacklist", Flag = "follow.blacklist", Options = Fields.names })
    follow:AddSlider({ Text = "Keep Distance", Flag = "follow.distance", Min = 3, Max = 40, Suffix = " studs" })
    local followStatus = follow:AddLabel({ Text = FollowPlayer.status(), Sub = true })
    tab:Loop("ui.follow", 1, function()
        followStatus:Set(FollowPlayer.status())
    end)

    -- Atlas "Farm Badges"
    local badges = tab:AddSection("Badges", true, true)
    badges:AddSwitch({
        Text = "Farm Badges",
        Flag = "autofarm.farmbadges",
        Tooltip = "Collects finished badges and always farms the field whose next badge is closest to done. Auto Progression does it by itself, without giving up your route",
    })
    local badgeStatus = badges:AddLabel({ Text = Badges.status(), Sub = true })
    tab:Loop("ui.badges", 2, function()
        badgeStatus:Set(Badges.status())
    end)

    return tab
end
