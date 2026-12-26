--[[
    Tabs/Hive.lua
    Look at the hive, plan it, let ToT Hub build it, and what else can be done to its bees.

    left   Hive      "Start Building" switches Auto Build on (the same button stops it). Under it the hive
                     as it stands in the game (row 1 at the bottom). Press a cell to choose its bee: a
                     change shows in yellow until the hive has it. Red = missing, green = as planned.
                     "Edit On My Hive" does the same on the real hive (UI/HiveEditor). The test build has "Design My Hive"
                     (UI/HiveDesigner, experimental) instead: a drawn hive, red = not unlocked, blue = a bee waiting for its
                     slot, and the grid here takes the same colours.
    right  Plan      Comps: ready-made hives (Game/HiveComps); choosing one only LOADS it into the grid,
                     nothing is built. My Hives: plans saved under a name. Auto Build: the Royal Jelly
                     budget and its rules (Features/Hive/HiveBuilder). Share: the plan as text
           More      rolling one cell, mutations, slots and eggs, beequips
           Bees In The Plan   have / need for every bee of the plan
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Beta = require("Configuration/Beta")
local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Util = require("Core/Util")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local HivePlan = require("Game/HivePlan")
local HiveComps = require("Game/HiveComps")
local BeePicker = require("UI/BeePicker")
local HiveGrid = require("UI/HiveGrid")
local CompList = require("UI/CompList")
local HiveBuilder = require("Features/Hive/HiveBuilder")
local HiveDesigner = require("UI/HiveDesigner")
local HiveEditor = require("UI/HiveEditor")
local HivePlans = require("Features/Hive/HivePlans")
local Beequips = require("Features/Hive/Beequips")
local Mutations = require("Features/Hive/Mutations")
local Data = require("Game/Data")
local Notes = require("Tabs/Notes")

-- The bee roller in one of its two modes: on when both settings say so.
local function rollerSwitch(page, text, mode, tooltip)
    page:AddSwitch({
        Text = text,
        Tooltip = tooltip,
        Compute = {
            Flags = { "hive.roller", "hive.rollermode" },
            Get = function()
                return Config.get("hive.roller") == true and Config.get("hive.rollermode") == mode
            end,
            Set = function(on)
                if on then
                    Config.set("hive.rollermode", mode)
                    Config.set("hive.roller", true)
                elseif Config.get("hive.rollermode") == mode then
                    Config.set("hive.roller", false)
                end
            end,
        },
    })
end
local function cellOf()
    return ("cell %d,%d"):format(Config.get("hive.cellx"), Config.get("hive.celly"))
end
local function cellSliders(page)
    page:AddSlider({ Text = "Cell X (column)", Flag = "hive.cellx", Min = 1, Max = 5 })
    page:AddSlider({ Text = "Cell Y (row)", Flag = "hive.celly", Min = 1, Max = 10 })
    page:AddSlider({ Text = "Max Uses", Flag = "hive.maxuses", Min = 1, Max = 500 })
end

return function(window)
    local tab = window:AddTab({ Name = "Hive", Split = true })
    local refresh -- defined below
    local hiveCells = HivePlans.hiveCells

    -- Hive ----------------------------------------------------------------------------------
    local hive = tab:AddCard("Hive")
    local statusLabel = hive:AddLabel({ Text = "Cells: -", Sub = true })
    local main = hive:AddRow()
    local startButton = main:AddButton({
        Text = "Start Building",
        Kind = "primary",
        Tooltip = "Builds the grid with Auto Build (press again to stop): it hatches Basic eggs into empty cells and uses Royal Jelly within your budget. Set a Royal Jelly Budget under Auto Build, or it only hatches eggs. Event bees cannot be rolled. Bees of the rarity chosen in Protect Bees From and above are never replaced",
        Callback = function()
            window:Notify("Hive", HivePlans.build(not HivePlans.building()), 5)
        end,
    })
    local designer = Beta.has("Hive Designer")
    if not designer then
        main:AddButton({
            Text = "Edit On My Hive",
            Tooltip = "Shows the plan on your real hive: tap a cell there, then a bee from the list. Farming stops and your character waits at the hive until you press Done",
            Callback = function()
                local ok, why = HiveEditor.open(window)
                if not ok then
                    window:Notify("Hive", why, 3)
                end
            end,
        })
    end
    main:AddButton({
        Text = "Design My Hive",
        Experimental = "Hive Designer",
        Tooltip = "Your hive drawn with all 50 slots: red ones are not unlocked yet. Tap a cell, then a bee. A bee on a red slot turns blue and is built by Auto Build as soon as the slot is unlocked. Farming goes on meanwhile",
        Callback = function()
            HiveDesigner.open(window)
        end,
    })
    local grid = HiveGrid.new(hive, {
        Scheme = designer and "designer" or nil,
        OnSelect = function(x, y)
            local key = HivePlan.key(x, y)
            local current = "locked"
            for _, cell in ipairs(hiveCells()) do
                if cell.x == x and cell.y == y and not cell.locked then
                    current = HivePlan.isEmptyType(cell.type) and "empty" or BeePicker.displayName(cell.type)
                end
            end
            BeePicker.open(window, {
                Title = "Cell " .. key,
                Note = "Now: " .. current,
                Selected = HivePlans.current()[key],
                Pick = function(beeType)
                    HivePlans.put(key, beeType)
                end,
            })
        end,
    })
    hive:AddLabel({
        Text = designer and "Tap a cell. Yellow: to build. Blue: waits for its slot. Red: not unlocked. Green: done"
            or "Tap a cell. Yellow: changed. Red: missing. Green: done",
        Sub = true,
    })
    local actions = hive:AddRow()
    actions:AddButton({
        Text = "Copy My Hive",
        Tooltip = "Makes the bees you have now the plan, each in its cell",
        Callback = function()
            HivePlans.set((HivePlan.snapshot(Hive.cells())))
        end,
    })
    actions:AddButton({
        Text = "Undo",
        Callback = function()
            if not HivePlans.undo() then
                window:Notify("Hive", "Nothing to undo", 2)
            end
        end,
    })
    actions:AddButton({
        Text = "Clear Plan",
        Kind = "danger",
        Confirm = "Press again",
        Tooltip = "Removes the whole plan",
        Callback = function()
            HivePlans.set({})
        end,
    })
    hive:AddSwitch({
        Text = "Show Plan On My Hive",
        Flag = "hive.ghost",
        Tooltip = "The planned bees you do not have yet stand in your hive as honeycomb cells. Only you see them",
    })

    -- Plan (right) ---------------------------------------------------------------------------
    local plan = tab:AddCard("Plan", true)
    local function selectedComp()
        return HiveComps.get(Config.get("hive.comp")) -- nil until a comp was chosen
    end
    -- Loads a comp into the grid. It never starts building; a running Auto Build is paused, so that
    -- nothing is rolled for a plan the player has not looked at yet.
    local function loadComp(name)
        local comp = HiveComps.get(name)
        if not comp then
            return
        end
        local paused = Config.get("hive.autobuild") == true
        if paused then
            Config.set("hive.autobuild", false)
        end
        HivePlans.set(HivePlan.layout(comp.bees, hiveCells()))
        window:Notify(
            "Hive",
            ("Loaded: %s. Change any cell, or press Start Building.%s"):format(comp.name, paused and " Auto Build was paused." or ""),
            5
        )
    end
    plan:AddFeature({
        Text = "Comps",
        Tooltip = "Ready-made hives from community guides, by colour and stage. Choosing one fills the grid and starts nothing. Counts marked sourced are the guide's; own mix means the guides name the bees but give no counts",
        Detail = function()
            local comp = selectedComp()
            return comp and comp.name or ""
        end,
        Settings = function(page)
            page:AddDropdown({ Text = "Comp", Flag = "hive.comp", Options = HiveComps.names(), Wide = true, Callback = loadComp })
            local note = page:AddLabel({ Text = " ", Sub = true })
            page:Loop("ui.hive.comp", 1, function()
                local comp = selectedComp()
                if comp then
                    local counts = HivePlan.counts((HivePlans.current()))
                    note:Set(("%s %s, %s counts%s. %s Source: %s"):format(comp.stage, comp.color, comp.basis,
                        HiveComps.matches(comp, counts) and "" or " (changed)", comp.note, comp.source))
                else
                    note:Set("Nothing is built until you press Start Building")
                end
            end)
            page:AddButton({
                Text = "Reload Comp",
                Tooltip = "Loads the chosen comp again, replacing your changes",
                Callback = function()
                    local comp = selectedComp()
                    if comp then
                        loadComp(comp.name)
                    else
                        window:Notify("Hive", "Choose a comp first", 3)
                    end
                end,
            })
        end,
    })
    plan:AddFeature({
        Text = "My Hives",
        Tooltip = "The plan on the grid under a name of your own. Saved hives can also be used in the steps of your route (Progression)",
        Detail = function()
            return HivePlans.loaded() or ""
        end,
        Settings = function(page)
            local box = page:AddDropdown({
                Text = "My Hives",
                Wide = true,
                Options = HivePlans.names,
                Tooltip = "Loads a hive you saved into the grid. Nothing is built until you press Start Building",
                Compute = {
                    Flags = { "hive.saved", "hive.savedname" },
                    Get = function()
                        return HivePlans.loaded() or "Choose"
                    end,
                    Set = function(name)
                        local paused = HivePlans.building()
                        if HivePlans.load(name) then
                            window:Notify("Hive", ("Loaded: %s. Press Start Building to build it.%s"):format(name, paused and " Auto Build was paused." or ""), 5)
                        end
                    end,
                },
            })
            local note = page:AddLabel({ Text = " ", Sub = true })
            local nameBox
            nameBox = page:AddTextbox({
                Text = "Save As",
                Wide = true,
                Placeholder = "Name, then Enter",
                Tooltip = "Saves the plan on the grid under a name. The same name again replaces it",
                Callback = function(text)
                    if Util.trim(text or "") == "" then
                        return
                    end
                    local ok, message = HivePlans.saveAs(text)
                    window:Notify("Hive", message, 4)
                    if ok then
                        nameBox:Set("")
                    end
                end,
            })
            local delete = page:AddButton({
                Text = "Delete This Hive",
                Kind = "danger",
                Confirm = "Press again",
                Tooltip = "Deletes the saved hive chosen above. The plan on the grid stays",
                Callback = function()
                    local name = HivePlans.loaded()
                    if name and HivePlans.delete(name) then
                        window:Notify("Hive", "Deleted " .. name, 3)
                    end
                end,
            })
            page:Loop("ui.hive.mine", 1, function()
                local name, same = HivePlans.loaded()
                local any = #HivePlans.names() > 0
                page:SetShown(box.Frame, any)
                page:SetShown(delete.Frame, name ~= nil)
                note:Set(name and (same and "This is the plan on the grid" or "Changed since. Save it again under the same name to keep that")
                    or any and "Choose one, or save the plan on the grid" or "Build a plan on the grid, then save it here")
            end)
        end,
    })
    plan:AddFeature({
        Text = "Auto Build",
        Tooltip = "How Start Building works: what it may use and which bees it leaves alone",
        Detail = function()
            local budget = tonumber(Config.get("hive.rjbudget")) or 0
            return budget > 0 and ("%d of %d jelly"):format(tonumber(Config.get("hive.rjused")) or 0, budget) or "eggs only"
        end,
        Settings = function(page)
            page:AddTextbox({
                Text = "Royal Jelly Budget",
                Flag = "hive.rjbudget",
                Numeric = true,
                Min = 0,
                Max = 100000,
                Tooltip = "The most Royal Jelly Auto Build may use in total. 0 = none, it only hatches eggs. It uses the Royal Jelly you have and, with Buy Royal Jelly on, buys more",
            })
            local budget = page:AddLabel({ Text = "Royal Jelly: -", Sub = true })
            page:Loop("ui.hive.budget", 1, function()
                budget:Set(("Royal Jelly: %d owned | used %d of %d"):format(GameModules.itemCount("RoyalJelly"),
                    tonumber(Config.get("hive.rjused")) or 0, tonumber(Config.get("hive.rjbudget")) or 0))
            end)
            page:AddButton({
                Text = "Reset Royal Jelly Used",
                Tooltip = "Sets the used count back to 0, so the budget starts again",
                Callback = function()
                    HiveBuilder.resetUsed()
                end,
            })
            page:AddSwitch({
                Text = "Buy Royal Jelly",
                Flag = "hive.buyrj",
                Tooltip = "Buys Royal Jelly for honey when you run out, within the budget. One costs 250k at first and 10k more each time, up to 1M",
            })
            page:AddSwitch({
                Text = "Buy Basic Eggs",
                Flag = "hive.buybasic",
                Tooltip = "Buys a Basic egg for honey when an empty cell needs one",
            })
            page:AddSwitch({
                Text = "Follow Exact Positions",
                Flag = "hive.strict",
                Tooltip = "On: every planned cell must hold exactly its own bee. Off: the plan only has to come out right in numbers inside its own cells, so Precise, Precise, Precise, Tadpole is met by a Tadpole in any one of those four cells and Precise in the rest. Cells the plan does not mention are never touched",
            })
            page:AddDropdown({
                Text = "Protect Bees From",
                Flag = "hive.protect",
                Options = HivePlan.PROTECT_OPTIONS,
                Wide = true,
                Tooltip = "Bees of this rarity or higher are never replaced by Royal Jelly (Epic: Epic, Legendary and Mythic bees stay). Gifted bees and bees this version does not know (event bees) are never replaced either. Nothing = any non-gifted bee may be replaced",
            })
        end,
    })
    plan:AddFeature({
        Text = "Share",
        Tooltip = "The plan as text, for a friend",
        Settings = function(page)
            local importBox
            page:AddButton({
                Text = "Export Plan",
                Tooltip = "Copies the plan as text. Without clipboard access in your executor the text is put in the box below",
                Callback = function()
                    local cells = HivePlans.current()
                    local text = Util.jsonEncode(HivePlan.toData(HivePlan.MODE_PATTERN, cells, HivePlan.counts(cells), Config.get("hive.strict") == true))
                    if not text then
                        window:Notify("Hive", "Could not write the plan", 3)
                    elseif Env.setclipboard then
                        Env.setclipboard(text)
                        window:Notify("Hive", "Plan copied to the clipboard", 3)
                    else
                        importBox:Set(text)
                        window:Notify("Hive", "No clipboard here: the plan is in the box below", 4)
                    end
                end,
            })
            importBox = page:AddTextbox({ Placeholder = "Paste a plan here", Wide = true })
            page:AddButton({
                Text = "Import Plan",
                Tooltip = "Replaces the plan with the pasted one. Cells outside the hive and odd bee names are skipped",
                Callback = function()
                    local text = tostring(importBox:Get() or "")
                    local data = text ~= "" and Util.jsonDecode(text) or nil
                    local mode, cells, counts, notes, strictPlan = HivePlan.fromData(data)
                    if not mode then
                        window:Notify("Hive", "Import failed: " .. tostring(cells or "nothing was pasted"), 4)
                        return
                    end
                    Config.set("hive.strict", strictPlan == true)
                    HivePlans.set(mode == HivePlan.MODE_COUNTS and HivePlan.layout(counts, hiveCells()) or cells)
                    importBox:Set("")
                    window:Notify("Hive", "Plan imported" .. (notes and (" (" .. notes .. ")") or ""), 4)
                end,
            })
        end,
    })

    -- More (right) ------------------------------------------------------------------------------
    local more = tab:AddCard("More", true)
    more:AddFeature({
        Text = "Slots And Eggs",
        Tooltip = "Claiming, slots and eggs without a plan",
        Detail = function()
            return Hive.owned() and ("%d empty"):format(#Hive.emptyCells()) or "no hive claimed"
        end,
        Settings = function(page)
            page:AddSwitch({ Text = "Claim A Hive", Flag = "hive.autoclaim" })
            page:AddSwitch({ Text = "Buy Hive Slots", Flag = "hive.buyslots", Tooltip = "Buys slots until 50 or out of honey" })
            page:AddSwitch({ Text = "Hatch Into Empty Cells", Flag = "hive.hatch" })
            page:AddDropdown({ Text = "Egg", Flag = "hive.hatchegg", Options = Data.Eggs })
        end,
    })
    more:AddFeature({
        Text = "Roll One Cell",
        Tooltip = "Uses Royal Jelly or eggs on one cell until it holds a bee you ticked",
        Detail = function()
            return Config.get("hive.roller") == true and cellOf() or ""
        end,
        Settings = function(page)
            rollerSwitch(page, "Auto Royal Jelly", "Royal Jelly", "Royal Jelly on the cell until a target comes out")
            rollerSwitch(page, "Auto Gifted Basic Bee", "Gifted Basic", "Basic eggs and Royal Jelly in turn, until the cell holds a Gifted Basic Bee")
            cellSliders(page)
            page:AddModal({ Text = "Targets", Flag = "hive.targets", Options = Data.beeTargetOptions })
            page:AddSwitch({ Text = "Require Gifted", Flag = "hive.requiregifted" })
        end,
    })
    more:AddFeature({
        Text = "Feed For Mutations",
        Flag = "hive.mutate",
        Tooltip = "Feeds the bee in one cell until it has a ticked mutation or Max Uses is reached. The bee itself does not change",
        Detail = cellOf,
        Settings = function(page)
            cellSliders(page)
            page:AddModal({ Text = "Mutations", Flag = "hive.mutations", Options = Mutations.Names })
            page:AddDropdown({ Text = "Mutation Food", Flag = "hive.mutatefood", Options = Mutations.Foods, Tooltip = "Bitterberry: small chance. Atomic Treat: always a random mutation. Neonberry: makes the bee radioactive for a while" })
        end,
    })
    more:AddFeature({
        Text = "Beequips",
        Tooltip = "Buys good ones and throws bad ones away",
        Detail = Notes.on({ { Flag = "hive.bqbuy" }, { Flag = "hive.bqdelete" } }),
        Settings = function(page)
            page:AddSwitch({ Text = "Buy Beequips", Flag = "hive.bqbuy", Tooltip = "Buys the ticked beequips when Dapper Bear offers them with enough potential (honey and tickets)" })
            page:AddModal({ Text = "Beequips To Buy", Flag = "hive.bqbuytypes", Options = Beequips.Names })
            page:AddSlider({ Text = "Buy From Potential", Flag = "hive.bqbuyquality", Min = 0, Max = 100, Step = 5, Suffix = "%" })
            page:AddHeading("Deleting (for good)")
            page:AddSwitch({ Text = "Delete Beequips", Flag = "hive.bqdelete", Tooltip = "Deletes ticked beequips below that potential from storage and inbox, for good. Worn, cased, waxed and permanent ones are kept" })
            page:AddModal({ Text = "Beequips To Delete", Flag = "hive.bqdeletetypes", Options = Beequips.Names })
            page:AddSlider({ Text = "Delete Below Potential", Flag = "hive.bqdeletebelow", Min = 5, Max = 100, Step = 5, Suffix = "%" })
        end,
    })

    local planned = tab:AddCard("Bees In The Plan", true)
    local compList = CompList.new(planned)
    local planNote = planned:AddLabel({ Text = "Tap a cell on the left, or load one of the Comps", Sub = true })

    -- refresh --------------------------------------------------------------------------------------
    local converting = false
    refresh = function()
        local owned = Hive.owned()
        local cells = hiveCells()

        -- a plan of plain counts (saved by an earlier version) is laid out into cells once
        if owned and not converting and Config.get("hive.planmode") == HivePlan.MODE_COUNTS then
            converting = true
            local counts = Config.get("hive.plancounts") or {}
            if next(counts) ~= nil then
                HivePlans.set(HivePlan.layout(counts, cells))
            else
                Config.set("hive.planmode", HivePlan.MODE_PATTERN)
            end
            converting = false
        end

        local planCells, edits = HivePlans.current()
        local counts = HivePlan.counts(planCells)
        local evaluation = HivePlan.evaluate(cells, HivePlan.MODE_PATTERN, planCells, counts, Config.get("hive.strict") == true)
        grid:Update(cells, evaluation.status, planCells, edits)

        local building = HivePlans.building()
        startButton:SetText(building and "Stop Building" or "Start Building")
        if not owned then
            statusLabel:Set("No hive claimed")
        elseif building then
            statusLabel:Set("Building: " .. HiveBuilder.status())
        else
            local todo = evaluation.wantedTotal - evaluation.matchedTotal
            statusLabel:Set(
                ("Bees %d | Empty %d | Locked %d%s"):format(
                    evaluation.bees,
                    evaluation.empty,
                    HivePlan.COLUMNS * HivePlan.ROWS - evaluation.unlocked,
                    evaluation.wantedTotal > 0 and (" | To build %d"):format(todo) or ""
                )
            )
        end

        -- the plan's bees against the bees in the hive; the chosen comp's event bees are listed too
        local comp = selectedComp()
        local working = { bees = counts, manual = comp and comp.manual or nil }
        compList:Set(HiveComps.rows(working, evaluation.owned))
        compList:SetSummary(HiveComps.progress(working, evaluation.owned))
        planned:SetShown(planNote.Frame, next(counts) == nil)
    end

    window.Maid:Give(HivePlans.onChanged(refresh))
    for _, flag in ipairs({ "hive.saved", "hive.savedname", "hive.rjused", "hive.rjbudget", "hive.comp", "hive.autobuild" }) do
        window.Maid:Give(Config.onChanged(flag, function()
            refresh()
        end))
    end
    tab:Loop("ui.hive", 1.5, refresh)

    return tab
end
