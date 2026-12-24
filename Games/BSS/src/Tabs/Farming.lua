--[[
    Tabs/Farming.lua
    What Autofarm does, one row per feature; the details are in the mini windows (UI/Panel).
        left   Autofarm: the field, sprinkler, collector, standing still
               In The Field: tokens, what else it goes for, walking, looking, stars
        right  Converting
               More To Farm: sprouts, puffshrooms, badges, another player
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Paused = require("Configuration/Paused")
local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local TokenKinds = require("Game/TokenKinds")
local Badges = require("Features/Farming/Badges")
local Convert = require("Features/Farming/Convert")
local Face = require("Features/Farming/Face")
local FieldChoice = require("Features/Farming/FieldChoice")
local NatroPatterns = require("Features/Farming/NatroPatterns")
local Patterns = require("Features/Farming/Patterns")
local Sprinklers = require("Features/Farming/Sprinklers")
local Sprouts = require("Features/Farming/Sprouts")
local Stand = require("Features/Farming/Stand")
local FollowPlayer = require("Features/Misc/FollowPlayer")
local Branch = require("UI/Branch")
local Notes = require("Tabs/Notes")

local COCONUT = "Coconut Field"

local IN_FIELD = {
    { Text = "Bubbles", Flag = "autofarm.farmbubbles" },
    { Text = "Balloons", Flag = "autofarm.farmballoons2", Tooltip = "stands under your field balloons" },
    { Text = "Flames", Flag = "autofarm.farmflames" },
    { Text = "Clouds", Flag = "autofarm.farmclouds" },
    { Text = "Leaves", Flag = "autofarm.farmleaves", Tooltip = "walks to flowers with a leaf on them" },
    { Text = "Marks", Flag = "autofarm.farmmarks" },
    { Text = "Fuzz Bombs", Flag = "autofarm.farmfuzzbombs" },
    { Text = "Fireflies", Flag = "autofarm.farmfireflies" },
    { Text = "Blooms", Flag = "autofarm.farmblooms" },
    { Text = "Petals", Flag = "autofarm.farmpetals" },
    { Text = "Triangles", Flag = "autofarm.farmtriangulate" },
    { Text = "Precise Marks", Flag = "autofarm.farmprecisemark" },
}
local FALLING = {
    { Text = "Coconuts", Flag = "autofarm.farmcoconuts", Tooltip = "stands where a coconut is about to land" },
    { Text = "Combo Coconuts", Flag = "autofarm.farmcombococonuts" },
    { Text = "Star Showers", Flag = "autofarm.farmshowers" },
    { Text = "Meteor Showers", Flag = "autofarm.farmmeteorshowers" },
}
local PRECISE = Paused.Precise and {
    { Text = "Targets", Crossed = Paused.Precise },
    { Text = "Finish Groups", Crossed = Paused.Precise },
    { Text = "Pace", Crossed = Paused.Precise },
    { Text = "Purple Target", Crossed = Paused.Precise },
} or {
    { Text = "Targets", Flag = "autofarm.farmprecise", Tooltip = "touches every Precise target (one boost each)" },
    { Text = "Finish Groups", Flag = "autofarm.precisegroup", Tooltip = "finishes the three targets of one token before it goes for those of another; it gives up on a group after 5 s" },
    { Text = "Pace", Flag = "autofarm.precisepace", Tooltip = "waits before it runs to a target, so that it is not there sooner than your own walk speed allows" },
    { Text = "Purple Target", Flag = "convert.standInPrecise", Tooltip = "with a full enough bag, stands on a purple target until the bee shoots it, which empties the bag" },
}
local GO_FOR = table.clone(IN_FIELD)
for _, item in ipairs(FALLING) do
    table.insert(GO_FOR, item)
end
local STARS = {
    { Text = "Guiding Star", Flag = "autofarm.autoguidingstar", Tooltip = "farms the field one hangs over, yours or another player's" },
    { Text = "Gummy Star", Flag = "autofarm.autogummystar", Tooltip = "drops Gumdrops to call it (up to 75 for one star), then stays in the field while it runs. Needs the ability on a worn Star Amulet" },
    { Text = "Pop Star", Flag = "autofarm.autopopstar", Tooltip = "no trip to the hive while it runs, and bubbles are popped to make it grow" },
    { Text = "Scorching Star", Flag = "autofarm.autoscorchingstar", Tooltip = "no trip to the hive while it runs, and the farmer goes to the flames. It empties the bag when it ends" },
}
local LOOK_AT = {
    { Text = "Field Middle", Flag = "face.center", Tooltip = "when there is nothing else to look at" },
    { Text = "Balloons", Flag = "face.balloons" },
    { Text = "Gifted Balloons", Flag = "face.gballoons" },
    { Text = "Bubbles", Flag = "face.bubbles" },
    { Text = "Gifted Bubbles", Flag = "face.gbubbles" },
    { Text = "Blooms", Flag = "face.blooms" },
    { Text = "Flames", Flag = "face.fires" },
    { Text = "Old Flames Only", Flag = "face.refresh", Tooltip = "with Flames: only those older than 3 s, and no swinging near fresh ones" },
}

return function(window)
    local tab = window:AddTab({ Name = "Farming", Split = true })

    -- Left column ------------------------------------------------------------
    local farm = tab:AddCard("Autofarm")
    farm:AddSwitch({ Text = "Autofarm", Flag = "autofarm.enabled", Tooltip = "Farm the selected field and convert when full" })
    farm:AddDropdown({ Text = "Field", Flag = "autofarm.field1", Options = Fields.names })
    farm:AddDropdown({
        Text = "Field Choice",
        Flag = FieldChoice.Flag,
        Options = FieldChoice.Options,
        Wide = true,
        Tooltip = "The Field Above: farms the field you picked, or your route's while Auto Progression is on. Best For My Bees: checks your bees, their levels and colours, your collector and bonuses, tries the three best fields in turn for about half an hour and stays in the one that makes the most honey. It tries again after a day and when your hive has grown. Best Blue, Red or White: the same with the open fields of that colour",
    })
    local choiceNote = farm:AddLabel({ Text = FieldChoice.status(), Sub = true })
    farm:SetShown(choiceNote.Frame, FieldChoice.status() ~= "")
    tab:Loop("ui.fieldchoice", 1, function()
        choiceNote:Set(FieldChoice.status())
        farm:SetShown(choiceNote.Frame, FieldChoice.status() ~= "")
    end)

    local treeOk, treeError = pcall(function()
        -- a tree under Field, only there while the field is the Coconut Field (the crab spawns there)
        local coconut = Branch.group(farm)
        coconut:AddSwitch({
            Text = "Kill Coconut Crab",
            Flag = "combat.killcrab",
            Tooltip = "On: fight the Coconut Crab when it spawns (same switch as in Combat). Off: farm the Fallback Field while it is up",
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
        farm:Watch("autofarm.field1", function()
            farm:SetShown(coconut.Frame, Config.get("autofarm.field1") == COCONUT)
        end)
    end)
    if not treeOk then
        Logger.warn("Coconut Field options could not be built: " .. tostring(treeError))
    end
    farm:AddSwitch({ Text = "Auto Dig", Flag = "autofarm.autodig", Tooltip = "Swing your collector (scythe, rake ...) the whole time this is on" })
    farm:AddFeature({
        Text = "Auto Sprinkler",
        Flag = "autofarm.autosprinkler",
        Tooltip = "Places the sprinkler you have equipped when Autofarm reaches the field",
        Detail = function()
            return Sprinklers.equipped() or "none equipped"
        end,
        Settings = function(page)
            page:AddDropdown({ Text = "Sprinkler Spot", Flag = "autofarm.sprinklerpos", Options = { "Top", "Center", "Bottom" }, Tooltip = "Where a single sprinkler goes; sets of 2-4 are placed around the middle" })
            page:AddButton({
                Text = "Place Sprinklers Again",
                Tooltip = "Sprinklers are placed again when Autofarm next reaches the field",
                Callback = function()
                    Sprinklers.reset()
                    window:Notify("Sprinklers", "Sprinklers will be placed when Autofarm reaches the field")
                end,
            })
        end,
    })
    farm:AddFeature({
        Text = "Stand Still",
        Flag = "autofarm.stand",
        Tooltip = "Autofarm stands on one spot and faces one way instead of walking the pattern, for collectors that hit in front (Tide Popper, Dark Scythe). Keep Auto Dig on",
        Settings = function(page)
            page:AddDropdown({
                Text = "Facing",
                Flag = "autofarm.standfacing",
                Options = Stand.Facings,
                Tooltip = "Auto: the way you faced when you saved the spot, else along the field. Look Direction targets (balloons, bubbles, blooms, flames) still come first",
            })
            page:AddDropdown({
                Text = "Tokens",
                Flag = "autofarm.standtokens",
                Options = Stand.TokenModes,
                Tooltip = "Get Nearby: fetch tokens within Token Range of the spot, then come back. Get All: every token in the field, then come back. Ignore: never leave the spot",
            })
            page:AddSlider({ Text = "Token Range", Flag = "autofarm.standradius", Min = 4, Max = 40, Step = 1, Suffix = " studs", Tooltip = "Get Nearby: how far from the spot a token may be" })
            local row = page:AddRow()
            row:AddButton({
                Text = "Save Spot Here",
                Tooltip = "Remembers where you stand and which way you face, for this field and the collector you hold. Switch Stand Still off, walk there, face that way (shift lock helps), press this",
                Callback = function()
                    local ok, detail = Stand.save()
                    window:Notify("Stand Still", ok and ("Spot saved: " .. detail) or detail)
                end,
            })
            row:AddButton({
                Text = "Forget Spot",
                Callback = function()
                    local ok, detail = Stand.forget()
                    window:Notify("Stand Still", ok and ("Spot forgotten: " .. detail) or detail)
                end,
            })
            local spot = page:AddLabel({ Text = "Spot: ...", Sub = true })
            page:Loop("farming.standspot", 2, function()
                spot:Set(Stand.describe())
            end)
        end,
    })

    local field = tab:AddCard("In The Field")
    field:AddFeature({
        Text = "Collect Tokens",
        Flag = "autofarm.farmtokens",
        Tooltip = "Walks to the tokens lying in the field",
        Detail = Notes.names("autofarm.prioritytokens"),
        Settings = function(page)
            page:AddSwitch({
                Text = "Skip Honey Tokens",
                Flag = "autofarm.ignorehoneytokens",
                Tooltip = "Leaves the plain honey tokens alone so only the power tokens are picked up",
            })
            page:AddModal({
                Text = "Pick Up First",
                Flag = "autofarm.prioritytokens",
                Options = TokenKinds.options(),
                Tooltip = "Tokens picked up before all others (after falling coconuts), nearest first. Choose abilities, fruit, treats or other items",
            })
            page:AddSwitch({ Text = "Duped Tokens", Flag = "autofarm.farmdupedtokens", Tooltip = "Stand on the tokens a Digital Bee duplicates until they are charged. Needs a Digital Bee" })
        end,
    })
    field:AddFeature({
        Text = "Field Targets",
        Tooltip = "What the farmer goes to besides tokens",
        Detail = Notes.on(GO_FOR),
        Wide = true,
        Settings = function(page)
            page:AddChips({ Text = "In The Field", Items = IN_FIELD })
            page:AddChips({ Text = "Falling From The Sky", Columns = 2, Items = FALLING })
            local right = page.Right
            right:AddSlider({ Text = "Lowest Combo", Flag = "autofarm.comboamount", Min = 0, Max = 50, Zero = "Any", Tooltip = "Only combo coconuts at this combo or higher" })
            right:AddChips({ Text = "Precise Bee", Columns = 2, Items = PRECISE })
            if not Paused.Precise then
                right:AddSlider({ Text = "Purple Target From", Flag = "convert.standInPreciseAt", Min = 0, Max = 100, Step = 5, Suffix = "%", Tooltip = "How full the bag must be for Purple Target" })
            end
            right:AddSlider({
                Text = "Precise Refresh",
                Flag = "autofarm.preciserefresh",
                Min = 0,
                Max = 60,
                Step = 1,
                Suffix = "s",
                Tooltip = "Precise marks are only touched when the Precision buff is missing, below x10, or has this many seconds left or fewer (it lasts 60). At 60 they are always touched; at 0 only when the buff has run out",
            })
        end,
    })
    field:AddFeature({
        Text = "Walking",
        Tooltip = "How the farmer moves through the field",
        Detail = Notes.value("autofarm.pattern"),
        Settings = function(page)
            page:AddDropdown({ Text = "Pattern", Flag = "autofarm.pattern", Options = Patterns.allNames })
            page:AddDropdown({
                Text = "Start Corner",
                Flag = "autofarm.patternstart",
                Options = { "Top Left", "Top Right", "Bottom Left", "Bottom Right", "Closest" },
                Tooltip = "Corner of the field where the pattern begins; Closest starts at the corner nearest to you",
            })
            page:AddSlider({ Text = "Pattern Size", Flag = "autofarm.patternsize", Min = 10, Max = 100, Step = 5, Suffix = "%" })
            page:AddDropdown({ Text = "Move In Field", Flag = "autofarm.movement", Options = { "Walk", "Tween" } })
            page:AddFeature({
                Text = "My Patterns",
                Tooltip = 'Adds patterns to the list: Natro files, or JSON like {"name":"Zigzag","points":[[-1,-1],[1,0],[-1,1]]} (x and z from -1 to 1)',
                Settings = function(inner)
                    inner:AddButton({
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
                            window:Notify("Natro Patterns", ("Loaded %d%s"):format(#loaded, #problems > 0 and (", %d could not be read (see the console)"):format(#problems) or ": " .. table.concat(loaded, ", ")))
                        end,
                    })
                    local input = inner:AddTextbox({ Placeholder = "Pattern JSON...", Wide = true })
                    local row = inner:AddRow()
                    row:AddButton({
                        Text = "Import",
                        Callback = function()
                            local ok, result = Patterns.import(input:Get())
                            window:Notify("Patterns", ok and ("Imported " .. result) or result)
                        end,
                    })
                    row:AddButton({
                        Text = "Export",
                        Callback = function()
                            local name = Config.get("autofarm.pattern")
                            local json = Patterns.export(name)
                            if Env.setclipboard and json then
                                Env.setclipboard(json)
                                window:Notify("Patterns", "Copied " .. name .. " to clipboard")
                            else
                                input:Set(json or "")
                                window:Notify("Patterns", "Clipboard unavailable; JSON placed in the box")
                            end
                        end,
                    })
                    row:AddButton({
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
                end,
            })
        end,
    })
    field:AddFeature({
        Text = "Look Direction",
        Tooltip = "Where the character looks while it farms, for collectors that hit in front",
        Detail = Notes.on(LOOK_AT),
        Settings = function(page)
            page:AddChips({ Text = "Look At", Columns = 2, Items = LOOK_AT })
            page:AddDropdown({ Text = "Turn With", Flag = "face.method", Options = Face.Methods, Tooltip = "Shift Lock turns the camera; BodyGyro turns the character" })
            page:AddSwitch({ Text = "Shift Lock", Flag = "face.shiftlock", Tooltip = "Shift lock on when Autofarm reaches the field" })
            page:AddDropdown({ Text = "Shift Lock Direction", Flag = "face.sldirection", Options = Face.Directions })
        end,
    })
    field:AddFeature({
        Text = "Stars",
        Tooltip = "Makes the most of the stars of a Star Amulet",
        Detail = Notes.on(STARS),
        Settings = function(page)
            page:AddChips({ Columns = 2, Items = STARS, Text = "Use" })
        end,
    })

    -- Right column -----------------------------------------------------------
    local convert = tab:AddCard("Converting", true)
    convert:AddFeature({
        Text = "Make Honey",
        Flag = "convert.convertHoney",
        Tooltip = "Convert pollen to honey when the bag is full. Off: only the hive balloon is converted (if that is on)",
        Detail = Notes.value("convert.convertHoneyAt", function(value)
            return "at " .. value .. "%"
        end),
        Settings = function(page)
            page:AddSlider({ Text = "When The Bag Is At", Flag = "convert.convertHoneyAt", Min = 5, Max = 100, Step = 5, Suffix = "%" })
            page:AddSwitch({ Text = "Stay A Bit Longer", Flag = "convert.waitBeforeConverting", Tooltip = "When the bag is full, keep farming for the time in Stay For before going to convert" })
            page:AddSlider({ Text = "Stay For", Flag = "convert.timeToWait", Min = 0, Max = 60, Suffix = "s" })
            page:AddSwitch({ Text = "Respawn To Get Home", Flag = "convert.resetWhenConverting", Tooltip = "When the bag is full and you are away from the hive, respawn to get there at once, then go back to the field" })
            page:AddButton({
                Text = "Convert Now",
                Callback = function()
                    local ok, err = Convert.convertNow()
                    window:Notify("Convert", ok and "Converting" or ("Failed: " .. tostring(err)))
                end,
            })
        end,
    })
    convert:AddFeature({
        Text = "Empty Hive Balloon",
        Flag = "convert.convertHiveBalloon",
        Tooltip = "Stays at the hive until the balloon there is empty as well",
        Settings = function(page)
            page:AddTextbox({ Text = "Empty Balloon From", Flag = "convert.convertHiveBalloonAt", Numeric = true, Min = 0, Tooltip = "Only when it holds at least this much pollen" })
            page:AddSwitch({ Text = "Empty Balloon Every Trip", Flag = "convert.alwaysConvertBalloon", Tooltip = "On every trip to the hive, whatever it holds" })
            page:AddSwitch({ Text = "Empty Balloon At 6x Bloat", Flag = "convert.convert6xBubbleBloat", Tooltip = "While Bubble Bloat is at x6, when the hive converts six times faster" })
        end,
    })
    convert:AddFeature({
        Text = "Instant Converter",
        Flag = "convert.instantToggle",
        Tooltip = "Empties a full bag at once instead of waiting at the hive. When the converter is not ready, it goes to the hive as usual",
        Detail = Notes.value("convert.instantType"),
        Settings = function(page)
            page:AddDropdown({ Text = "Converter", Flag = "convert.instantType", Options = Data.InstantConverters, Wide = true, Tooltip = "Micro-Converter: the item, works anywhere. The others stand on the map: 1 ticket each time, 15 minutes between uses for each" })
            page:AddTextbox({ Text = "Keep Tickets", Flag = "convert.keeptickets", Numeric = true, Min = 0, Tooltip = "The converters on the map leave you this many tickets" })
        end,
    })
    convert:AddFeature({
        Text = "Use Coconuts",
        Flag = "convert.coconut",
        Tooltip = "Uses a Coconut item and catches the falling coconut: it turns pollen into honey tokens",
        Detail = Notes.value("convert.coconutAt", function(value)
            return "from " .. value .. "%"
        end),
        Settings = function(page)
            page:AddSlider({ Text = "Coconut From", Flag = "convert.coconutAt", Min = 5, Max = 100, Step = 5, Suffix = "%", Tooltip = "How full the bag must be" })
        end,
    })
    convert:AddFeature({
        Text = "Wear Honey Mask",
        Flag = "convert.autoHoneyMask",
        Tooltip = "Wear the Honey Mask while converting",
        Settings = function(page)
            page:AddDropdown({ Text = "Usual Mask", Flag = "convert.defaultMask", Options = Data.Masks, Tooltip = "Put back on after converting, and after fights" })
        end,
    })

    local more = tab:AddCard("More To Farm", true)
    more:AddFeature({
        Text = "Sprouts",
        Flag = "sprouts.enabled",
        Tooltip = "Farm the field a sprout is in until it is gone",
        Detail = function()
            local text = Sprouts.status()
            return text ~= "Off" and text or ""
        end,
        Settings = function(page)
            page:AddDropdown({ Text = "Sprout Fields", Flag = "sprouts.fields", Multi = true, Options = Fields.names, Tooltip = "Fields to farm sprouts in (none ticked = all)" })
            page:AddDropdown({ Text = "Sprout Rarity", Flag = "sprouts.rarities", Multi = true, Options = Sprouts.Rarities, Tooltip = "Sprouts to farm (none ticked = all)" })
            page:AddSwitch({ Text = "Collect Tokens", Flag = "sprouts.collect", Tooltip = "Keep farming the field for 20 seconds after the sprout is gone" })
            page:AddHeading("Planting")
            page:AddSwitch({ Text = "Plant Sprouts", Flag = "sprouts.plant", Tooltip = "Use Magic Beans in the main field while Amount Left is above 0" })
            page:AddTextbox({
                Text = "How Many To Plant",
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
            local left = page:AddLabel(Sprouts.leftText())
            page:Watch({ "sprouts.left", "sprouts.amount" }, function()
                left:Set(Sprouts.leftText())
            end)
            page:AddSwitch({ Text = "Plant Only By Day", Flag = "sprouts.plantday" })
            page:AddSwitch({ Text = "Plant Only At Night", Flag = "sprouts.plantnight" })
        end,
    })
    more:AddFeature({
        Text = "Puffshrooms",
        Flag = "puffshrooms.enabled",
        Tooltip = "Find puffshrooms and farm them down",
        Settings = function(page)
            page:AddModal({ Text = "Rarities", Flag = "puffshrooms.rarities", Options = Data.PuffshroomRarities })
            page:AddSlider({ Text = "Min Level", Flag = "puffshrooms.minlevel", Min = 1, Max = 50 })
            page:AddSlider({ Text = "Max Level", Flag = "puffshrooms.maxlevel", Min = 1, Max = 50 })
            page:AddSwitch({ Text = "Highest Level First", Flag = "puffshrooms.highlvlpriority" })
            page:AddDropdown({ Text = "Priority Field", Flag = "puffshrooms.priorityfield", Options = Fields.namesWithNone })
            page:AddModal({ Text = "Ignore Fields", Flag = "puffshrooms.blacklist", Options = Data.Fields })
            page:AddSlider({ Text = "Give Up After", Flag = "puffshrooms.maxtime", Min = 1, Max = 20, Suffix = "m" })
        end,
    })
    more:AddFeature({
        Text = "Badges",
        Flag = "autofarm.farmbadges",
        Tooltip = "Collects finished badges and always farms for the next one. The badge you finish soonest comes first, by how fast each field really goes for you, and a field is left out while its boss is up. Auto Progression does it by itself, without giving up your route",
        Settings = function(page)
            local status = page:AddLabel(Badges.status())
            local order = page:AddLabel({ Text = Badges.order(), Sub = true })
            page:Loop("ui.badges", 2, function()
                status:Set(Badges.status())
                order:Set(Badges.order())
            end)
        end,
    })
    more:AddFeature({
        Text = "Follow Player",
        Flag = "follow.enabled",
        Tooltip = "Walks or flies after the chosen player (Settings > Travel By decides which)",
        Detail = Notes.value("follow.player"),
        Settings = function(page)
            page:AddDropdown({ Text = "Player", Flag = "follow.player", Options = FollowPlayer.playerNames })
            page:AddModal({ Text = "Not In These Fields", Flag = "follow.blacklist", Options = Fields.names })
            page:AddSlider({ Text = "Keep Distance", Flag = "follow.distance", Min = 3, Max = 40, Suffix = " studs" })
            local status = page:AddLabel({ Text = FollowPlayer.status(), Sub = true })
            page:Loop("ui.follow", 1, function()
                status:Set(FollowPlayer.status())
            end)
        end,
    })

    return tab
end
