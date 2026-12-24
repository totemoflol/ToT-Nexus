--[[
    Tabs/Progression.lua
    Auto Progression (Features/Progression/) in two views.

    Overview   Auto Progression  the switch, Hive Colour and Goal: the route writes itself; View Progress
                                 lists what is done, what comes now and what comes next
               Always On         badges and event bees: no steps, nothing to set
               Your Route        the steps in plain words; press one to open it
               Next Goal         what is being collected, and Farm Missing Materials
               Bees              the hive being built and the Royal Jelly it may use
               More Options, Save And Share (closed)
    A step     Back / Earlier / Later / Delete and only the controls that fit this step; a hive step shows
               its hive on the right, the same grid as in the Hive tab
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Util = require("Core/Util")
local Data = require("Game/Data")
local Hive = require("Game/Hive")
local HiveComps = require("Game/HiveComps")
local HivePlan = require("Game/HivePlan")
local RoutePresets = require("Game/RoutePresets")
local BeePicker = require("UI/BeePicker")
local Checklist = require("UI/Checklist")
local HiveGrid = require("UI/HiveGrid")
local OrderList = require("UI/OrderList")
local Widgets = require("UI/Widgets")
local HiveBuilder = require("Features/Hive/HiveBuilder")
local HivePlans = require("Features/Hive/HivePlans")
local Badges = require("Features/Farming/Badges")
local AutoProgression = require("Features/Progression/AutoProgression")
local Route = require("Features/Progression/Route")
local Timeline = require("Features/Progression/Timeline")

local ROUTE, STEP, PRESET = "progression.route", "progression.openstep", "progression.preset"
local ALL_JELLY = 100000 -- what the Royal Jelly Budget box goes up to
local MATERIALS = 7 -- lines under Next Goal
local GROUPS = { "tools", "accessories", "sprinklers", "planters", "gliders" }
local NOT_SOLD = { ["Rage Guard"] = true, ["Bubble Guard"] = true, ["Fire Guard"] = true } -- no price in the game
local ITEM_NOTES = {
    owned = { "owned", "Good" },
    skipped = { "skipped", "Caution" },
    better = { "have better", "Hint" },
}
local HIVE_COLORS = { -- Any stays grey
    Blue = Color3.fromRGB(52, 104, 196),
    Red = Color3.fromRGB(186, 54, 54),
    White = Color3.fromRGB(226, 226, 230),
}
local HINTS = {
    Hive = "The bees to build. Start from a ready-made hive, then tap a cell on the right to change it",
    Field = "Autofarm works in the ticked field that needs the most bees you have",
    Bees = "Buys hive slots and hatches eggs until the hive has this many bees",
    Codes = "Separate the codes with commas. Each is redeemed once",
    Present = "Kept for Beesmas. ToT Hub does not open presents",
}

local function itemOptions()
    local list = {}
    for _, group in ipairs(GROUPS) do
        for _, item in ipairs(Data.ProgressionItems[group]) do
            if not NOT_SOLD[item] then
                table.insert(list, item)
            end
        end
    end
    return list
end

-- A picker gives a set; the list it edits has an order: what stays keeps its place, new ones go last.
local function mergeSet(list, set, options, toItem)
    local result, seen = {}, {}
    for _, item in ipairs(list) do
        local name = Data.itemLabel(item)
        if set[name] or not table.find(options, name) then
            table.insert(result, item)
            seen[name] = true
        end
    end
    for _, name in ipairs(options) do
        if set[name] and not seen[name] then
            table.insert(result, toItem and toItem(name) or name)
        end
    end
    return result
end

local function toSet(list)
    local set = {}
    for _, item in ipairs(list) do
        set[Data.itemLabel(tostring(item))] = true
    end
    return set
end

return function(window)
    local tab = window:AddTab({ Name = "Progression", Split = true })
    local refresh -- defined below

    local function notify(message, seconds)
        window:Notify("Auto Progression", message, seconds)
    end

    -- The step that is open: step, index, route; nil in the overview.
    local function opened()
        local route = AutoProgression.route()
        local index = tonumber(Config.get(STEP)) or 0
        return route[index], index, route
    end
    local function open(index)
        Config.setLocal(STEP, index)
        for _, column in ipairs({ tab.Left, tab.Right }) do
            column.CanvasPosition = Vector2.zero
        end
    end
    local function edit(change)
        local _, index = opened()
        AutoProgression.editRoute(function(route)
            if not route[index] then
                return false
            end
            return change(route[index], route)
        end)
    end
    -- A value of the open step when it is of `kind` (else `empty`); it follows the route and the choice.
    local function bound(kind, empty, get, set)
        return {
            Flags = { ROUTE, STEP },
            Get = function()
                local step = opened()
                if step and (kind == nil or step.Type == kind) then
                    return get(step)
                end
                return empty
            end,
            Set = function(value)
                edit(function(step)
                    if kind and step.Type ~= kind then
                        return false
                    end
                    return set(step, value)
                end)
            end,
        }
    end

    -- Overview, left ---------------------------------------------------------
    local main = tab:AddSection("Auto Progression")
    main:AddSwitch({
        Text = "Auto Progression",
        Flag = "progression.enabled",
        Tooltip = "Follows Your Route by itself: buys the items, grows and builds the hive, picks fields, redeems codes",
    })
    local status = main:AddLabel({ Text = AutoProgression.status(), Sub = true })
    local meter = Widgets.meter(main, "Items")
    local checklist = nil -- View Progress while it is open
    local function showProgress()
        if checklist then
            local view = Timeline.build()
            checklist:Set(view.Rows, ("%d done, %d to go"):format(view.Done, view.Left),
                Config.get("progression.enabled") and AutoProgression.doing() or "Auto Progression is off. This is what it would do")
        end
    end
    main:AddButton({
        Text = "View Progress",
        Tooltip = "What it has bought, what it is working on and what comes next",
        Callback = function()
            checklist = Checklist.open(window, "Progress", function()
                checklist = nil
            end)
            showProgress()
        end,
    })

    -- loads the route of a colour and goal, or one the player saved
    local function load(name)
        local note = AutoProgression.loadPreset(name)
        if note then
            notify(note .. ". Undo brings your old route back", 5)
        end
    end
    local function shownColor()
        return (RoutePresets.parse(Config.get(PRESET)))
    end
    main:AddChoice({
        Text = "Hive Colour",
        Options = RoutePresets.COLORS,
        Fills = HIVE_COLORS,
        Tooltip = "Writes the whole route for this colour: its fields, gear and hives. Any = gear of every colour, and no hive is built",
        Compute = {
            Flags = { PRESET },
            Get = shownColor,
            Set = function(color)
                load(RoutePresets.nameOf(color, RoutePresets.goals(color)[1]))
            end,
        },
    })
    local goalBox = main:AddDropdown({
        Text = "Goal",
        Wide = true,
        Options = function()
            return RoutePresets.goals(shownColor())
        end,
        Tooltip = "How far the route goes",
        Compute = {
            Flags = { PRESET },
            Get = function()
                local _, goal = RoutePresets.parse(Config.get(PRESET))
                return goal
            end,
            Set = function(goal)
                load(RoutePresets.nameOf(shownColor(), goal))
            end,
        },
    })
    local jellyBox = main:AddChoice({
        Text = "Royal Jelly For Bees",
        Options = { "None", "500", "2000", "All" },
        Tooltip = "How much Royal Jelly may be used to roll the bees of your route's hives, counted from now. None = it only hatches eggs. Crafting needs Royal Jelly too. An exact number goes under Bees",
        Compute = {
            Flags = { "hive.rjbudget" },
            Get = function()
                local budget = tonumber(Config.get("hive.rjbudget")) or 0
                return budget <= 0 and "None" or budget >= ALL_JELLY and "All" or tostring(budget)
            end,
            Set = function(choice)
                Config.set("hive.rjbudget", choice == "All" and ALL_JELLY or tonumber(choice) or 0)
                HiveBuilder.resetUsed()
            end,
        },
    })
    local jellyNote = main:AddLabel({ Text = "Your hive is not rolled yet: choose how much Royal Jelly it may use", Sub = true })
    local savedBox = main:AddDropdown({
        Text = "My Routes",
        Wide = true,
        Options = AutoProgression.savedNames,
        Tooltip = "The routes you saved under Save And Share",
        Compute = {
            Flags = { PRESET },
            Get = function()
                return shownColor() == nil and tostring(Config.get(PRESET)) or "Choose"
            end,
            Set = load,
        },
    })

    -- not steps: they run by themselves whenever Auto Progression is on
    local always = tab:AddSection("Always On")
    local alwaysLines = Widgets.lines(always, 2)
    local badgeNote = always:AddLabel({ Text = "Badges are collected and farmed along the way", Sub = true })

    local routeCard = tab:AddSection("Your Route")
    local routeNote = routeCard:AddLabel({ Text = "Tap a step to change it", Sub = true })
    local list = OrderList.new(routeCard, { Rows = 14, Select = open })
    local kinds = {}
    for index, entry in ipairs(Route.KINDS) do
        kinds[index] = entry.Name
    end
    routeCard:AddDropdown({
        Text = "Add A Step",
        Action = true,
        Wide = true,
        Options = kinds,
        Tooltip = "Opens the new step so you can fill it in. It goes to the end; move it with Earlier",
        Callback = function(name)
            for _, entry in ipairs(Route.KINDS) do
                if entry.Name == name then
                    AutoProgression.editRoute(function(route)
                        table.insert(route, Route.newStep(entry.Type, Hive.beeCount()))
                    end)
                    open(#AutoProgression.route())
                end
            end
        end,
    })
    local routeButtons = routeCard:AddRow()
    routeButtons:AddButton({
        Text = "Undo",
        Callback = function()
            if not AutoProgression.undoEdit() then
                notify("Nothing to undo", 2)
            end
        end,
    })
    routeButtons:AddButton({
        Text = "Start Empty",
        Tooltip = "A new route with just a bee goal, to build your own from",
        Callback = function()
            AutoProgression.newRoute()
            notify("Empty route. Use Add A Step, then save it under Save And Share", 5)
        end,
    })

    -- Overview, right --------------------------------------------------------
    local goalCard = tab:AddSection("Next Goal", true)
    local goal = Widgets.headline(goalCard)
    local lines = Widgets.lines(goalCard, MATERIALS)
    goalCard:AddSwitch({
        Text = "Farm Missing Materials",
        Flag = "progression.grind",
        Tooltip = "Farms the fields that drop what this goal needs and claims the dispensers that give it. Quests go first. If it only needs honey, your route's field is farmed",
    })

    local bees = tab:AddSection("Bees", true)
    local hiveStatus = bees:AddLabel({ Text = "-", Sub = true })
    bees:AddSwitch({
        Text = "Build The Hive",
        Flag = "progression.buildhive",
        Tooltip = "Works towards the hive steps of your route. A plan you are building in the Hive tab goes first",
    })
    bees:AddTextbox({
        Text = "Royal Jelly Budget",
        Flag = "hive.rjbudget",
        Numeric = true,
        Min = 0,
        Max = 100000,
        Tooltip = "How many Royal Jelly may be used on bees in total. 0 = none, it only hatches eggs. Crafting needs Royal Jelly too, so leave some",
    })
    bees:AddDropdown({
        Text = "Never Replace",
        Flag = "hive.protect",
        Options = HivePlan.PROTECT_OPTIONS,
        Wide = true,
        Tooltip = "Bees of this rarity or higher stay, and gifted ones always do. With Epic, a wrong Epic stays for good: choose Legendary to keep rolling over it",
    })
    bees:AddSwitch({ Text = "Buy Royal Jelly", Flag = "hive.buyrj", Tooltip = "Buys Royal Jelly for honey when you run out, within the budget" })
    bees:AddSwitch({ Text = "No Basic Bees", Flag = "progression.nobasic", Tooltip = "A Royal Jelly on every plain Basic Bee, bought when the honey is there (250k each). Not part of the budget. Gifted Basic Bees are left alone" })

    local more = tab:AddSection("More Options", true, true)
    more:AddTextbox({ Text = "Keep Honey", Flag = "progression.keephoney", Numeric = true, Min = 0, Placeholder = "0", Tooltip = "Auto Progression never spends below this much honey" })
    more:AddSwitch({ Text = "Equip After Buying", Flag = "progression.equip", Tooltip = "Put on a bought collector or accessory when it beats what you wear in that slot" })
    more:AddSwitch({ Text = "Skip Worse Gear", Flag = "progression.skipworse", Tooltip = "Does not buy gear that is no better than what you wear" })
    more:AddSwitch({
        Text = "Cheapest First",
        Flag = "progression.cheapest",
        Tooltip = "Works through your route from cheap to expensive, whatever the order in it, and gets the materials of cheap items before it saves up for a much dearer one. What it can pay within about 2 hours still goes first. Off: the order of your route, and items that only need honey come first",
    })
    more:AddSwitch({ Text = "Roll Gifted Basic Bee", Flag = "progression.giftedbasic", Tooltip = "Starts at 20B honey and stops at 10B, both higher when Keep Honey is above 10B. A try costs about 10M and it takes hundreds. Alternates Basic eggs and Royal Jelly on one low bee until a Gifted Basic Bee comes out" })
    more:AddSlider({ Text = "Gifted Basic From Bees", Flag = "progression.giftedbasicbees", Min = 10, Max = 50, Step = 1 })
    more:AddSlider({ Text = "Check Every", Flag = "progression.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
    more:AddSwitch({ Text = "Show Blender Messages", Flag = "progression.blendermessages", Tooltip = "A message on screen when the Blender takes, finishes or refuses an order" })
    more:AddButton({
        Text = "Try Skipped Items Again",
        Tooltip = "Forgets which items and codes were given up or used",
        Callback = function()
            AutoProgression.resetProgress()
            notify("Everything is tried again", 3)
        end,
    })

    local share = tab:AddSection("Save And Share", true, true)
    local nameBox
    nameBox = share:AddTextbox({
        Text = "Save As",
        Wide = true,
        Placeholder = "Name, then Enter",
        Tooltip = "Saves your route under My Routes. The same name again replaces it",
        Callback = function(text)
            if Util.trim(text or "") == "" then
                return
            end
            local ok, message = AutoProgression.savePreset(text)
            notify(message, 3)
            if ok then
                nameBox:Set("")
            end
        end,
    })
    local shareBox
    shareBox = share:AddTextbox({
        Wide = true,
        Placeholder = "Paste a route here, then Enter",
        Tooltip = "Uses a route a friend copied for you",
        Callback = function(text)
            if type(text) ~= "string" or text == "" then
                return
            end
            local _, message = AutoProgression.importRoute(text)
            notify(message)
            shareBox:Set("")
        end,
    })
    share:AddButton({
        Text = "Copy My Route",
        Tooltip = "Copies the route as text for a friend",
        Callback = function()
            local json = AutoProgression.exportRoute()
            if Env.setclipboard and json then
                Env.setclipboard(json)
                notify("Route copied")
            else
                notify("Clipboard is not available in this executor")
            end
        end,
    })
    local deleteButton = share:AddButton({
        Text = "Delete Saved Route",
        Kind = "danger",
        Confirm = "Press again",
        Tooltip = "Deletes the one chosen under My Routes",
        Callback = function()
            local name = Config.get(PRESET)
            if AutoProgression.deletePreset(name) then
                notify("Deleted " .. name, 3)
            end
        end,
    })

    -- One step, left ---------------------------------------------------------
    local card = tab:AddSection("Step")
    local navigation = card:AddRow()
    navigation:AddButton({
        Text = "Back",
        Kind = "primary",
        Callback = function()
            open(0)
        end,
    })
    local function move(by)
        local _, from, route = opened()
        local to = from + by
        if route[to] then
            AutoProgression.editRoute(function(copy)
                table.insert(copy, to, table.remove(copy, from))
            end)
            open(to)
        end
    end
    navigation:AddButton({
        Text = "Earlier",
        Callback = function()
            move(-1)
        end,
    })
    navigation:AddButton({
        Text = "Later",
        Callback = function()
            move(1)
        end,
    })
    navigation:AddButton({
        Text = "Delete",
        Kind = "danger",
        Callback = function()
            local _, index, route = opened()
            if #route < 2 then
                notify("A route needs at least one step", 3)
                return
            end
            AutoProgression.editRoute(function(copy)
                table.remove(copy, index)
            end)
            open(0)
        end,
    })
    local title = card:AddLabel({ Text = "Step" })
    local hint = card:AddLabel({ Text = "-", Sub = true })

    local shownFor = {} -- { frame, kind }: every kind has its controls, only the open step's are shown
    local function only(kind, control)
        table.insert(shownFor, { control.Frame, kind })
        return control
    end

    -- items
    local options = itemOptions()
    only("Purchase", card:AddModal({
        Text = "Choose Items",
        Options = options,
        Compute = bound("Purchase", {}, function(step)
            return toSet(Route.dataList(step.Data))
        end, function(step, set)
            step.Data = mergeSet(Route.dataList(step.Data), set, options, function(name)
                return Data.planterId(name) or name
            end)
        end),
    }))
    local chosenItem = 1
    local items = only("Purchase", OrderList.new(card, {
        Rows = 6,
        Select = function(index)
            chosenItem = index
            refresh()
        end,
        Move = function(from, to)
            chosenItem = to
            edit(function(step)
                step.Data = table.clone(Route.dataList(step.Data))
                table.insert(step.Data, to, table.remove(step.Data, from))
            end)
        end,
        Remove = function(index)
            edit(function(step)
                step.Data = table.clone(Route.dataList(step.Data))
                table.remove(step.Data, index)
            end)
        end,
    }))
    only("Purchase", { Frame = items.Buttons })
    only("Purchase", card:AddSwitch({
        Text = "Craft What Is Missing",
        Tooltip = "Makes missing materials at the Blender when you have the ingredients. It uses Royal Jelly too (10 for each extract)",
        Compute = bound("Purchase", false, function(step)
            return step.Craft == true
        end, function(step, on)
            step.Craft = on
        end),
    }))
    only("Purchase", card:AddSwitch({
        Text = "Wait Until All Are Bought",
        Tooltip = "Off: when the items left here only lack materials, the next steps go on meanwhile",
        Compute = bound("Purchase", false, function(step)
            return step.Continue ~= true
        end, function(step, on)
            step.Continue = not on or nil
        end),
    }))

    -- hive: its cells are on the right
    local function stageCells(step)
        if type(step.Cells) == "table" then
            return step.Cells
        end
        local comp = HiveComps.get(step.Data)
        return comp and HivePlan.layout(comp.bees, Hive.owned() and Hive.cells() or {}) or {}
    end
    only("Hive", card:AddDropdown({
        Text = "Hive",
        Wide = true,
        Options = function() -- the player's own first
            local names = HivePlans.names()
            return table.move(HiveComps.names(), 1, #HiveComps.names(), #names + 1, names)
        end,
        Tooltip = "Fills the hive: one you saved in the Hive tab, or a ready-made one. Then tap single cells to change them",
        Compute = bound("Hive", "", function(step)
            return tostring(step.Data)
        end, function(step, name)
            step.Data, step.Cells = name, HivePlans.cells(name)
        end),
    }))
    only("Hive", card:AddButton({
        Text = "Use My Hive Tab Plan",
        Callback = function()
            local plan = Config.get("hive.plancells") or {}
            if next(plan) == nil then
                notify("The Hive tab has no plan yet", 3)
                return
            end
            edit(function(step)
                step.Data, step.Cells = "My Hive", table.clone(plan)
            end)
        end,
    }))
    -- fields, bees, codes
    local fields = {}
    for field in pairs(Data.FieldInfo) do
        table.insert(fields, field)
    end
    table.sort(fields, function(a, b)
        local first, second = Data.FieldInfo[a].bees, Data.FieldInfo[b].bees
        if first ~= second then
            return first < second
        end
        return a < b
    end)
    only("Field", card:AddModal({
        Text = "Choose Fields",
        Options = fields,
        Compute = bound("Field", {}, function(step)
            return toSet(Route.dataList(step.Data))
        end, function(step, set)
            step.Data = mergeSet({}, set, fields)
        end),
    }))
    only("Bees", card:AddSlider({
        Text = "Bees",
        Min = 1,
        Max = 50,
        Step = 1,
        Compute = bound("Bees", 50, function(step)
            return tonumber(step.Data) or 50
        end, function(step, value)
            step.Data = value
        end),
    }))
    only("Codes", card:AddTextbox({
        Text = "Codes",
        Wide = true,
        Placeholder = "Code1, Code2",
        Compute = bound("Codes", "", function(step)
            return table.concat(Route.dataList(step.Data), ", ")
        end, function(step, text)
            step.Data = {}
            for code in string.gmatch(tostring(text), "[^,%s]+") do
                table.insert(step.Data, code)
            end
        end),
    }))
    for _, kind in ipairs({ "Hive", "Purchase" }) do
        only(kind, card:AddSlider({
            Text = kind == "Hive" and "Build It From This Many Bees" or "Start At This Many Bees",
            Min = 0,
            Max = 50,
            Step = 1,
            Compute = bound(kind, 0, function(step)
                return tonumber(step.Bees) or 0
            end, function(step, value)
                step.Bees = value > 0 and value or nil
            end),
        }))
    end

    -- One step, right: the hive of a hive step
    local hive = tab:AddSection("Hive Of This Step", true)
    hive:AddLabel({ Text = "Tap a cell to choose its bee. Green: you have it. Red: missing", Sub = true })
    local grid = HiveGrid.new(hive, {
        OnSelect = function(x, y)
            local step = opened()
            if not step or step.Type ~= "Hive" then
                return
            end
            local key = HivePlan.key(x, y)
            BeePicker.open(window, {
                Title = "Cell " .. key,
                Note = Route.label(step),
                Selected = stageCells(step)[key],
                Pick = function(beeType)
                    edit(function(copy)
                        copy.Cells = table.clone(stageCells(copy))
                        copy.Cells[key] = beeType
                    end)
                end,
            })
        end,
    })

    -- refresh ------------------------------------------------------------------------------------
    local function show(section, shown)
        section:SetShown(section.Frame, shown)
    end
    -- `live`: also what is read from the game (only from the loop, never while the tabs are built)
    local function draw(live)
        local step, index, route = opened()
        for _, section in ipairs({ main, always, routeCard }) do
            show(section, step == nil)
        end
        show(card, step ~= nil)
        local isHive = step ~= nil and step.Type == "Hive"
        show(hive, isHive)
        for _, section in ipairs({ goalCard, bees, more, share }) do
            show(section, not isHive)
        end

        if not step then
            local running = AutoProgression.currentStep()
            local rows = {}
            for position, entry in ipairs(route) do
                local note, done
                if live then
                    note, done = AutoProgression.stepState(entry)
                end
                rows[position] = {
                    Text = Route.label(entry),
                    Note = done and "done" or note,
                    Color = done and "Good" or position == running and "Accent" or nil,
                }
            end
            list:Set(rows, nil)
            local color = shownColor()
            main:SetShown(goalBox.Frame, color ~= nil and #RoutePresets.goals(color) > 1)
            local hives = false
            for _, entry in ipairs(route) do
                hives = hives or entry.Type == "Hive"
            end
            main:SetShown(jellyBox.Frame, hives)
            main:SetShown(jellyNote.Frame, hives and (tonumber(Config.get("hive.rjbudget")) or 0) <= 0)
            main:SetShown(savedBox.Frame, #AutoProgression.savedNames() > 0)
            share:SetShown(deleteButton.Frame, table.find(AutoProgression.savedNames(), Config.get(PRESET)) ~= nil)
            routeNote:Set(string.find(AutoProgression.presetLabel(), "(changed)", 1, true) and "Changed by you. Save it under Save And Share"
                or "Tap a step to change it")
            return
        end

        title:Set(("Step %d of %d: %s"):format(index, #route, Route.kindName(step.Type)))
        hint:Set(HINTS[step.Type] or step.Type == "Purchase" and (Config.get("progression.cheapest") ~= false
            and "Bought cheapest first. Tick more under Choose Items" or "Bought from top to bottom. Tick more under Choose Items") or "")
        for _, entry in ipairs(shownFor) do
            card:SetShown(entry[1], entry[2] == step.Type)
        end
        if step.Type == "Purchase" then
            local rows = {}
            for position, item in ipairs(Route.dataList(step.Data)) do
                local note = live and ITEM_NOTES[AutoProgression.itemState(item)] or {}
                rows[position] = { Text = Data.itemLabel(item), Note = note[1], Color = note[2] }
            end
            chosenItem = math.clamp(chosenItem, 1, math.max(#rows, 1))
            items:Set(rows, chosenItem)
            for _, frame in ipairs({ items.Frame, items.Buttons }) do
                card:SetShown(frame, #rows > 0)
            end
        elseif isHive then
            local cells = live and Hive.owned() and Hive.cells() or {}
            local plan = stageCells(step)
            grid:Update(cells, HivePlan.evaluate(cells, HivePlan.MODE_PATTERN, plan, HivePlan.counts(plan)).status, plan, {})
        end
    end

    local function hiveText()
        local stage = AutoProgression.hiveStage()
        if Config.get("hive.autobuild") == true then
            return "Building the plan of the Hive tab first"
        elseif stage then
            return ("%s: %s"):format(tostring(stage.Data), HiveBuilder.status())
        end
        for _, step in ipairs(AutoProgression.route()) do
            if step.Type == "Hive" then
                return Config.get("progression.enabled") and Config.get("progression.buildhive")
                        and ("The first hive starts at %d bees"):format(tonumber(step.Bees) or 0)
                    or "Not building"
            end
        end
        return "Your route has no hive. Pick a Hive Colour, or Add A Step > Hive To Build"
    end

    refresh = function()
        draw(true)
    end
    local function loop()
        refresh()
        status:Set(Config.get("progression.enabled") and AutoProgression.status() or "Pick a colour and a goal, then switch it on")
        local done, total = AutoProgression.itemProgress()
        meter:Set(total > 0 and done / total or 0, ("%d of %d"):format(done, total))
        hiveStatus:Set(hiveText())
        local badges, count, doing = Badges.progress()
        local events, nextBee = AutoProgression.eventStatus()
        alwaysLines:Set({ { badges or "Badges", count or "-" }, { "Event bees", events } })
        badgeNote:Set((doing or "Badges are collected and farmed along the way") .. (nextBee and "\nNext event bee: " .. nextBee or ""))
        local target = AutoProgression.goal() -- the one View Progress shows in white
        local step = target and AutoProgression.route()[target.step]
        goal:Set(target and (target.item and Data.itemLabel(target.item) or step and Route.label(step)) or "Nothing left to buy", target and "Accent" or "Good", "")
        local cost = target and AutoProgression.goalCost(target)
        local shown = {}
        if cost and cost.honey > 0 then
            shown[1] = { "Honey", ("%s / %s"):format(Util.formatNumber(cost.have), Util.formatNumber(cost.honey)) }
        end
        for _, row in ipairs(cost and cost.rows or {}) do
            if #shown < MATERIALS then
                shown[#shown + 1] = {
                    ("%s - %s"):format(row.material:gsub("(%l)(%u)", "%1 %2"), row.where),
                    ("%s / %s"):format(Util.formatNumber(row.have), Util.formatNumber(row.need)),
                    row.field and "Good" or nil,
                }
            end
        end
        lines:Set(shown)
        showProgress()
    end

    draw(false)
    for _, flag in ipairs({ ROUTE, STEP, PRESET, "progression.saved", "hive.rjbudget" }) do
        window.Maid:Give(Config.onChanged(flag, function()
            refresh()
        end))
    end
    tab:Loop("ui.progression", 3, loop)

    return tab
end
