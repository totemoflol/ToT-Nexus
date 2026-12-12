--!nonstrict
--=============================================================================
-- Integration scenarios: genuine Atlas factories wired together the way the
-- readable callers wire them (harness wiring, not Atlas code).
--
-- Each scenario takes a backend (a table name -> factory with the editable
-- calling convention: editable/atlas-factories.lua or harness/native-backend
-- .lua) and a context (Cell constructor, Roblox doubles, Atlas doubles). It
-- returns a list of trace lines describing observable state after each step,
-- so the same scenario can be compared between backends.
--
-- Provenance of each piece of wiring is stated inline:
--   TRANSCRIBED  copied from a lifted handler in pass5-loadspread.lua.txt
--                (line numbers given); the factory calls and argument order
--                are exactly the handler's.
--   ASSUMED      no readable source wires this; the harness picks the event
--                the factory's signature implies. Marked so it is never
--                mistaken for Atlas behaviour.
--   STAND-IN     an object the missing source would create; the harness
--                supplies a recording double with the shape the factory uses.
--=============================================================================

local Integration = {}

-------------------------------------------------------------------------------
-- Deterministic description of state
-------------------------------------------------------------------------------

local function describe(ctx, v, depth)
    depth = depth or 0
    local t = type(v)
    if t == "string" then
        return string.format("%q", v)
    elseif t == "function" then
        return "fn"
    elseif t ~= "table" then
        return tostring(v)
    end
    if ctx.Roblox.Instance.isInstance(v) then
        return "<" .. v:GetFullName() .. ">"
    end
    if rawget(v, "__stub") then
        local parts = {}
        for i = 1, #v do
            parts[i] = describe(ctx, v[i], depth + 1)
        end
        return v.__stub .. "(" .. table.concat(parts, ",") .. ")"
    end
    if getmetatable(v) == ctx.Cell then
        return "Cell(" .. describe(ctx, v.value, depth + 1) .. ")"
    end
    if depth > 4 then
        return "{...}"
    end
    local keys = {}
    for k in pairs(v) do
        table.insert(keys, k)
    end
    table.sort(keys, function(a, b)
        return describe(ctx, a, 9) < describe(ctx, b, 9)
    end)
    local parts = {}
    for _, k in ipairs(keys) do
        table.insert(parts, "[" .. describe(ctx, k, depth + 1) .. "]=" .. describe(ctx, v[k], depth + 1))
    end
    return "{" .. table.concat(parts, ",") .. "}"
end
Integration.describe = describe

local function childNames(container)
    local names = {}
    for _, c in ipairs(container:GetChildren()) do
        table.insert(names, c.Name)
    end
    return "[" .. table.concat(names, ",") .. "]"
end

local function tweensSince(ctx, tweenService, from)
    local out = {}
    for i = from + 1, #tweenService.log do
        local e = tweenService.log[i]
        local goal = {}
        for k, v in pairs(e.goal) do
            table.insert(goal, k .. "=" .. tostring(v))
        end
        table.sort(goal)
        table.insert(out, e.instance.Name .. ":" .. table.concat(goal, ","))
    end
    return "{" .. table.concat(out, "; ") .. "}"
end

-------------------------------------------------------------------------------
-- 1. Tab bar (handler 236)
-------------------------------------------------------------------------------
-- TRANSCRIBED from pass5-loadspread.lua.txt:43332-43342 (one call of handler
-- 236 per tab). u4/u6/u7 are handler upvalues shared by every tab, hence
-- Cells; u5 is TweenService, u8 the content container, u3 the split-view
-- flag, scratchVal3 "this tab has a second pane", scratchVal9 that pane.
-- K_h117 (the MouseEnter closure) is atlasCreateHoverHighlightHandler: same
-- native template [69].
function Integration.tabBar(B, ctx, splitView)
    local Instance, TweenInfo, Enum = ctx.Roblox.Instance, ctx.Roblox.TweenInfo, ctx.Roblox.Enum
    local tweenService = ctx.world.services.TweenService
    local trace = {}
    local container = Instance.make("Frame", { Name = "Tabs" }) -- u8
    local selectedTabButton = ctx.Cell.new(nil) -- u4
    local currentTabContent = ctx.Cell.new(nil) -- u6
    local selectedSecondPane = ctx.Cell.new(nil) -- u7
    local buttons = {}
    for i, spec in ipairs({ { "Farming", false }, { "Combat", true }, { "Misc", false } }) do
        local name, hasSecond = spec[1], spec[2]
        local button = Instance.make("TextButton", { Name = name .. "Button", BackgroundTransparency = 0.96 })
        local content = Instance.make("ScrollingFrame", { Name = name })
        local second = (splitView and hasSecond) and Instance.make("ScrollingFrame", { Name = name .. "2" }) or nil
        button.MouseEnter:Connect(B.atlasCreateHoverHighlightHandler(selectedTabButton, button, tweenService))
        button.MouseLeave:Connect(B.atlasCreateHoverFadeHandler(selectedTabButton, button, tweenService))
        button.MouseButton1Click:Connect(B.atlasSwitchSelectedTab(currentTabContent, selectedTabButton, button,
            selectedSecondPane, tweenService, content, container, splitView, hasSecond, second))
        if i == 1 then -- `if scratchVal4 then` (first tab)
            tweenService:Create(button, TweenInfo.new(0.15, Enum.EasingStyle.Linear, Enum.EasingDirection.In),
                { BackgroundTransparency = 0.85 }):Play()
            content.Parent = container
            selectedTabButton.value = button
            currentTabContent.value = content
        end
        buttons[name] = button
    end

    local function step(label, fire, before)
        before = before or #tweenService.log
        if fire then
            fire()
        end
        table.insert(trace, string.format("%s: shown=%s selected=%s tweens=%s", label, childNames(container),
            selectedTabButton.value and selectedTabButton.value.Name or "nil", tweensSince(ctx, tweenService, before)))
    end
    step("init", nil, 0)
    step("hover Combat", function() buttons.Combat.MouseEnter:Fire() end)
    step("leave Combat", function() buttons.Combat.MouseLeave:Fire() end)
    step("click Combat", function() buttons.Combat.MouseButton1Click:Fire() end)
    step("hover Combat (selected)", function() buttons.Combat.MouseEnter:Fire() end)
    step("leave Combat (selected)", function() buttons.Combat.MouseLeave:Fire() end)
    step("click Misc", function() buttons.Misc.MouseButton1Click:Fire() end)
    step("click Misc again", function() buttons.Misc.MouseButton1Click:Fire() end)
    step("click Farming", function() buttons.Farming.MouseButton1Click:Fire() end)
    table.insert(trace, "second pane cell=" .. describe(ctx, selectedSecondPane.value))
    return trace
end

-------------------------------------------------------------------------------
-- 2. Window drag, resize and slider drag (shared drag registry)
-------------------------------------------------------------------------------
-- TRANSCRIBED: slider registration, pass5-loadspread.lua.txt:42815 / 43151:
--   <sliderButton>.MouseButton1Down:Connect(atlasRegisterSliderTarget(u6, updater))
-- ASSUMED: which events call atlasBeginFrameDrag / atlasBeginPrimaryResize /
--   atlasBeginSecondaryResize / atlasHandleDragInputChanged. No readable code
--   connects InputBegan / InputChanged / InputEnded; the factories' input
--   arguments and Enum.UserInputType checks imply InputBegan and
--   UserInputService.InputChanged.
-- MISSING: the code that ENDS a drag (clears the registry). The harness
--   clears dragRegistry between gestures and says so in the trace.
-- STAND-IN: the slider updater (a native closure, template
--   "188:174:42:31:182:187:157:154:24655", is not an editable factory); here
--   a recorder of the inputs it receives.
function Integration.windowDrag(B, ctx)
    local R = ctx.Roblox
    local V2, UDim2 = R.Vector2.new, R.UDim2.new
    local UIT = R.Enum.UserInputType
    local trace = {}
    local registry = ctx.Cell.new(nil)
    local primarySize = ctx.Cell.new(V2(500, 300))
    local secondarySize = ctx.Cell.new(V2(250, 300))
    local main = R.Instance.make("Frame", { Name = "Main", Position = UDim2(0.5, -250, 0.5, -150), AbsolutePosition = V2(100, 100) })
    local second = R.Instance.make("Frame", { Name = "Second", AbsolutePosition = V2(620, 100) })
    local resizeHandle = R.Instance.make("TextButton", { Name = "Resize" })
    local resize2Handle = R.Instance.make("TextButton", { Name = "Resize2" })
    local sliderButton = R.Instance.make("TextButton", { Name = "SliderButton" })
    local inputChanged = R.Signal.new("UserInputService.InputChanged")
    local sliderInputs = {}
    local function sliderUpdater(input)
        table.insert(sliderInputs, input.Position.X)
    end

    main.InputBegan:Connect(B.atlasBeginFrameDrag(registry, main))
    resizeHandle.InputBegan:Connect(B.atlasBeginPrimaryResize(registry, main))
    resize2Handle.InputBegan:Connect(B.atlasBeginSecondaryResize(registry, second))
    sliderButton.MouseButton1Down:Connect(B.atlasRegisterSliderDragTarget(registry, sliderUpdater))
    inputChanged:Connect(B.atlasHandleDragInputChanged(registry, V2(400, 250), V2(200, 250), primarySize, secondarySize))

    local function input(kind, x, y)
        return { UserInputType = UIT[kind], Position = V2(x, y) }
    end
    local function snap(label)
        local entries = 0
        for _ in pairs(registry.value or {}) do
            entries += 1
        end
        table.insert(trace, string.format("%s: registry=%d main.Pos=%s main.Size=%s second.Size=%s primary=%s secondary=%s slider=%s",
            label, entries, describe(ctx, main.Position), describe(ctx, rawget(R.Instance.properties(main), "Size")),
            describe(ctx, rawget(R.Instance.properties(second), "Size")), describe(ctx, primarySize.value),
            describe(ctx, secondarySize.value), table.concat(sliderInputs, ",")))
    end
    local function endGesture()
        registry.value = nil -- harness: stands in for the missing drag-end code
    end

    main.InputBegan:Fire(input("Keyboard", 0, 0))
    snap("keyboard on frame (ignored)")
    main.InputBegan:Fire(input("MouseButton1", 150, 110))
    inputChanged:Fire(input("MouseMovement", 170, 135))
    snap("drag frame by (20,25)")
    inputChanged:Fire(input("Keyboard", 900, 900))
    snap("keyboard move (ignored)")
    endGesture()
    resizeHandle.InputBegan:Fire(input("MouseButton1", 600, 400))
    inputChanged:Fire(input("MouseMovement", 650, 380))
    snap("resize primary to (550,280)")
    inputChanged:Fire(input("MouseMovement", 300, 380))
    snap("resize primary below min width")
    inputChanged:Fire(input("MouseMovement", 300, 200))
    snap("resize primary below both mins")
    endGesture()
    resize2Handle.InputBegan:Fire(input("Touch", 870, 400))
    inputChanged:Fire(input("Touch", 900, 300))
    snap("touch-resize secondary")
    endGesture()
    sliderButton.MouseButton1Down:Fire()
    inputChanged:Fire(input("MouseMovement", 42, 0))
    inputChanged:Fire(input("Touch", 57, 0))
    snap("slider drag")
    return trace
end

-------------------------------------------------------------------------------
-- 3. Option records shared by several controls (handler 235)
-------------------------------------------------------------------------------
-- TRANSCRIBED from handler 235 (pass5-loadspread.lua.txt:42797, 42867,
-- 42989): each control of one option gets the same record Cell
-- (scratchVal14), the shared options table (scratchVal11), the option name
-- (handlerInput13) and the refresh callback (u4). Note the argument order
-- differs between factories exactly as at those call sites.
-- STAND-IN: refresh (u4, missing) counts calls; checkmarks are TextButtons.
function Integration.optionRecords(B, ctx, optionName)
    local Instance = ctx.Roblox.Instance
    local trace = {}
    local optionsTable = {}
    local record = ctx.Cell.new(nil)
    local refreshes = 0
    local function refresh()
        refreshes += 1
    end
    local modeCheck = Instance.make("TextButton", { Name = "Mode", Text = "" })
    local flagCheck = Instance.make("TextButton", { Name = "Flag", Text = "" })
    local advCheck = Instance.make("TextButton", { Name = "Advanced", Text = "" })
    local modeToggle = B.atlasCreateModeToggle(ctx.Cell.new(false), modeCheck, record, optionsTable, optionName, refresh)
    local flagToggle = B.atlasCreateOptionFlagToggle(ctx.Cell.new(false), flagCheck, record, optionName, optionsTable, refresh)
    local advToggle = B.atlasCreateAdvancedOptionToggle(ctx.Cell.new(false), advCheck, record, optionsTable, optionName, refresh)
    local function snap(label)
        table.insert(trace, string.format("%s: options=%s record-is-entry=%s checks=%q,%q,%q refreshes=%d", label,
            describe(ctx, optionsTable), tostring(record.value ~= nil and record.value == optionsTable[optionName]),
            modeCheck.Text, flagCheck.Text, advCheck.Text, refreshes))
    end
    snap("init")
    flagToggle()
    snap("flag on (creates record)")
    modeToggle()
    snap("mode on")
    advToggle()
    snap("advanced on")
    flagToggle()
    snap("flag off")
    return trace
end

-- Multi-select list of one option (sub-selection set in record slot 3).
-- The call sites of the multi-select factories are inside prototypes that
-- are not readable; the argument roles come from the shared native template
-- upvalue layout. ASSUMED: one record Cell per option, shared as above.
function Integration.multiSelect(B, ctx, optionName)
    local Instance = ctx.Roblox.Instance
    local trace = {}
    local optionsTable, selection = {}, {}
    local record, sub = ctx.Cell.new(nil), ctx.Cell.new(nil)
    local refreshes = 0
    local items = {}
    for _, item in ipairs({ "Sunflower", "Dandelion" }) do
        local button = Instance.make("TextButton", { Name = item, Text = "   " .. item })
        items[item] = { button, B.atlasCreateMultiSelectToggleSlot3(selection, item, button, record, optionName, optionsTable, sub, function()
            refreshes += 1
        end) }
    end
    local function snap(label)
        table.insert(trace, string.format("%s: selection=%s options=%s sub-is-slot3=%s texts=%q,%q refreshes=%d", label,
            describe(ctx, selection), describe(ctx, optionsTable), tostring(record.value ~= nil and sub.value == record.value[3]),
            items.Sunflower[1].Text, items.Dandelion[1].Text, refreshes))
    end
    items.Sunflower[2]()
    snap("pick Sunflower")
    items.Dandelion[2]()
    snap("pick Dandelion")
    items.Sunflower[2]()
    snap("unpick Sunflower")
    return trace
end

-------------------------------------------------------------------------------
-- 4. Workspace trackers driven through the task manager
-------------------------------------------------------------------------------
-- TRANSCRIBED from handler 211 "RBC mob lists" (pass5-loadspread.lua.txt:
-- 39112-39169): category map, Add("rbcmobs"/"rbcmobs2", connections),
-- initial scan of workspace children, Cancel on disable. u1 = task manager,
-- u2 = tracked sets, u3 = config.
-- STAND-IN: task manager (ctx.doubles.taskManager, contract in
-- harness/atlas-doubles.lua) and the tracked-set table (created by missing
-- code; the factories need one subtable per category).
function Integration.rbcMobTracking(B, ctx)
    local Instance, workspace = ctx.Roblox.Instance, ctx.world.workspace
    local u1, u3 = ctx.doubles.taskManager, { rbc = { enabled = false }, beesmas = { roboparty = false } }
    local u2 = {}
    for _, cat in ipairs({ "goldcogs", "cogturrets", "partymech", "partycog", "partycogturret", "partymegamech", "megamech", "mech", "cogs" }) do
        u2[cat] = {}
    end
    local function handler211(handlerInput1)
        if handlerInput1 then
            if u1:Get("rbcmobs") then
                if not handlerInput1 and not u3.rbc.enabled and not u3.beesmas.roboparty then
                    u1:Cancel("rbcmobs")
                    u1:Cancel("rbcmobs2")
                end
            else
                local scratchTable2 = {}
                scratchTable2["Gold Cogmower"] = "goldcogs"
                scratchTable2.Cogturret = "cogturrets"
                scratchTable2["Party Mechsquito"] = "partymech"
                scratchTable2["Party Cogmower"] = "partycog"
                scratchTable2["Party Cogturret"] = "partycogturret"
                scratchTable2["Party Mega Mechsquito"] = "partymegamech"
                scratchTable2["Mega Mechsquito"] = "megamech"
                scratchTable2.Mechsquito = "mech"
                scratchTable2.Cogmower = "cogs"
                u1:Add("rbcmobs", workspace.ChildAdded:Connect((B.atlasTrackInstanceByDisplayName(scratchTable2, u2))))
                u1:Add("rbcmobs2", workspace.ChildRemoved:Connect((B.atlasUntrackInstanceByDisplayName(scratchTable2, u2))))
                for _, value96 in ipairs(workspace:GetChildren()) do
                    local scratchVal3 = scratchTable2[value96.Name]
                    if scratchVal3 then
                        u2[scratchVal3][value96] = true
                    end
                end
            end
        else
            if not u3.rbc.enabled and not u3.beesmas.roboparty then
                u1:Cancel("rbcmobs")
                u1:Cancel("rbcmobs2")
            end
        end
    end

    local trace = {}
    local function snap(label)
        local parts = {}
        for _, cat in ipairs({ "mech", "cogs", "goldcogs" }) do
            local names = {}
            for inst in pairs(u2[cat]) do
                table.insert(names, inst.Name)
            end
            table.sort(names)
            table.insert(parts, cat .. "=" .. table.concat(names, "+"))
        end
        table.insert(trace, label .. ": " .. table.concat(parts, " ") .. " tasks=" .. table.concat(u1.log, ","))
        table.clear(u1.log)
    end
    Instance.make("Model", { Name = "Mechsquito", Parent = workspace })
    Instance.make("Model", { Name = "Tree", Parent = workspace })
    handler211(true)
    snap("enable (initial scan)")
    local gold = Instance.make("Model", { Name = "Gold Cogmower" })
    gold.Parent = workspace
    snap("Gold Cogmower spawns")
    gold:Destroy()
    snap("Gold Cogmower removed")
    handler211(true)
    snap("enable again (already running)")
    handler211(false)
    snap("disable")
    Instance.make("Model", { Name = "Cogmower", Parent = workspace })
    snap("Cogmower spawns after disable")
    return trace
end

-- Sprout tracking: atlasTrackSprouts is a self-contained toggle callback.
-- Its caller is not readable (ASSUMED: called with the toggle's new value).
function Integration.sproutTracking(B, ctx)
    local Instance, workspace = ctx.Roblox.Instance, ctx.world.workspace
    local manager = ctx.doubles.taskManager
    local trackedSets = { sprouts = {} } -- STAND-IN shape
    local folder = Instance.make("Folder", { Name = "Sprouts", Parent = workspace })
    Instance.make("Model", { Name = "Sprout", Parent = folder })
    Instance.make("Model", { Name = "Rock", Parent = folder })
    local toggle = B.atlasTrackSprouts(manager, trackedSets)
    local trace = {}
    local function snap(label)
        local n = 0
        for _ in pairs(trackedSets.sprouts) do
            n += 1
        end
        table.insert(trace, label .. ": tracked=" .. n .. " tasks=" .. table.concat(manager.log, ","))
        table.clear(manager.log)
    end
    toggle(true)
    snap("enable")
    local late = Instance.make("Model", { Name = "Sprout" })
    late.Parent = folder
    snap("sprout added")
    late:Destroy()
    snap("sprout removed")
    toggle(false)
    snap("disable")
    Instance.make("Model", { Name = "Sprout", Parent = folder })
    snap("sprout added after disable")
    return trace
end

-------------------------------------------------------------------------------
-- 5. Cancel the move-to task (handler 190)
-------------------------------------------------------------------------------
-- TRANSCRIBED from pass5-loadspread.lua.txt:37206 (handler 190): the closure
-- is passed as a callback; scratchVal3 is the shared "move finished" flag
-- and u3 the task manager. The flag write is the statement the decompiler
-- dropped (restored by the v915 patch, see CHANGELOG).
function Integration.cancelMoveTo(B, ctx)
    local manager = ctx.doubles.taskManager
    local signal = ctx.Roblox.Signal.new("MoveToFinished")
    local finished = ctx.Cell.new(false)
    manager:Add("movetofinished", signal:Connect(function() end))
    table.clear(manager.log)
    B.atlasCancelMoveToFinishedTask(finished, manager)()
    return {
        "finished=" .. tostring(finished.value),
        "tasks=" .. table.concat(manager.log, ","),
        "registered=" .. tostring(manager.tasks.movetofinished ~= nil),
        "connections=" .. signal:ConnectedCount(),
    }
end

-------------------------------------------------------------------------------
-- 6. Section API (handler 236)
-------------------------------------------------------------------------------
-- TRANSCRIBED from pass5-loadspread.lua.txt:43386-43387 and 44565:
--   section.AddHorizontalAlignment = atlasCloneAndParentGuiElement(u1, Box4)
--   section.AddLabel = atlasCreateTextLabel(u1, Box4, u10, scratchVal6)
--   section.AddModal = atlasAddModalButton(u10, scratchVal6, u1, Box4, u14)
-- u1 = UI template folder, Box4 = section container, u10 = element registry,
-- scratchVal6 = the tab button, u14 = modal controller.
-- STAND-IN: templates (the real ones come from the missing UI bootstrap) and
-- the modal controller (records Modal calls).
function Integration.sectionApi(B, ctx, includeModal)
    local Instance = ctx.Roblox.Instance
    local u1 = {
        ha = Instance.make("Frame", { Name = "ha" }),
        label = Instance.make("TextLabel", { Name = "label" }),
        button = Instance.make("TextButton", { Name = "button" }),
    }
    local box = Instance.make("Frame", { Name = "Box" })
    local u10 = {}
    local tabButton = Instance.make("TextButton", { Name = "TabButton" })
    local modals = {}
    local u14 = { Modal = function(...) table.insert(modals, table.pack(...)) end }
    local section = {}
    section.AddHorizontalAlignment = B.atlasCloneAndParentGuiElement(u1, box)
    section.AddLabel = B.atlasCreateTextLabel(u1, box, u10, tabButton)
    if includeModal then
        section.AddModal = B.atlasAddModalButton(u10, tabButton, u1, box, u14)
    end
    local trace = {}
    section.AddHorizontalAlignment(12)
    section.AddHorizontalAlignment()
    local label = section.AddLabel("Hello")
    table.insert(trace, "returned label text=" .. tostring(label and label.Text) .. " size=" .. describe(ctx, label and label.Size))
    if includeModal then
        section.AddModal("Open", "b", 90, "a", "c")
        local button = box:GetChildren()[#box:GetChildren()]
        button.MouseButton1Click:Fire()
        table.insert(trace, "modal button size=" .. describe(ctx, button.Size) .. " modal calls=" .. describe(ctx, modals))
    end
    local children = {}
    for _, c in ipairs(box:GetChildren()) do
        table.insert(children, c.Name .. ":" .. describe(ctx, rawget(Instance.properties(c), "Size")))
    end
    table.insert(trace, "box=" .. table.concat(children, " "))
    table.insert(trace, "registry=" .. describe(ctx, u10))
    return trace
end

return Integration
