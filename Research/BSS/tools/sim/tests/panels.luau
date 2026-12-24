-- Every mini window: opened, checked and closed again. (What is in them: the test `settings`.)
-- PICTURES = true also takes a picture of each (run.py --pictures). PART / PARTS: a share of the tabs (0 of 4 ...).
SIM.layoutEvery = 0
SIM.w.stats.WindShrine = { WindyFavor = 1234 }
SIM.boot()
SIM.run(4)
SIM.layoutEvery = 1
local config = SIM.settings("ui.animations=false;ui.theme=" .. (THEME or "ToT"))
local window = SIM.window()

local function visible(object)
    while object and object:IsA("GuiObject") do
        if not object.Visible then
            return false
        end
        object = object.Parent
    end
    return true
end
-- texts that do not fit their label, and whatever sticks out at the sides
local function badly(root, left, right)
    local list = {}
    for _, object in ipairs(root:GetDescendants()) do
        if object:IsA("GuiObject") and visible(object) then
            if object:IsA("TextLabel") and object.Text ~= "" and object.TextTransparency < 1 and not object.TextWrapped
                and object.TextBounds.X > object.AbsoluteSize.X + 1 and object.Parent.Name ~= "List" and object.Parent.Name ~= "Row" then
                table.insert(list, "cut off: " .. object.Text)
            end
            if object.AbsoluteSize.X > 0 and (object.AbsolutePosition.X < left - 1 or object.AbsolutePosition.X + object.AbsoluteSize.X > right + 1)
                and object.Name ~= "Info" and object.Name ~= "Open" and object.Name ~= "Edge" then
                table.insert(list, "sticks out: " .. object.Name .. " " .. (object:IsA("TextLabel") and object.Text or ""))
            end
        end
    end
    return list
end

local seen, count, tallest = {}, 0, 0
local Order, whole = {}, PART == nil
for index, entry in ipairs(SIM.require("Tabs/Order")) do
    if whole or index % PARTS == PART then
        table.insert(Order, entry)
    end
end
local again = true
while again do -- a mini window may have others in it: they are there once it was built
    again = false
    for _, entry in ipairs(Order) do
        for _, panel in ipairs(SIM.panels(entry.Name)) do
            if not seen[panel] and not panel.Options.Unlisted then
                seen[panel], again = true, true
                local errors, logs = #ERRORS, #LOGS
                SIM.panel(entry.Name, panel.Title)
                local name = table.concat(panel:Path(), " > ")
                local frame = panel.Frame
                SIM.run(0.3, 1 / 15)
                count += 1
                local problems = badly(frame, frame.AbsolutePosition.X, frame.AbsolutePosition.X + frame.AbsoluteSize.X)
                if #ERRORS > errors then
                    table.insert(problems, #ERRORS - errors .. " errors")
                end
                for index = logs + 1, #LOGS do
                    if LOGS[index].text:find("[Error]", 1, true) or LOGS[index].text:find("[Warn", 1, true) then
                        table.insert(problems, LOGS[index].text)
                    end
                end
                if not (window.OverlayPanel == frame and visible(frame)) then
                    table.insert(problems, "it is not open")
                end
                if frame.AbsoluteSize.Y > window.Main.AbsoluteSize.Y * 0.91 then
                    table.insert(problems, "taller than the window")
                end
                tallest = math.max(tallest, frame.AbsoluteSize.Y)
                if panel.Scroll.AbsoluteCanvasSize.Y > panel.Scroll.AbsoluteSize.Y + 1 then
                    SIM.print("scrolls", name, math.floor(panel.Scroll.AbsoluteCanvasSize.Y - panel.Scroll.AbsoluteSize.Y))
                end
                if #problems > 0 then
                    SIM.print("FAIL", name .. ": " .. table.concat(problems, " | "):sub(1, 600))
                end
                if PICTURES then
                    SIM.snap("panel-" .. name:gsub("%W+", "-"))
                end
                -- its cross
                SIM.press(SIM.named(frame, "Close"))
                SIM.run(0.2, 1 / 15)
                if panel.IsOpen then
                    SIM.print("FAIL", name .. ": the cross does not close it")
                end
                window:CloseOverlays()
            end
        end
    end
end
SIM.print(count .. " mini windows, the tallest " .. math.floor(tallest) .. " px")
SIM.check("there are some", count > (whole and 60 or 3))

-- the tabs themselves
for _, entry in ipairs(Order) do
    local tab = window.TabsByName[entry.Name]
    tab:Select()
    SIM.run(0.5, 1 / 15)
    local main = window.Main
    local problems = badly(tab.Frame, main.AbsolutePosition.X, main.AbsolutePosition.X + main.AbsoluteSize.X)
    SIM.check("nothing cut off in " .. tab.Title .. " " .. table.concat(problems, " | "):sub(1, 400), #problems == 0)
end

-- the steps of a route: one mini window for each kind, opened from its row
if window.TabsByName.Progression and (whole or table.find(Order, SIM.require("Tabs/Order")[5])) then
    local kinds = { "Purchase", "Hive", "Field", "Bees", "Codes" }
    local Route = SIM.require("Features/Progression/Route")
    config.set("progression.route", { Route.newStep("Purchase"), Route.newStep("Hive"), Route.newStep("Field"), Route.newStep("Bees"), Route.newStep("Codes") })
    local route = SIM.panel("Progression", "Your Route").Frame
    for index, kind in ipairs(kinds) do
        for _, row in ipairs(route:GetDescendants()) do
            if row.Name == "Row" and row:IsA("TextButton") and row.LayoutOrder == index then
                SIM.press(row)
                break
            end
        end
        SIM.run(1)
        local frame = window.OverlayPanel
        local problems = badly(frame, frame.AbsolutePosition.X, frame.AbsolutePosition.X + frame.AbsoluteSize.X)
        SIM.check("a step: " .. Route.kindName(kind) .. " " .. table.concat(problems, " | "), frame.Title.Text == Route.kindName(kind) and #problems == 0)
        window:CloseOverlay()
        SIM.run(0.3)
    end
    window:CloseOverlays()
end

SIM.report()
