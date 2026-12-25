--[[
    Tabs/Progression.lua
    Auto Progression (Features/Progression/).

    left   Auto Progression  the switch, Hive Colour and Goal: the route writes itself. View Progress lists
                             what is done, what comes now and what comes next
           More              Your Route: the steps in plain words and the routes the player saved. A press on a
                             step opens it: each kind of step has a mini window of its own with only what fits
                             it; a hive step shows its hive, the same grid as in the Hive tab
                             Bees: the hive being built and the Royal Jelly it may use
                             Options
    right  Next Goal         what is being collected, farming and buying for it
           Always On         badges and event bees: no steps, nothing to set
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
local Panel = require("UI/Panel")
local Widgets = require("UI/Widgets")
local HiveBuilder = require("Features/Hive/HiveBuilder")
local HivePlans = require("Features/Hive/HivePlans")
local Badges = require("Features/Farming/Badges")
local AutoProgression = require("Features/Progression/AutoProgression")
local JellyShop = require("Features/Progression/JellyShop")
local TicketShop = require("Features/Progression/TicketShop")
local Route = require("Features/Progression/Route")
local Timeline = require("Features/Progression/Timeline")

local ROUTE, STEP, PRESET = "progression.route", "progression.openstep", "progression.preset"
local ALL_JELLY = 100000 -- "All": what the Royal Jelly Budget box goes up to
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
    Hive = "The bees to build. Start from a ready-made hive, then tap a cell on the right to change it. Green: you have it. Red: missing",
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

-- the fields, those that need few bees first
local function fieldOptions()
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
    return fields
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

-- the bees of a hive step, by cell
local function stageCells(step)
    if type(step.Cells) == "table" then
        return step.Cells
    end
    local comp = HiveComps.get(step.Data)
    return comp and HivePlan.layout(comp.bees, Hive.owned() and Hive.cells() or {}) or {}
end

-- The step that is open: step, index, route; nil when none is.
local function opened()
    local route = AutoProgression.route()
    local index = tonumber(Config.get(STEP)) or 0
    return route[index], index, route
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
            if step and step.Type == kind then
                return get(step)
            end
            return empty
        end,
        Set = function(value)
            edit(function(step)
                if step.Type ~= kind then
                    return false
                end
                return set(step, value)
            end)
        end,
    }
end

-- What is in the mini window of a step, by kind. Each adds its controls and may return
-- fn(step, live), which draws what is not bound to the route; `live`: the game may be asked.
local BUILD = {}

function BUILD.Purchase(page)
    local options = itemOptions()
    local hint = page:AddLabel({ Text = "-", Sub = true })
    page:AddModal({
        Text = "Choose Items",
        Options = options,
        Compute = bound("Purchase", {}, function(step)
            return toSet(Route.dataList(step.Data))
        end, function(step, set)
            step.Data = mergeSet(Route.dataList(step.Data), set, options, function(name)
                return Data.planterId(name) or name
            end)
        end),
    })
    local chosen, draw = 1, nil
    local items = OrderList.new(page, {
        Rows = 6,
        Select = function(index)
            chosen = index
            local step = opened()
            if step then
                draw(step, true)
            end
        end,
        Move = function(from, to)
            chosen = to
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
    })
    page:AddSwitch({
        Text = "Craft What Is Missing",
        Tooltip = "Makes missing materials at the Blender when you have the ingredients. It uses Royal Jelly too (10 for each extract)",
        Compute = bound("Purchase", false, function(step)
            return step.Craft == true
        end, function(step, on)
            step.Craft = on
        end),
    })
    page:AddSwitch({
        Text = "Wait Until All Are Bought",
        Tooltip = "Off: when the items left here only lack materials, the next steps go on meanwhile",
        Compute = bound("Purchase", false, function(step)
            return step.Continue ~= true
        end, function(step, on)
            step.Continue = not on or nil
        end),
    })
    draw = function(step, live)
        hint:Set(Config.get("progression.cheapest") ~= false and "Bought cheapest first. Tick more under Choose Items"
            or "Bought from top to bottom. Tick more under Choose Items")
        local rows = {}
        for position, item in ipairs(Route.dataList(step.Data)) do
            local note = live and ITEM_NOTES[AutoProgression.itemState(item)] or {}
            rows[position] = { Text = Data.itemLabel(item), Note = note[1], Color = note[2] }
        end
        chosen = math.clamp(chosen, 1, math.max(#rows, 1))
        items:Set(rows, chosen)
        for _, frame in ipairs({ items.Frame, items.Buttons }) do
            page:SetShown(frame, #rows > 0)
        end
    end
    return draw
end

function BUILD.Hive(page, window)
    page:AddDropdown({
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
    })
    page:AddButton({
        Text = "Use My Hive Tab Plan",
        Callback = function()
            local plan = Config.get("hive.plancells") or {}
            if next(plan) == nil then
                window:Notify("Auto Progression", "The Hive tab has no plan yet", 3)
                return
            end
            edit(function(step)
                step.Data, step.Cells = "My Hive", table.clone(plan)
            end)
        end,
    })
    local grid = HiveGrid.new(page.Right, {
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
    return function(step, live)
        local cells = live and Hive.owned() and Hive.cells() or {}
        local plan = stageCells(step)
        grid:Update(cells, HivePlan.evaluate(cells, HivePlan.MODE_PATTERN, plan, HivePlan.counts(plan)).status, plan, {})
    end
end

function BUILD.Field(page)
    local fields = fieldOptions()
    page:AddModal({
        Text = "Choose Fields",
        Options = fields,
        Compute = bound("Field", {}, function(step)
            return toSet(Route.dataList(step.Data))
        end, function(step, set)
            step.Data = mergeSet({}, set, fields)
        end),
    })
end

function BUILD.Bees(page)
    page:AddSlider({
        Text = "Bees",
        Min = 1,
        Max = 50,
        Step = 1,
        Compute = bound("Bees", 50, function(step)
            return tonumber(step.Data) or 50
        end, function(step, value)
            step.Data = value
        end),
    })
end

function BUILD.Codes(page)
    page:AddTextbox({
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
    })
end

local FROM_BEES = { Hive = "Build It From This Many Bees", Purchase = "Start At This Many Bees" }

return function(window)
    local tab = window:AddTab({ Name = "Progression", Split = true })

    local function notify(message, seconds)
        window:Notify("Auto Progression", message, seconds)
    end

    -- loads the route of a colour and goal, or one the player saved
    local function load(name)
        local note = AutoProgression.loadPreset(name)
        if note then
            notify(note .. ". Undo (Your Route) brings your old route back", 5)
        end
    end
    local function shownColor()
        return (RoutePresets.parse(Config.get(PRESET)))
    end

    -- Left -------------------------------------------------------------------
    local main = tab:AddCard("Auto Progression")
    main:AddSwitch({
        Text = "Auto Progression",
        Flag = "progression.enabled",
        Tooltip = "Follows Your Route by itself: buys the items, grows and builds the hive, picks fields, redeems codes",
    })
    local status = main:AddLabel({ Text = AutoProgression.status(), Sub = true })
    local meter = Widgets.meter(main, "Items")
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
    main:Watch(PRESET, function()
        local color = shownColor()
        main:SetShown(goalBox.Frame, color ~= nil and #RoutePresets.goals(color) > 1)
    end)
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

    local more = tab:AddCard("More")

    -- One mini window for each kind of step, made when a step of that kind is first opened.
    local stepWindows = {}
    local function open(index)
        Config.setLocal(STEP, index)
        local step = opened()
        if not step then
            return
        end
        local kind = step.Type
        if not stepWindows[kind] then
            local panel
            panel = Panel.new(window, {
                Title = Route.kindName(kind),
                Note = HINTS[kind],
                From = more,
                Unlisted = true,
                Wide = kind == "Hive",
                Build = function(page)
                    local place = page:AddLabel({ Text = "-", Sub = true })
                    local draw = BUILD[kind] and BUILD[kind](page, window)
                    if FROM_BEES[kind] then
                        page:AddSlider({
                            Text = FROM_BEES[kind],
                            Min = 0,
                            Max = 50,
                            Step = 1,
                            Compute = bound(kind, 0, function(one)
                                return tonumber(one.Bees) or 0
                            end, function(one, value)
                                one.Bees = value > 0 and value or nil
                            end),
                        })
                    end
                    local function move(by)
                        local _, from, route = opened()
                        local to = from + by
                        if route[from] and route[to] then
                            AutoProgression.editRoute(function(copy)
                                table.insert(copy, to, table.remove(copy, from))
                            end)
                            Config.setLocal(STEP, to) -- the same step, one place on
                        end
                    end
                    local row = page:AddRow()
                    row:AddButton({
                        Text = "Earlier",
                        Callback = function()
                            move(-1)
                        end,
                    })
                    row:AddButton({
                        Text = "Later",
                        Callback = function()
                            move(1)
                        end,
                    })
                    row:AddButton({
                        Text = "Delete Step",
                        Kind = "danger",
                        Callback = function()
                            local _, from, route = opened()
                            if #route < 2 then
                                notify("A route needs at least one step", 3)
                                return
                            end
                            panel:Close()
                            AutoProgression.editRoute(function(copy)
                                table.remove(copy, from)
                            end)
                        end,
                    })
                    local function show(live)
                        local one, position, route = opened()
                        if one and one.Type == kind then
                            place:Set(("Step %d of %d"):format(position, #route))
                            if draw then
                                draw(one, live)
                            end
                        end
                    end
                    page:Watch({ ROUTE, STEP }, function()
                        show(true)
                    end)
                    page:Loop("ui.progression.step." .. kind, 3, function()
                        show(true)
                    end)
                    page:OnClose(function()
                        Config.setLocal(STEP, 0)
                    end)
                end,
            })
            stepWindows[kind] = panel
        end
        stepWindows[kind]:Open()
    end

    more:AddFeature({
        Text = "Your Route",
        Tooltip = "What Auto Progression works through. Tap a step to change it",
        Detail = function()
            if string.find(AutoProgression.presetLabel(), "(changed)", 1, true) then
                return "changed by you"
            end
            return #AutoProgression.route() .. " steps"
        end,
        Wide = true,
        Settings = function(page)
            if not page.Recording then
                local list = OrderList.new(page, { Rows = 9, Select = open })
                page:Loop("ui.progression.route", 3, function()
                    local running = AutoProgression.currentStep()
                    local rows = {}
                    for position, step in ipairs(AutoProgression.route()) do
                        local note, done = AutoProgression.stepState(step)
                        rows[position] = {
                            Text = Route.label(step),
                            Note = done and "done" or note,
                            Color = done and "Good" or position == running and "Accent" or nil,
                        }
                    end
                    list:Set(rows, nil)
                end)
                page:Watch({ ROUTE, PRESET }, function()
                    page.Panel:Refresh()
                end)
            end
            local kinds = {}
            for index, entry in ipairs(Route.KINDS) do
                kinds[index] = entry.Name
            end
            page:AddDropdown({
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
            local row = page:AddRow()
            row:AddButton({
                Text = "Undo",
                Callback = function()
                    if not AutoProgression.undoEdit() then
                        notify("Nothing to undo", 2)
                    end
                end,
            })
            row:AddButton({
                Text = "Start Empty",
                Tooltip = "A new route with just a bee goal, to build your own from",
                Callback = function()
                    AutoProgression.newRoute()
                    notify("Empty route. Use Add A Step, then save it under Save As", 5)
                end,
            })

            -- the player's own routes
            local own = page.Right
            own:AddHeading("My Routes")
            local savedBox = own:AddDropdown({
                Text = "My Routes",
                Wide = true,
                Options = AutoProgression.savedNames,
                Tooltip = "The routes you saved. Choosing one uses it",
                Compute = {
                    Flags = { PRESET },
                    Get = function()
                        return shownColor() == nil and tostring(Config.get(PRESET)) or "Choose"
                    end,
                    Set = load,
                },
            })
            local nameBox
            nameBox = own:AddTextbox({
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
            local deleteButton = own:AddButton({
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
            own:AddHeading("Share")
            own:AddButton({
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
            local shareBox
            shareBox = own:AddTextbox({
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
            page:Watch({ PRESET, "progression.saved" }, function()
                local names = AutoProgression.savedNames()
                own:SetShown(savedBox.Frame, #names > 0)
                own:SetShown(deleteButton.Frame, table.find(names, Config.get(PRESET)) ~= nil)
            end)
        end,
    })

    local function hiveSteps()
        for _, step in ipairs(AutoProgression.route()) do
            if step.Type == "Hive" then
                return step
            end
        end
        return nil
    end
    local function hiveText()
        local stage = AutoProgression.hiveStage()
        if Config.get("hive.autobuild") == true then
            return "Building the plan of the Hive tab first"
        elseif stage then
            return ("%s: %s"):format(tostring(stage.Data), HiveBuilder.status())
        end
        local first = hiveSteps()
        if first then
            return Config.get("progression.enabled") and Config.get("progression.buildhive")
                    and ("The first hive starts at %d bees"):format(tonumber(first.Bees) or 0)
                or "Not building"
        end
        return "Your route has no hive. Pick a Hive Colour, or add a Hive To Build in Your Route"
    end
    more:AddFeature({
        Text = "Build The Hive",
        Flag = "progression.buildhive",
        Tooltip = "Works towards the hive steps of your route. A plan you are building in the Hive tab goes first",
        Detail = function()
            local budget = tonumber(Config.get("hive.rjbudget")) or 0
            if not hiveSteps() then
                return "no hive in your route"
            elseif budget <= 0 then
                return "no jelly allowed yet", "Caution"
            end
            return budget >= ALL_JELLY and "all jelly" or ("%d jelly"):format(budget)
        end,
        Settings = function(page)
            local hiveStatus = page:AddLabel({ Text = "-", Sub = true })
            page:Loop("ui.progression.hive", 3, function()
                hiveStatus:Set(hiveText())
            end)
            page:AddChoice({
                Text = "Royal Jelly For Bees",
                Options = { "None", "500", "2000", "All" },
                Tooltip = "How much Royal Jelly may be used to roll the bees of your route's hives, counted from now. None = it only hatches eggs. Crafting needs Royal Jelly too. Another number: Hive > Auto Build",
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
            page:AddDropdown({
                Text = "Never Replace",
                Flag = "hive.protect",
                Options = HivePlan.PROTECT_OPTIONS,
                Wide = true,
                Tooltip = "Bees of this rarity or higher stay, and gifted ones always do. With Epic, a wrong Epic stays for good: choose Legendary to keep rolling over it",
            })
            page:AddSwitch({ Text = "Buy Royal Jelly For Bees", Flag = "hive.buyrj", Tooltip = "Buys Royal Jelly for honey when you run out, within the budget. One costs 250k at first and 10k more each time, up to 1M" })
            page:AddSwitch({ Text = "No Basic Bees", Flag = "progression.nobasic", Tooltip = "A Royal Jelly on every plain Basic Bee, bought when the honey is there. Not part of the budget. Gifted Basic Bees are left alone" })
            page:AddSwitch({ Text = "Roll Gifted Basic Bee", Flag = "progression.giftedbasic", Tooltip = "Starts at 20B honey and stops at 10B, both higher when Keep Honey is above 10B. A try costs about 10M and it takes hundreds. Alternates Basic eggs and Royal Jelly on one low bee until a Gifted Basic Bee comes out" })
            page:AddSlider({ Text = "Gifted Basic From Bees", Flag = "progression.giftedbasicbees", Min = 10, Max = 50, Step = 1 })
        end,
    })
    more:AddFeature({
        Text = "Options",
        Tooltip = "How Auto Progression buys",
        Detail = function()
            local keep = tonumber(Config.get("progression.keephoney")) or 0
            return keep > 0 and "keeps " .. Util.formatNumber(keep) or ""
        end,
        Settings = function(page)
            page:AddTextbox({ Text = "Keep Honey", Flag = "progression.keephoney", Numeric = true, Short = true, Min = 0, Placeholder = "0", Tooltip = "Auto Progression never spends below this much honey. 500m or 1.5b can be typed" })
            page:AddSwitch({
                Text = "Cheapest First",
                Flag = "progression.cheapest",
                Tooltip = "Works through your route from cheap to expensive, whatever the order in it, and gets the materials of cheap items before it saves up for a much dearer one. What it can pay within about 2 hours still goes first. Off: the order of your route, and items that only need honey come first",
            })
            page:AddSwitch({ Text = "Skip Worse Gear", Flag = "progression.skipworse", Tooltip = "Does not buy gear that is no better than what you wear" })
            page:AddSwitch({ Text = "Equip After Buying", Flag = "progression.equip", Tooltip = "Put on a bought collector or accessory when it beats what you wear in that slot" })
            page:AddSwitch({ Text = "Show Blender Messages", Flag = "progression.blendermessages", Tooltip = "A message on screen when the Blender takes, finishes or refuses an order" })
            page:AddSlider({ Text = "Check Every", Flag = "progression.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
            page:AddButton({
                Text = "Try Skipped Items Again",
                Tooltip = "Forgets which items and codes were given up or used",
                Callback = function()
                    AutoProgression.resetProgress()
                    notify("Everything is tried again", 3)
                end,
            })
        end,
    })

    -- Right ------------------------------------------------------------------
    local goalCard = tab:AddCard("Next Goal", true)
    local goal = Widgets.headline(goalCard)
    local lines = Widgets.lines(goalCard, MATERIALS)
    goalCard:AddSwitch({
        Text = "Farm Missing Materials",
        Flag = "progression.grind",
        Tooltip = "Farms the fields that drop what this goal needs and claims the dispensers that give it. Quests go first. If it only needs honey, your route's field is farmed",
    })
    goalCard:AddFeature({
        Text = "Buy Royal Jelly",
        Flag = "progression.buyjelly",
        Tooltip = "Buys the Royal Jelly the goal's crafting lacks, order by order, once everything else for it is there. The first one costs 250k honey and each one after that 10k more, up to 1M each. A Honeycomb Belt takes 1,250 of them: about 1.2B",
        Detail = JellyShop.share,
        Settings = function(page)
            page:AddTextbox({
                Text = "Spend At Most",
                Flag = "progression.jellylimit",
                Numeric = true,
                Short = true,
                Min = 0,
                Tooltip = "Honey each account may spend on it, counted from when you set this. 500m or 1.5b can be typed. Keep Honey (Options) is never touched",
            })
            local status = page:AddLabel({ Text = "-", Sub = true })
            page:Loop("ui.progression.jelly", 2, function()
                status:Set(("Spent %s\nLast: %s"):format(JellyShop.share(), JellyShop.status()))
            end)
            page:AddButton({
                Text = "Start Counting Again",
                Tooltip = "Sets what this account has spent back to 0",
                Callback = JellyShop.reset,
            })
        end,
    })

    goalCard:AddFeature({
        Text = "Buy With Tickets",
        Flag = "progression.buytickets",
        Tooltip = "Buys what an item still lacks and the game sells for tickets, right before the item: a Stinger is 10 tickets, a Magic Bean 20. Without it such items wait for a hunt or a quest. Event bees cost tickets too",
        Detail = TicketShop.share,
        Settings = function(page)
            page:AddTextbox({
                Text = "Tickets At Most",
                Flag = "progression.ticketlimit",
                Numeric = true,
                Short = true,
                Min = 0,
                Tooltip = "Tickets each account may spend on it, counted from when you set this",
            })
            local status = page:AddLabel({ Text = "-", Sub = true })
            page:Loop("ui.progression.tickets", 2, function()
                status:Set(("Spent %s\nLast: %s"):format(TicketShop.share(), TicketShop.status()))
            end)
            page:AddButton({
                Text = "Start Counting Again",
                Tooltip = "Sets what this account has spent back to 0",
                Callback = TicketShop.reset,
            })
        end,
    })

    -- not steps: they run by themselves whenever Auto Progression is on
    local always = tab:AddCard("Always On", true)
    local alwaysLines = Widgets.lines(always, 2)
    local badgeNote = always:AddLabel({ Text = "Badges are collected and farmed along the way", Sub = true })

    tab:Loop("ui.progression", 3, function()
        status:Set(Config.get("progression.enabled") and AutoProgression.status() or "Pick a colour and a goal, then switch it on")
        local done, total = AutoProgression.itemProgress()
        meter:Set(total > 0 and done / total or 0, ("%d of %d"):format(done, total))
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
    end)

    return tab
end
