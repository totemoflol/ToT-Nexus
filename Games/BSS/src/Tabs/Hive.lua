--[[
    Tabs/Hive.lua
    The Hive tab (ToT Hub only): look at the hive, change it on the grid, load a comp, share the plan
    and let ToT Hub build it.

    Hive      the hive as it stands in the game (row 1 at the bottom). Press a cell to choose its bee:
              a change shows in yellow until the hive has it. Red = missing, green = as planned.
              "Start Building" switches Auto Build on (the same button stops it).
              "Edit On My Hive" does the same on the real hive (UI/HiveEditor; test build only for now).
    My Hives  the plan saved under a name, and loaded again
    Comps     ready-made hive compositions (Blue, Red, White, Mixed; Game/HiveComps). Choosing one only
              LOADS it into the grid: bees you already have keep their cells, the rest fill from the
              bottom up. Nothing is built. The list shows the plan's bees as have/need bars.
    Auto Build  Features/Hive/HiveBuilder: hatches Basic eggs into empty cells and uses Royal Jelly
              on cells until they hold what the plan wants, within a Royal Jelly budget. With Follow
              Exact Positions off (default) the plan only has to come out right in numbers inside its
              own cells (Tadpole, Precise, Precise, Precise: the Tadpole may sit in any of the four).
    Share     Export copies the plan as text, Import reads such text back.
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
local HiveEditor = require("UI/HiveEditor")
local HivePlans = require("Features/Hive/HivePlans")

return function(window)
    local tab = window:AddTab({ Name = "Hive", Split = true })
    local refresh -- defined below
    local hiveCells = HivePlans.hiveCells

    -- Hive ----------------------------------------------------------------------------------
    local hive = tab:AddSection("Hive")
    local statusLabel = hive:AddLabel({ Text = "Cells: -", Sub = true })

    if Beta.has("Hive Editor") then
        hive:AddButton({
            Text = "Edit On My Hive",
            Tooltip = "Shows the plan on your real hive: tap a cell there, then a bee from the list. Farming stops and your character waits at the hive until you press Done",
            Callback = function()
                local ok, why = HiveEditor.open(window)
                if not ok then
                    window:Notify("Hive", why, 3)
                end
            end,
        })
        hive:AddSwitch({
            Text = "Show Plan On My Hive",
            Flag = "hive.ghost",
            Tooltip = "The planned bees you do not have yet stand in your hive as see-through pictures. Only you see them",
        })
    end

    local grid = HiveGrid.new(hive, {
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
    hive:AddLabel({ Text = "Tap a cell to change it. Yellow: your change. Red: missing. Green: done", Sub = true })

    local startButton = hive:AddButton({
        Text = "Start Building",
        Kind = "primary",
        Tooltip = "Builds the grid with Auto Build (press again to stop): it hatches Basic eggs into empty cells and uses Royal Jelly within your budget. Set a Royal Jelly Budget under Auto Build, or it only hatches eggs. Event bees cannot be rolled. Bees of the rarity chosen in Protect Bees From and above are never replaced",
        Callback = function()
            window:Notify("Hive", HivePlans.build(not HivePlans.building()), 5)
        end,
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

    -- My Hives (right) -----------------------------------------------------------------------
    local mine = tab:AddSection("My Hives", true)
    local mineBox = mine:AddDropdown({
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
    local mineNote = mine:AddLabel({ Text = " ", Sub = true })
    local nameBox
    nameBox = mine:AddTextbox({
        Text = "Save As",
        Wide = true,
        Placeholder = "Name, then Enter",
        Tooltip = "Saves the plan on the grid under a name. The same name again replaces it. Saved hives can also be used in the steps of your route (Progression)",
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
    local deleteButton = mine:AddButton({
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

    -- Comps (right) --------------------------------------------------------------------------
    local comps = tab:AddSection("Comps", true)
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
    comps:AddDropdown({
        Text = "Comp",
        Flag = "hive.comp",
        Options = HiveComps.names(),
        Wide = true,
        Callback = loadComp,
        Tooltip = "Ready-made hive compositions from community guides, by colour and stage. Choosing one loads it into the grid and starts nothing. Counts marked sourced are the guide's; own mix means the guides name the bees but give no counts",
    })
    local compNote = comps:AddLabel({ Text = " ", Sub = true })
    local compList = CompList.new(comps)
    local compButtons = comps:AddRow()
    compButtons:AddButton({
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
    compButtons:AddButton({
        Text = "About",
        Tooltip = "What the chosen comp is for and where its numbers come from",
        Callback = function()
            local comp = selectedComp()
            window:Notify("Hive", comp and (comp.note .. " Source: " .. comp.source) or "Choose a comp first", comp and 15 or 3)
        end,
    })

    -- Auto Build (right, closed) ---------------------------------------------------------------
    local build = tab:AddSection("Auto Build", true, true)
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
        Text = "Follow Exact Positions",
        Flag = "hive.strict",
        Tooltip = "On: every planned cell must hold exactly its own bee. Off (default): the plan only has to come out right in numbers inside its own cells, so Precise, Precise, Precise, Tadpole is met by a Tadpole in any one of those four cells and Precise in the rest. Cells the plan does not mention are never touched",
    })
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
        Wide = true,
        Tooltip = "Bees of this rarity or higher are never replaced by Royal Jelly (default Epic: Epic, Legendary and Mythic bees stay). Gifted bees and bees this version does not know (event bees) are never replaced either. Nothing = any non-gifted bee may be replaced. Lower it when a planned cell holds a bee you are happy to lose",
    })
    build:AddButton({
        Text = "Reset Royal Jelly Used",
        Tooltip = "Sets the used count back to 0, so the budget starts again",
        Callback = function()
            HiveBuilder.resetUsed()
        end,
    })

    -- Share (right, closed) ----------------------------------------------------------------------
    local share = tab:AddSection("Share", true, true)
    local importBox
    share:AddButton({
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
            Config.set("hive.strict", strictPlan == true)
            HivePlans.set(mode == HivePlan.MODE_COUNTS and HivePlan.layout(counts, hiveCells()) or cells)
            importBox:Set("")
            window:Notify("Hive", "Plan imported" .. (notes and (" (" .. notes .. ")") or ""), 4)
        end,
    })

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
        local name, same = HivePlans.loaded()
        local any = #HivePlans.names() > 0
        mine:SetShown(mineBox.Frame, any)
        mine:SetShown(deleteButton.Frame, name ~= nil)
        mineNote:Set(name and (same and "This is the plan on the grid" or "Changed since. Save it again under the same name to keep that")
            or any and "Choose one, or save the plan on the grid" or "Build a plan on the grid, then save it here")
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
        if comp then
            compNote:Set(("%s %s, %s counts%s"):format(comp.stage, comp.color, comp.basis, HiveComps.matches(comp, counts) and "" or " (changed)"))
        else
            compNote:Set("Choosing a comp fills the grid. Nothing is built yet")
        end

        local jelly = GameModules.itemCount("RoyalJelly")
        budgetLabel:Set(
            ("Royal Jelly: %d owned | used %d of %d"):format(
                jelly,
                tonumber(Config.get("hive.rjused")) or 0,
                tonumber(Config.get("hive.rjbudget")) or 0
            )
        )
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
