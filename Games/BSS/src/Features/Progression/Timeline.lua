--[[
    Features/Progression/Timeline.lua
    The route as one list of tasks for View Progress (Progression tab): what is done, what is being
    worked on, the next few, and the goals that go on beside the shopping (bees, hives).

        local view = Timeline.build()
        view.Rows      { { Text, Note, State = "done" / "now" / "next" / "head" }, ... }
        view.Done, view.Left    how many tasks

    Done: first what was there already, in the order of the route, then what Auto Progression
    bought, oldest first. To do: in the order it goes about it (AutoProgression.order). It asks the
    game's modules: call it from a loop or a press, never while the tabs are built.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Util = require("Core/Util")
local Data = require("Game/Data")
local Hive = require("Game/Hive")
local AutoProgression = require("Features/Progression/AutoProgression")
local Route = require("Features/Progression/Route")

local Timeline = {}

local NEXT = 8 -- tasks shown after the current one
local NOTES = { better = "have better", skipped = "skipped" }

local function itemName(item)
    return (string.gsub(Data.itemLabel(item), "(%l)Bee$", "%1 Bee"))
end

local function ago(at)
    local seconds = math.max(os.time() - (tonumber(at) or 0), 0)
    if seconds < 60 then
        return "just now"
    elseif seconds < 3600 then
        return ("%dm ago"):format(seconds // 60)
    elseif seconds < 86400 then
        return ("%dh ago"):format(seconds // 3600)
    end
    return ("%dd ago"):format(seconds // 86400)
end

local function priceText(item)
    local price = AutoProgression.itemPrice(item)
    if not price then
        return ""
    end
    local honey = price.honey > 0 and Util.formatNumber(price.honey) .. " honey" or nil
    return #price.materials == 0 and (honey or "") or honey and honey .. " + materials" or "materials"
end

local function fromBees(step)
    local bees = tonumber(step.Bees) or 0
    return Hive.beeCount() < bees and ("from %d bees"):format(bees) or nil
end

function Timeline.build()
    local route, working = AutoProgression.route(), AutoProgression.goal()
    local done, open, beside = {}, {}, {}
    local seen = {} -- item -> true: listed once, also when two steps name it
    local stillOpen = {} -- item names not owned now (a planter bought before and used up since)
    local now = nil -- the entry being worked on
    local _, stageIndex = Route.stageFor(route, Hive.beeCount())
    local nextStage, beeGoal = nil, nil

    local bought = {}
    for _, entry in ipairs(AutoProgression.bought()) do
        bought[entry.name] = entry
    end

    for index, step in ipairs(route) do
        local mine = working ~= nil and working.step == index
        if step.Type == "Purchase" then
            for _, item in ipairs(Route.dataList(step.Data)) do
                if not seen[item] then
                    seen[item] = true
                    local state = AutoProgression.itemState(item)
                    if state == "open" then
                        stillOpen[item] = true
                        local entry = { Text = itemName(item), Item = item, Wait = fromBees(step) }
                        table.insert(open, entry)
                        if mine and (working.item == item or working.item == nil and not now) then
                            now = entry
                        end
                    elseif state == "skipped" then
                        table.insert(done, { Text = itemName(item), Note = NOTES.skipped, State = "next" })
                    elseif not (state == "owned" and bought[item]) then -- else it comes with the bought ones
                        table.insert(done, { Text = itemName(item), Note = NOTES[state] or "", State = "done" })
                    end
                end
            end
        elseif step.Type == "Codes" then
            local note, finished = AutoProgression.stepState(step)
            if finished then
                table.insert(done, { Text = Route.label(step), Note = "", State = "done" })
            elseif not step.Group and #Route.dataList(step.Data) > 0 then
                local entry = { Text = Route.label(step), Note = note, Wait = fromBees(step) }
                table.insert(open, entry)
                now = mine and entry or now
            end
        elseif step.Type == "Bees" then
            local note, finished = AutoProgression.stepState(step)
            if finished then
                table.insert(done, { Text = Route.label(step), Note = "", State = "done" })
            elseif not beeGoal then
                beeGoal = { Text = Route.label(step), Note = note }
                table.insert(beside, beeGoal)
                now = mine and beeGoal or now
            end
        elseif step.Type == "Hive" then
            -- the stage being built and the one after it; earlier ones were replaced by it
            local note, finished = AutoProgression.stepState(step)
            if index == stageIndex and finished then
                table.insert(done, { Text = "Hive: " .. tostring(step.Data), Note = "", State = "done" })
            elseif index == stageIndex then
                table.insert(beside, { Text = "Hive: " .. tostring(step.Data), Note = note })
            elseif (tonumber(step.Bees) or 0) > Hive.beeCount() and not nextStage then
                nextStage = true
                table.insert(beside, { Text = "Hive: " .. tostring(step.Data), Note = note })
            end
        end
    end

    for _, entry in ipairs(AutoProgression.bought()) do
        if not stillOpen[entry.name] then
            table.insert(done, { Text = itemName(entry.name), Note = ago(entry.at), State = "done" })
        end
    end

    -- codes first, then the items as they are gone about; what no shop sells comes last
    local places = AutoProgression.order()
    for index, entry in ipairs(open) do
        entry.Place = entry.Item and (places[entry.Item] or 1000 + index) or entry.Wait and 2000 + index or index / 1000
    end
    table.sort(open, function(a, b)
        return a.Place < b.Place
    end)

    -- switched off, or between two passes: the first one open is what comes now
    now = now or open[1] or beside[1]
    for _, entry in ipairs(open) do -- cheaper than what is worked on, but passed over: why
        local lacks = entry.Item and now.Place and entry.Place < now.Place and AutoProgression.outOfReach(entry.Item)
        entry.Note = lacks and ("can't get %s yet"):format(lacks) or entry.Note
    end
    local rows, finished = done, 0
    for _, row in ipairs(done) do
        finished += row.State == "done" and 1 or 0
    end
    local function add(entry, state)
        table.insert(rows, {
            Text = entry.Text,
            Note = entry.Wait or entry.Note or entry.Item and priceText(entry.Item) or "",
            State = state,
        })
    end
    if now then
        add(now, "now")
    end
    local shown, more = 0, 0
    for _, entry in ipairs(open) do
        if entry ~= now then
            if shown < NEXT then
                shown += 1
                add(entry, "next")
            else
                more += 1
            end
        end
    end
    if more > 0 then
        table.insert(rows, { Text = ("and %d more after that"):format(more), Note = "", State = "next" })
    end
    local headed = false
    for _, entry in ipairs(beside) do
        if entry ~= now then
            if not headed then
                headed = true
                table.insert(rows, { Text = "At the same time", Note = "", State = "head" })
            end
            add(entry, "next")
        end
    end
    return { Rows = rows, Done = finished, Left = #open + #beside }
end

return Timeline
