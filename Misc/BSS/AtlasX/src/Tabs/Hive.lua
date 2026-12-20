--[[
    Tabs/Hive.lua
    The Hive tab (Atlas X only): look at the hive, plan it, share the plan and let Atlas X build it.

    Hive      every slot of the hive as a grid: green = as planned, red = missing (no bee, or not the
              planned bee), grey = slot not unlocked yet. Press a cell to select it.
    Comps     ready-made hive compositions (Blue, Red, White, Mixed; Game/HiveComps). Choosing one only
              LOADS it as the Bee Counts plan: nothing is built. The list shows the plan's bees as
              have/need bars (a finished bee type turns green); press a bar to change that bee's count.
              "Start Building" switches Auto Build on, "Stop Building" off.
    Plan      "Cell Pattern": pick the bee for the selected cell. It is followed cell by cell only with
              Follow Exact Positions on; otherwise it only has to come out right in numbers, in the
              pattern's own cells (Tadpole, Precise, Precise, Precise: the Tadpole may sit in any of
              the four). "Bee Counts": say how many of each bee you want, wherever they sit. Both
              are kept, the mode chooses which one counts.
    Auto Build  Features/Hive/HiveBuilder: hatches Basic eggs into empty cells and uses Royal Jelly
              on cells until they hold what the plan wants, within a Royal Jelly budget.
    Share     Export copies the plan as text, Import reads such text back.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Util = require("Core/Util")
local Data = require("Game/Data")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local HivePlan = require("Game/HivePlan")
local HiveComps = require("Game/HiveComps")
local Theme = require("UI/Theme")
local HiveGrid = require("UI/HiveGrid")
local CompList = require("UI/CompList")
local HiveBuilder = require("Features/Hive/HiveBuilder")

local NONE = "None"

local function copy(map)
    local result = {}
    if type(map) == "table" then
        for key, value in pairs(map) do
            result[key] = value
        end
    end
    return result
end

local function sortedCounts(counts)
    local list = {}
    for beeType, amount in pairs(counts) do
        if amount > 0 then
            table.insert(list, ("%s %d"):format(beeType, amount))
        end
    end
    table.sort(list)
    return list
end

return function(window)
    local tab = window:AddTab({ Name = "Hive", Split = true })
    local wide = Theme.Sizes.WideControlWidth
    local selectedKey = nil
    local syncing = false -- true while the Cell Bee dropdown is set from code

    local function planParts()
        return Config.get("hive.planmode"), copy(Config.get("hive.plancells")), copy(Config.get("hive.plancounts"))
    end

    local function strict()
        return Config.get("hive.strict") == true
    end

    local function savePlan(cells, counts)
        Config.set("hive.plancells", cells)
        Config.set("hive.plancounts", counts)
    end

    -- Hive ----------------------------------------------------------------------------------
    local hive = tab:AddSection("Hive")
    local statusLabel = hive:AddLabel({ Text = "Cells: -", Sub = true })
    local grid
    local refresh -- defined below
    grid = HiveGrid.new(hive, {
        OnSelect = function(x, y)
            selectedKey = HivePlan.key(x, y)
            refresh(true)
        end,
    })
    hive:AddLabel({ Text = "Green: as planned. Red: missing. Grey: slot not unlocked. * = gifted", Sub = true })
    local selectedLabel = hive:AddLabel({ Text = "Press a cell to select it", Sub = true })
    local planLabel = hive:AddLabel({ Text = "Plan: -", Sub = true })
    local missingLabel = hive:AddLabel({ Text = " ", Sub = true })

    -- Comps ----------------------------------------------------------------------------------
    local comps = tab:AddSection("Comps")
    local function selectedComp()
        return HiveComps.get(Config.get("hive.comp")) -- nil until a comp was chosen
    end
    -- Loads a comp as the Bee Counts plan. It never starts building; a running Auto Build is paused,
    -- so that nothing is rolled for a plan the player has not looked at yet.
    local function loadComp(name)
        local comp = HiveComps.get(name)
        if not comp then
            return
        end
        Config.set("hive.planmode", HivePlan.MODE_COUNTS)
        Config.set("hive.plancounts", copy(comp.bees))
        local paused = Config.get("hive.autobuild") == true
        if paused then
            Config.set("hive.autobuild", false)
        end
        window:Notify(
            "Hive",
            ("Loaded: %s. Change any count, or press Start Building.%s"):format(comp.name, paused and " Auto Build was paused." or ""),
            5
        )
        refresh()
    end
    comps:AddDropdown({
        Text = "Comp",
        Flag = "hive.comp",
        Options = HiveComps.names(),
        Width = wide,
        Callback = loadComp,
        Tooltip = "Ready-made hive compositions from community guides, by colour and stage. Choosing one loads it as your plan (Bee Counts) and starts nothing: edit the counts, then press Start Building. Counts marked sourced are the guide's; own mix means the guides name the bees but give no counts",
    })
    local compNote = comps:AddLabel({ Text = " ", Sub = true })
    local compSource = comps:AddLabel({ Text = " ", Sub = true })
    local compList = CompList.new(comps)
    local compStatus = comps:AddLabel({ Text = " ", Sub = true })
    comps:AddButton({
        Text = "Start Building",
        Tooltip = "Builds the list above (Bee Counts mode) with Auto Build: it hatches Basic eggs into empty cells and uses Royal Jelly within your budget. Event bees in the list cannot be rolled and are left to you. Set a Royal Jelly Budget under Auto Build, or it only hatches eggs. Bees of the rarity chosen in Protect Bees From and above are never replaced",
        Callback = function()
            local _, _, counts = planParts()
            if next(counts) == nil then
                window:Notify("Hive", "Choose a comp or set counts first", 3)
                return
            end
            Config.set("hive.planmode", HivePlan.MODE_COUNTS)
            Config.set("hive.autobuild", true)
            local budget = tonumber(Config.get("hive.rjbudget")) or 0
            window:Notify("Hive", budget > 0 and "Auto Build started" or "Auto Build started. Set a Royal Jelly Budget to let it roll", 5)
            refresh()
        end,
    })
    comps:AddButton({
        Text = "Reset To Preset",
        Tooltip = "Loads the chosen comp again, replacing your changes to its counts. Auto Build is paused",
        Callback = function()
            local comp = selectedComp()
            if comp then
                loadComp(comp.name)
            else
                window:Notify("Hive", "Choose a comp first", 3)
            end
        end,
    })
    comps:AddButton({
        Text = "Stop Building",
        Tooltip = "Turns Auto Build off. The plan stays as it is",
        Callback = function()
            Config.set("hive.autobuild", false)
            window:Notify("Hive", "Auto Build is off", 3)
            refresh()
        end,
    })

    -- Plan -----------------------------------------------------------------------------------
    local plan = tab:AddSection("Plan")
    plan:AddDropdown({
        Text = "Plan Mode",
        Flag = "hive.planmode",
        Options = { HivePlan.MODE_PATTERN, HivePlan.MODE_COUNTS },
        Width = wide,
        Tooltip = "Cell Pattern: the bees you chose for cells. Bee Counts: you only say how many of each bee you want, in any cell. Both plans are kept; this picks which one is checked and built",
    })
    plan:AddSwitch({
        Text = "Follow Exact Positions",
        Flag = "hive.strict",
        Tooltip = "On: every cell of the pattern must hold exactly its own bee. Off (default): the pattern only has to come out right in numbers inside its own cells, so Precise, Precise, Precise, Tadpole is met by a Tadpole in any one of those four cells and Precise in the rest; Auto Build then rolls whichever cell is weakest. Cells the pattern does not mention are never touched",
    })
    local beeOptions = { NONE }
    for _, beeType in ipairs(Data.allBeeTypes()) do
        table.insert(beeOptions, beeType)
    end
    local cellBee
    cellBee = plan:AddDropdown({
        Text = "Cell Bee",
        Options = beeOptions,
        Default = NONE,
        Width = wide,
        Tooltip = "The bee wanted in the selected cell (Cell Pattern). None clears the cell from the plan. Select a cell on the grid first",
        Callback = function(value)
            if syncing then
                return
            end
            if not selectedKey then
                window:Notify("Hive", "Press a cell on the grid first", 3)
                return
            end
            local _, cells, counts = planParts()
            cells[selectedKey] = value ~= NONE and value or nil
            savePlan(cells, counts)
            refresh()
        end,
    })
    plan:AddButton({
        Text = "Use Current Hive As Plan",
        Tooltip = "Makes the bees you have now the plan: every bee in its cell (Exact Positions) and how many of each (Bee Counts)",
        Callback = function()
            local cells, counts = HivePlan.snapshot(Hive.cells())
            savePlan(cells, counts)
            window:Notify("Hive", "The current hive is now the plan", 3)
            refresh(true)
        end,
    })
    plan:AddButton({
        Text = "Clear Plan",
        Tooltip = "Removes every planned cell and count",
        Callback = function()
            savePlan({}, {})
            window:Notify("Hive", "The plan is empty", 3)
            refresh(true)
        end,
    })
    local countBee = plan:AddDropdown({
        Text = "Count For",
        Options = Data.allBeeTypes(),
        Default = "PreciseBee",
        Width = wide,
        Tooltip = "The bee whose wanted count you set below (Bee Counts)",
    })
    local countAmount = plan:AddSlider({
        Text = "Count",
        Min = 0,
        Max = HivePlan.MAX_COUNT,
        Default = 1,
        Tooltip = "How many of that bee you want. 0 removes it from the counts",
    })
    local countsLabel = plan:AddLabel({ Text = "Counts: none", Sub = true })
    plan:AddButton({
        Text = "Set Count",
        Tooltip = "Saves the count for the chosen bee",
        Callback = function()
            local beeType, amount = countBee:Get(), math.floor(tonumber(countAmount:Get()) or 0)
            if not HivePlan.validBeeName(beeType) then
                return
            end
            local _, cells, counts = planParts()
            counts[beeType] = amount > 0 and amount or nil
            savePlan(cells, counts)
            refresh()
        end,
    })

    -- pressing a bar of the list picks that bee in the editor above: change the Count, press Set Count
    compList.OnSelect = function(row)
        if row.manual then
            window:Notify("Hive", "Event bees cannot be rolled, so their count is not edited here", 3)
            return
        end
        countBee:Set(row.type)
        countAmount:Set(row.need)
        window:Notify("Hive", ("%s: change Count, then press Set Count"):format(CompList.displayName(row.type)), 3)
    end

    -- Auto Build (right) ---------------------------------------------------------------------
    local build = tab:AddSection("Auto Build", true)
    build:AddSwitch({
        Text = "Auto Build Hive",
        Flag = "hive.autobuild",
        Tooltip = "Over time, hatches Basic eggs into empty cells that the plan needs and uses Royal Jelly on cells until they hold the planned bee. It works in short batches and goes back to farming in between. Needs a plan and a Royal Jelly budget",
    })
    build:AddTextbox({
        Text = "Royal Jelly Budget",
        Flag = "hive.rjbudget",
        Numeric = true,
        Min = 0,
        Max = 100000,
        Tooltip = "The most Royal Jelly Auto Build may use in total. 0 = none, it only hatches eggs. It uses the Royal Jelly you have and, with Buy Royal Jelly on, buys more",
    })
    local budgetLabel = build:AddLabel({ Text = "Royal Jelly: -", Sub = true })
    build:AddSwitch({
        Text = "Buy Royal Jelly",
        Flag = "hive.buyrj",
        Tooltip = "Buys Royal Jelly when you run out, but only if the game's own shop lists it for honey or items you hold. It never opens a Robux purchase. If the game does not sell it this way, Auto Build uses the Royal Jelly you already have",
    })
    build:AddSwitch({
        Text = "Buy Basic Eggs",
        Flag = "hive.buybasic",
        Tooltip = "Buys a Basic egg for honey when an empty cell needs one",
    })
    build:AddDropdown({
        Text = "Protect Bees From",
        Flag = "hive.protect",
        Options = HivePlan.PROTECT_OPTIONS,
        Width = wide,
        Tooltip = "Bees of this rarity or higher are never replaced by Royal Jelly (default Epic: Epic, Legendary and Mythic bees stay). Gifted bees and bees this version does not know (event bees) are never replaced either. Nothing = any non-gifted bee may be replaced. Lower it when a planned cell holds a bee you are happy to lose",
    })
    build:AddButton({
        Text = "Reset Royal Jelly Used",
        Tooltip = "Sets the used count back to 0, so the budget starts again",
        Callback = function()
            HiveBuilder.resetUsed()
            refresh()
        end,
    })
    local buildStatus = build:AddLabel({ Text = "Auto Build: off", Sub = true })

    -- Share (right) ----------------------------------------------------------------------------
    local share = tab:AddSection("Share", true)
    local importBox
    share:AddButton({
        Text = "Export Plan",
        Tooltip = "Copies the plan (both modes) as text. Without clipboard access in your executor the text is put in the box below",
        Callback = function()
            local mode, cells, counts = planParts()
            local text = Util.jsonEncode(HivePlan.toData(mode, cells, counts, strict()))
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
    importBox = share:AddTextbox({
        Placeholder = "Paste a plan here",
        Wide = true,
    })
    share:AddButton({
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
            Config.set("hive.planmode", mode)
            Config.set("hive.strict", strictPlan == true)
            savePlan(cells, counts)
            importBox:Set("")
            window:Notify("Hive", "Plan imported" .. (notes and (" (" .. notes .. ")") or ""), 4)
            refresh(true)
        end,
    })

    -- refresh --------------------------------------------------------------------------------------
    refresh = function(syncDropdown)
        local owned = Hive.owned()
        local cells = owned and Hive.cells() or {}
        local mode, planCells, planCounts = planParts()
        local evaluation = HivePlan.evaluate(cells, mode, planCells, planCounts, strict())
        grid:Update(cells, evaluation.status, selectedKey)

        if owned then
            statusLabel:Set(
                ("Slots unlocked: %d of %d | Bees: %d | Empty: %d"):format(
                    evaluation.unlocked,
                    HivePlan.COLUMNS * HivePlan.ROWS,
                    evaluation.bees,
                    evaluation.empty
                )
            )
        else
            statusLabel:Set("No hive claimed")
        end

        if evaluation.wantedTotal == 0 then
            planLabel:Set("Plan (" .. mode .. "): empty")
            missingLabel:Set("Pick a bee for a cell, set counts, or use the current hive as the plan")
        else
            planLabel:Set(("Plan (%s): %d of %d in place"):format(mode, evaluation.matchedTotal, evaluation.wantedTotal))
            local missing = HivePlan.describeMissing(evaluation.missing, 6)
            missingLabel:Set(missing ~= "" and ("Missing: " .. missing) or "Nothing is missing")
        end

        if selectedKey then
            local cell
            for _, entry in ipairs(cells) do
                if HivePlan.key(entry.x, entry.y) == selectedKey then
                    cell = entry
                    break
                end
            end
            local current = (not cell or cell.locked) and "locked" or (HivePlan.isEmptyType(cell.type) and "empty" or cell.type)
            selectedLabel:Set(("Cell %s: %s | planned: %s"):format(selectedKey, current, planCells[selectedKey] or "nothing"))
            if syncDropdown then
                syncing = true
                cellBee:Set(planCells[selectedKey] or NONE)
                syncing = false
            end
        else
            selectedLabel:Set("Press a cell to select it")
        end

        -- the loaded plan (Bee Counts) against the bees in the hive; the chosen comp's event bees are listed too
        local comp = selectedComp()
        local working = { bees = planCounts, manual = comp and comp.manual or nil }
        compList:Set(HiveComps.rows(working, evaluation.owned))
        local have, need = HiveComps.progress(working, evaluation.owned)
        compList:SetSummary(have, need)
        if comp then
            compNote:Set(comp.note)
            compSource:Set(("%s - %s, %s counts. Source: %s"):format(comp.color, comp.stage, comp.basis, comp.source))
        else
            compNote:Set("Choose a comp to load it as your plan. Nothing is built until you press Start Building.")
            compSource:Set(" ")
        end
        if next(planCounts) == nil then
            compStatus:Set("Nothing loaded yet")
        else
            local origin
            if comp and HiveComps.matches(comp, planCounts) then
                origin = "Loaded: " .. comp.name
            elseif comp then
                origin = "Loaded from " .. comp.name .. ", edited"
            else
                origin = "Your own counts"
            end
            local running = Config.get("hive.autobuild") == true and mode == HivePlan.MODE_COUNTS
            compStatus:Set(
                ("%s | %d of %d bees in place | %s%s"):format(
                    origin,
                    have,
                    need,
                    running and ("Auto Build: " .. HiveBuilder.status()) or "Auto Build is not building this",
                    mode ~= HivePlan.MODE_COUNTS and " (Plan Mode is Cell Pattern: Start Building switches it to Bee Counts)" or ""
                )
            )
        end

        local list = sortedCounts(planCounts)
        countsLabel:Set(#list > 0 and ("Counts: " .. table.concat(list, ", ")) or "Counts: none")

        local stats = GameModules.stats()
        local jelly = stats and type(stats.Eggs) == "table" and tonumber(stats.Eggs.RoyalJelly) or 0
        budgetLabel:Set(
            ("Royal Jelly: %d owned | used %d of %d"):format(
                jelly,
                tonumber(Config.get("hive.rjused")) or 0,
                tonumber(Config.get("hive.rjbudget")) or 0
            )
        )
        buildStatus:Set("Auto Build: " .. HiveBuilder.status())
    end

    for _, flag in ipairs({ "hive.planmode", "hive.plancells", "hive.plancounts", "hive.strict", "hive.rjused", "hive.comp", "hive.autobuild" }) do
        window.Maid:Give(Config.onChanged(flag, function()
            refresh()
        end))
    end
    tab:Loop("ui.hive", 1.5, refresh)

    return tab
end
