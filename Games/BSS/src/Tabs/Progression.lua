--[[
    Tabs/Progression.lua
    Auto Progression (Features/Progression/): choose a route, change it, and see how far it is.

    Auto Progression  the switch, the preset (Blue, Red, Balanced or the player's own) and its options
    Route             the steps in order; press one to edit it in the card below
    Edit Step         the controls that fit the chosen step
    Hive Stages       the hive the route builds from a bee count on: the same grid as the Hive tab,
                      one per stage. The builder, budget and protection are the Hive tab's own.
    Materials         what the next item still needs, and Farm Missing Materials (Grind.lua)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Util = require("Core/Util")
local Data = require("Game/Data")
local Hive = require("Game/Hive")
local HiveComps = require("Game/HiveComps")
local HivePlan = require("Game/HivePlan")
local BeePicker = require("UI/BeePicker")
local HiveGrid = require("UI/HiveGrid")
local OrderList = require("UI/OrderList")
local Widgets = require("UI/Widgets")
local HiveBuilder = require("Features/Hive/HiveBuilder")
local AutoProgression = require("Features/Progression/AutoProgression")
local Grind = require("Features/Progression/Grind")
local Route = require("Features/Progression/Route")

local ROUTE, STEP = "progression.route", "progression.editstep"
local EVENT_BEES = { "Bear", "Cobalt", "Crimson", "Digital", "Festive", "Gummy", "Photon", "Puppy", "Tabby", "Vicious", "Windy" }
local GROUPS = { "tools", "accessories", "sprinklers", "planters", "gliders" }
local NOT_SOLD = { ["Rage Guard"] = true, ["Bubble Guard"] = true, ["Fire Guard"] = true } -- no price in the game
local ITEM_NOTES = {
    owned = { "owned", "Good" },
    skipped = { "skipped", "Caution" },
    better = { "have better", "Hint" },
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

    -- the step being edited: route, step, index
    local function editing()
        local route = AutoProgression.route()
        local index = math.clamp(tonumber(Config.get(STEP)) or 1, 1, #route)
        return route, route[index], index
    end
    local function choose(index)
        Config.setLocal(STEP, index)
    end
    -- changes the step being edited, or the one at `at`
    local function edit(change, at)
        local _, _, index = editing()
        AutoProgression.editRoute(function(route)
            return change(route[at or index], route)
        end)
    end
    -- a value of the edited step that follows the route and the choice
    local function bound(get, set)
        return {
            Flags = { ROUTE, STEP },
            Get = function()
                local _, step = editing()
                return get(step)
            end,
            Set = function(value)
                edit(function(step)
                    return set(step, value)
                end)
            end,
        }
    end

    -- Left column ------------------------------------------------------------
    local main = tab:AddSection("Auto Progression")
    main:AddSwitch({
        Text = "Auto Progression",
        Flag = "progression.enabled",
        Tooltip = "Works through the route below: buys items, hatches and rolls bees, picks fields, redeems codes",
    })
    local status = main:AddLabel({ Text = AutoProgression.status(), Sub = true })
    main:AddDropdown({
        Text = "Preset",
        Wide = true,
        Options = AutoProgression.presetNames,
        Tooltip = "Blue goes for the Tide Popper, Red for the Dark Scythe, each with its own fields, gear and hive. Balanced fits any hive. Blue and Red also switch Farm Missing Materials on. Loading one replaces the route (Undo brings it back)",
        Compute = {
            Flags = { "progression.preset", ROUTE },
            Get = AutoProgression.presetLabel,
            Set = function(name)
                local note = AutoProgression.loadPreset(name)
                if note then
                    choose(1)
                    notify(("Loaded %s. %s"):format(name, note), 5)
                end
            end,
        },
    })
    main:AddSwitch({ Text = "Equip After Buying", Flag = "progression.equip", Tooltip = "Put on a bought collector or accessory when it beats what you wear in that slot" })
    main:AddTextbox({ Text = "Keep Honey", Flag = "progression.keephoney", Numeric = true, Min = 0, Placeholder = "0", Tooltip = "Auto Progression never spends below this much honey" })

    -- Route
    local routeCard = tab:AddSection("Route")
    local list = OrderList.new(routeCard, {
        Rows = 9,
        Select = choose,
        Move = function(from, to)
            AutoProgression.editRoute(function(route)
                table.insert(route, to, table.remove(route, from))
            end)
            choose(to)
        end,
        Remove = function(index)
            local removed = AutoProgression.editRoute(function(route)
                if #route < 2 then
                    return false
                end
                table.remove(route, index)
            end)
            if not removed then
                notify("A route needs at least one step", 3)
            end
        end,
    })
    local kinds = {}
    for index, entry in ipairs(Route.KINDS) do
        kinds[index] = entry.Name
    end
    routeCard:AddDropdown({
        Text = "Add Step",
        Action = true,
        Wide = true,
        Options = kinds,
        Tooltip = "Adds a step under the chosen one. Hive stages, bee goals and fields run alongside the rest; items are bought in order",
        Callback = function(name)
            local _, _, index = editing()
            for _, entry in ipairs(Route.KINDS) do
                if entry.Name == name then
                    AutoProgression.editRoute(function(route)
                        table.insert(route, index + 1, Route.newStep(entry.Type, Hive.beeCount()))
                    end)
                end
            end
            choose(index + 1)
            list:Show(index + 1)
        end,
    })
    routeCard:AddButton({
        Text = "Undo",
        Tooltip = "Takes back the last change to the route (up to 20, until you close the script)",
        Callback = function()
            if not AutoProgression.undoEdit() then
                notify("Nothing to undo", 2)
            end
        end,
    })

    -- Edit Step: every kind has its controls here, only those of the chosen step are shown
    local card = tab:AddSection("Edit Step")
    local title = card:AddLabel({ Text = "Step 1" })
    local shownFor = {} -- { frame, kind -> true }
    local function only(kindsOf, ...)
        for _, frame in ipairs({ ... }) do
            table.insert(shownFor, { frame, kindsOf })
        end
    end
    local BUY, FIELD, BEES = { Purchase = true }, { Field = true }, { Bees = true }

    local options = itemOptions()
    only(BUY, card:AddModal({
        Text = "Items",
        Options = options,
        Tooltip = "Tick what to buy. New items go to the end of the list below",
        Compute = bound(function(step)
            return step.Type == "Purchase" and toSet(Route.dataList(step.Data)) or {}
        end, function(step, set)
            if step.Type ~= "Purchase" then
                return false
            end
            step.Data = mergeSet(Route.dataList(step.Data), set, options, function(name)
                return Data.planterId(name) or name
            end)
        end),
    }).Frame)
    local chosenItem = 1
    local items = OrderList.new(card, {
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
    })
    only(BUY, items.Frame, items.Buttons)
    only(BUY, card:AddSwitch({
        Text = "Craft At The Blender",
        Tooltip = "Makes missing materials at the Blender when you have the ingredients. It uses up Royal Jelly too (10 for each extract)",
        Compute = bound(function(step)
            return step.Craft == true
        end, function(step, on)
            step.Craft = on
        end),
    }).Frame)
    only(BUY, card:AddSwitch({
        Text = "Go On Without Materials",
        Tooltip = "On: when the items left here only lack materials, the next steps go on. Off: the route waits here",
        Compute = bound(function(step)
            return step.Continue == true
        end, function(step, on)
            step.Continue = on or nil
        end),
    }).Frame)
    only({ Purchase = true, Hive = true, Codes = true }, card:AddSlider({
        Text = "From Bees",
        Min = 0,
        Max = 50,
        Step = 1,
        Tooltip = "The step starts once the hive has this many bees",
        Compute = bound(function(step)
            return tonumber(step.Bees) or 0
        end, function(step, value)
            step.Bees = value > 0 and value or nil
        end),
    }).Frame)
    local fields = {}
    for field in pairs(Data.FieldInfo) do
        table.insert(fields, field)
    end
    local function byBees(a, b)
        local first, second = Data.FieldInfo[a], Data.FieldInfo[b]
        if first and second and first.bees ~= second.bees then
            return first.bees < second.bees
        end
        return a < b
    end
    table.sort(fields, byBees)
    only(FIELD, card:AddModal({
        Text = "Fields",
        Options = fields,
        Tooltip = "Autofarm works in the ticked field that needs the most bees you have",
        Compute = bound(function(step)
            return step.Type == "Field" and toSet(Route.dataList(step.Data)) or {}
        end, function(step, set)
            if step.Type ~= "Field" then
                return false
            end
            step.Data = mergeSet({}, set, fields)
        end),
    }).Frame)
    only(BEES, card:AddSlider({
        Text = "Bees",
        Min = 1,
        Max = 50,
        Step = 1,
        Tooltip = "Buys hive slots and hatches eggs until the hive has this many bees",
        Compute = bound(function(step)
            return step.Type == "Bees" and tonumber(step.Data) or 50
        end, function(step, value)
            if step.Type ~= "Bees" then
                return false
            end
            step.Data = value
        end),
    }).Frame)
    only({ ["Event Bee"] = true }, card:AddModal({
        Text = "Event Bees",
        Options = EVENT_BEES,
        Tooltip = "Claimed, or bought in the event shop when it sells them",
        Compute = bound(function(step)
            return step.Type == "Event Bee" and toSet(Route.dataList(step.Data)) or {}
        end, function(step, set)
            if step.Type ~= "Event Bee" then
                return false
            end
            step.Data = mergeSet(Route.dataList(step.Data), set, EVENT_BEES)
        end),
    }).Frame)
    only({ Codes = true }, card:AddTextbox({
        Text = "Codes",
        Wide = true,
        Placeholder = "Code1, Code2",
        Compute = bound(function(step)
            return step.Type == "Codes" and table.concat(Route.dataList(step.Data), ", ") or ""
        end, function(step, text)
            if step.Type ~= "Codes" then
                return false
            end
            step.Data = {}
            for code in string.gmatch(tostring(text), "[^,%s]+") do
                table.insert(step.Data, code)
            end
        end),
    }).Frame)
    only({ Hive = true }, card:AddLabel({ Text = "Its bees are set under Hive Stages, on the right", Sub = true }).Frame)

    -- Save and share
    local share = tab:AddSection("Save And Share", false, true)
    local nameBox
    nameBox = share:AddTextbox({
        Text = "Save Route As",
        Wide = true,
        Placeholder = "My route",
        Tooltip = "Type a name and press Enter: the route joins the Preset list. The same name again replaces it",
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
    share:AddButton({
        Text = "Delete Saved Route",
        Kind = "danger",
        Confirm = "Press again",
        Tooltip = "Deletes the saved route shown under Preset. The built-in ones stay, and so does the route in use",
        Callback = function()
            local name = Config.get("progression.preset")
            notify(AutoProgression.deletePreset(name) and ("Deleted " .. name) or (name .. " is built in"), 3)
        end,
    })
    local routeBox
    routeBox = share:AddTextbox({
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
    local buttons = share:AddRow()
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
        Text = "Reset Progress",
        Tooltip = "Tries skipped items and used codes again",
        Callback = function()
            AutoProgression.resetProgress()
            notify("Route progress reset")
        end,
    })

    -- Right column -----------------------------------------------------------
    local hive = tab:AddSection("Hive Stages", true)
    -- the stage shown: the chosen step when it is one, else the one being built, else the first
    local pickedStage = nil
    local function stages()
        local found = {}
        for index, step in ipairs(AutoProgression.route()) do
            if step.Type == "Hive" then
                table.insert(found, { index = index, step = step })
            end
        end
        return found
    end
    local function stageName(entry)
        return ("From %d bees: %s"):format(tonumber(entry.step.Bees) or 0, tostring(entry.step.Data))
    end
    local function shownStage()
        local _, chosen, chosenIndex = editing()
        if chosen.Type == "Hive" then
            pickedStage = chosenIndex
        end
        local found = stages()
        for _, entry in ipairs(found) do
            if entry.index == pickedStage then
                return entry
            end
        end
        local _, reached = Route.stageFor(AutoProgression.route(), Hive.beeCount())
        for _, entry in ipairs(found) do
            if entry.index == reached then
                return entry
            end
        end
        return found[1]
    end
    local function stageCells(step)
        if type(step.Cells) == "table" then
            return step.Cells
        end
        local comp = HiveComps.get(step.Data)
        return comp and HivePlan.layout(comp.bees, Hive.owned() and Hive.cells() or {}) or {}
    end
    -- changes the stage shown; a route without one gets its first
    local function editStage(change)
        local entry = shownStage()
        if entry then
            return edit(change, entry.index)
        end
        AutoProgression.editRoute(function(route)
            local step = Route.newStep("Hive")
            change(step)
            table.insert(route, 1, step)
        end)
        choose(1)
    end

    hive:AddSwitch({
        Text = "Build Hive Stages",
        Flag = "progression.buildhive",
        Tooltip = "Hatches and rolls bees towards the stage your bee count has reached. The Hive tab's own plan goes first while it is building",
    })
    local hiveStatus = hive:AddLabel({ Text = "-", Sub = true })
    local stageBox = hive:AddDropdown({
        Text = "Stage",
        Wide = true,
        Options = function()
            local names = {}
            for _, entry in ipairs(stages()) do
                table.insert(names, stageName(entry))
            end
            return names
        end,
        Compute = {
            Flags = { ROUTE, STEP },
            Get = function()
                local entry = shownStage()
                return entry and stageName(entry) or "None"
            end,
            Set = function(name)
                for _, entry in ipairs(stages()) do
                    if stageName(entry) == name then
                        choose(entry.index)
                    end
                end
            end,
        },
    })
    local grid = HiveGrid.new(hive, {
        OnSelect = function(x, y)
            local entry = shownStage()
            if not entry then
                return
            end
            local key = HivePlan.key(x, y)
            BeePicker.open(window, {
                Title = "Cell " .. key,
                Note = stageName(entry),
                Selected = stageCells(entry.step)[key],
                Pick = function(beeType)
                    editStage(function(step)
                        step.Cells = table.clone(stageCells(step))
                        step.Cells[key] = beeType
                    end)
                end,
            })
        end,
    })
    hive:AddDropdown({
        Text = "Fill From Comp",
        Action = true,
        Wide = true,
        Options = HiveComps.names(),
        Tooltip = "Sets this stage to a ready-made hive (a route without a stage gets one). Tap cells to change it",
        Callback = function(name)
            editStage(function(step)
                step.Data, step.Cells = name, nil
            end)
        end,
    })
    hive:AddButton({
        Text = "Use My Hive Tab Plan",
        Tooltip = "Copies the plan drawn in the Hive tab into this stage",
        Callback = function()
            local plan = Config.get("hive.plancells") or {}
            if next(plan) == nil then
                notify("The Hive tab has no plan yet", 3)
                return
            end
            editStage(function(step)
                step.Data, step.Cells = "My Hive", table.clone(plan)
            end)
        end,
    })
    hive:AddTextbox({
        Text = "Royal Jelly Budget",
        Flag = "hive.rjbudget",
        Numeric = true,
        Min = 0,
        Max = 100000,
        Tooltip = "The most Royal Jelly the builder may use in total (same setting as in the Hive tab). 0 = it only hatches eggs. Crafting needs Royal Jelly too, so leave some",
    })
    hive:AddDropdown({
        Text = "Protect Bees From",
        Flag = "hive.protect",
        Options = HivePlan.PROTECT_OPTIONS,
        Wide = true,
        Tooltip = "Bees of this rarity or higher are never replaced, gifted ones never are (same setting as in the Hive tab). With Epic, a wrong Epic stays for good: choose Legendary to keep rolling over it",
    })
    hive:AddSwitch({ Text = "Buy Royal Jelly", Flag = "hive.buyrj", Tooltip = "Buys Royal Jelly for honey when you run out, within the budget (same setting as in the Hive tab)" })

    local materials = tab:AddSection("Materials", true)
    materials:AddSwitch({
        Text = "Farm Missing Materials",
        Flag = "progression.grind",
        Tooltip = "Farms the field that drops what the next item still needs and claims the dispensers that give it. Quests go first",
    })
    local goal = materials:AddLabel({ Text = "-", Sub = true })
    local lines = Widgets.lines(materials, 7)

    local field = tab:AddSection("Field", true, true)
    field:AddSwitch({
        Text = "Farm Best Field",
        Flag = "progression.bestfield",
        Tooltip = "Send Autofarm to the best field your bee count allows instead of the route's fields (quest farming comes first)",
    })
    field:AddDropdown({ Text = "Field Colour", Flag = "progression.fieldcolor", Options = { "Any", "White", "Red", "Blue" } })

    local bees = tab:AddSection("Basic Bees", true, true)
    bees:AddSwitch({ Text = "No Basic Bees", Flag = "progression.nobasic", Tooltip = "A Royal Jelly on every plain Basic Bee, bought when the honey is there (250k each). Gifted Basic Bees are left alone" })
    bees:AddSwitch({ Text = "Roll Gifted Basic Bee", Flag = "progression.giftedbasic", Tooltip = "Alternates Basic eggs and Royal Jelly on one low bee until a Gifted Basic Bee comes out. Uses what you own, and buys only with honey above 10M" })
    bees:AddSlider({ Text = "Gifted Basic From Bees", Flag = "progression.giftedbasicbees", Min = 10, Max = 50, Step = 1 })

    local more = tab:AddSection("More", true, true)
    more:AddSlider({ Text = "Check Every", Flag = "progression.interval", Min = 5, Max = 120, Step = 5, Suffix = "s" })
    more:AddSwitch({ Text = "Skip Worse Gear", Flag = "progression.skipworse", Tooltip = "Does not buy gear that is no better than what you wear" })
    more:AddSwitch({ Text = "Show Blender Messages", Flag = "progression.blendermessages", Tooltip = "A message on screen when the Blender takes, finishes or refuses an order" })

    -- refresh ------------------------------------------------------------------------------------
    -- `live`: also what is read from the game (only from the loop, never while the tabs are built)
    local function draw(live)
        local route, step, index = editing()
        local running = AutoProgression.currentStep()
        local rows = {}
        for position, entry in ipairs(route) do
            local note, done
            if live then
                note, done = AutoProgression.stepState(entry)
            end
            rows[position] = {
                Text = Route.label(entry):gsub("^Purchase", "Buy"):gsub("ClayPlanter", " Clay Planter"):gsub("(%l)Planter", "%1 Planter"),
                Note = note,
                Color = done and "Good" or position == running and "Accent" or nil,
            }
        end
        list:Set(rows, index)
        title:Set(("Step %d: %s"):format(index, Route.kindName(step.Type)))
        for _, entry in ipairs(shownFor) do
            card:SetShown(entry[1], entry[2][step.Type] == true)
        end
        local itemRows = {}
        if step.Type == "Purchase" then
            for position, item in ipairs(Route.dataList(step.Data)) do
                local note = live and ITEM_NOTES[AutoProgression.itemState(item)] or {}
                itemRows[position] = { Text = Data.itemLabel(item), Note = note[1], Color = note[2] }
            end
        end
        chosenItem = math.clamp(chosenItem, 1, math.max(#itemRows, 1))
        items:Set(itemRows, chosenItem)

        local entry = shownStage()
        hive:SetShown(stageBox.Frame, entry ~= nil)
        hive:SetShown(grid.Frame, entry ~= nil)
        local cells = live and Hive.owned() and Hive.cells() or {}
        local plan = entry and stageCells(entry.step) or {}
        grid:Update(cells, HivePlan.evaluate(cells, HivePlan.MODE_PATTERN, plan, HivePlan.counts(plan)).status, plan, {})
    end

    refresh = function()
        draw(true)
    end
    local function loop()
        refresh()
        status:Set(AutoProgression.status())
        if #stages() == 0 then
            hiveStatus:Set("This route has no hive stage yet. Fill one from a comp below")
        elseif Config.get("hive.autobuild") == true then
            hiveStatus:Set("The Hive tab's plan is being built first")
        elseif AutoProgression.hiveStage() then
            hiveStatus:Set(("Building %s: %s"):format(tostring(AutoProgression.hiveStage().Data), HiveBuilder.status()))
        else
            hiveStatus:Set(Config.get("progression.enabled") and "No stage reached yet, or building is off" or "Starts with Auto Progression")
        end
        local result = Grind.look()
        goal:Set(result and ("Next that needs materials: " .. Data.itemLabel(result.item)) or "Nothing in the route lacks materials")
        local shown = {}
        for position, row in ipairs(result and result.rows or {}) do
            if position <= 7 then
                shown[position] = {
                    ("%s - %s"):format(row.material:gsub("(%l)(%u)", "%1 %2"), row.where),
                    ("%s / %s"):format(Util.formatNumber(row.have), Util.formatNumber(row.need)),
                    row.field and "Good" or nil,
                }
            end
        end
        lines:Set(shown)
    end

    draw(false)
    for _, flag in ipairs({ ROUTE, STEP }) do
        window.Maid:Give(Config.onChanged(flag, function()
            refresh()
        end))
    end
    tab:Loop("ui.progression", 3, loop)

    return tab
end
