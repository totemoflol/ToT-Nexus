--!nonstrict
-- Tests for editable/atlas-factories.lua.
--
-- 1. Structure: every original.lua.txt factory name and every Pass 4/5 name
--    resolves to a function.
-- 2. Differential tests: an editable factory and its native template from the
--    CAPTURED working build (recovery/atlas-recovered-vm.lua, table only, VM
--    never booted) are driven through the same scenario on fresh mock objects
--    and must leave identical traces. The native side gets its upvalues from
--    Runtime.ref (shared parent register = cell) / Runtime.val exactly as the
--    CLOSURE opcode does; the editable side gets Cells / plain values.
-- 3. Patch tests: functions changed by spec patches behave like the unpatched
--    renamed text (tests/.generated/atlas-factories-unpatched.lua).
--
-- Offline only: Roblox and executor APIs are mocks installed into each
-- module's environment. Nothing here was run inside Roblox.

local Runtime = require("../runtime/atlas-lifter-runtime")
local VMT = require("./.generated/vm_table")
local Fixtures = require("./fixtures/native_templates")
local F = require("../editable/atlas-factories")
local Unpatched = require("./.generated/atlas-factories-unpatched")
local Decompiled = require("./.generated/atlas-factories-decompiled")
local Pacer = require("../editable/atlas-ui-pacer")
local Cell = F.Cell

local passed, failed = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed += 1
        print("PASS  " .. name)
    else
        failed += 1
        print("FAIL  " .. name .. "\n      " .. tostring(err))
    end
end

local function eq(a, b, msg)
    if a ~= b then
        error((msg or "values differ") .. ":\n--- expected\n" .. tostring(b) .. "\n--- got\n" .. tostring(a), 2)
    end
end

-------------------------------------------------------------------------------
-- Deterministic dump of mock state
-------------------------------------------------------------------------------

local function dump(v, depth)
    depth = depth or 0
    local t = type(v)
    if t == "string" then
        return string.format("%q", v)
    elseif t ~= "table" then
        return t == "function" and "fn" or tostring(v)
    end
    if rawget(v, "__name") then
        return "<" .. v.__name .. ">"
    end
    if rawget(v, "__stub") then
        local parts = {}
        for i = 1, select("#", table.unpack(v)) do
            parts[i] = dump(v[i], depth + 1)
        end
        return v.__stub .. "(" .. table.concat(parts, ",") .. ")"
    end
    if depth > 6 then
        return "{...}"
    end
    local keys = {}
    for k in pairs(v) do
        table.insert(keys, k)
    end
    table.sort(keys, function(a, b)
        return dump(a, 99) < dump(b, 99)
    end)
    local parts = {}
    for _, k in ipairs(keys) do
        table.insert(parts, "[" .. dump(k, depth + 1) .. "]=" .. dump(v[k], depth + 1))
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

-------------------------------------------------------------------------------
-- Roblox stubs, installed into both modules' environments. The VM table file
-- already defines UDim2/UDim/Vector2/Vector3/Color3/Rect as local stubs of the
-- same shape ({__stub = name, ...}), so traces compare equal.
-------------------------------------------------------------------------------

local function stub(name)
    return {
        new = function(...)
            return { __stub = name, ... }
        end,
    }
end

local Enum = {
    UserInputType = { MouseButton1 = "MouseButton1", Touch = "Touch", MouseMovement = "MouseMovement", Keyboard = "Keyboard" },
    EasingStyle = { Linear = "Linear" },
    EasingDirection = { In = "In" },
}

local globals = {
    Enum = Enum,
    TweenInfo = stub("TweenInfo"),
    UDim2 = stub("UDim2"),
    Vector2 = stub("Vector2"),
    Color3 = stub("Color3"),
}

local function installGlobals(fn)
    local env = getfenv(fn)
    for k, v in pairs(globals) do
        env[k] = v
    end
end
installGlobals(F.atlasSwitchSelectedTab)
installGlobals(Unpatched.atlasSwitchSelectedTab)
installGlobals(Decompiled.atlasSwitchSelectedTab)
installGlobals(VMT[63])

-- Vector with arithmetic, used for input positions on both sides.
local Vec = {}
Vec.__index = Vec
Vec.__sub = function(a, b)
    return setmetatable({ X = a.X - b.X, Y = a.Y - b.Y }, Vec)
end
Vec.__tostring = function(a)
    return "Vec(" .. a.X .. "," .. a.Y .. ")"
end
local function vec(x, y)
    return setmetatable({ X = x, Y = y }, Vec)
end

-------------------------------------------------------------------------------
-- Two sides of a differential test
-------------------------------------------------------------------------------

local function parseUsage(usage)
    local kinds = {}
    for i, kind in string.gmatch(usage, "(%d+):(%a+)") do
        kinds[tonumber(i)] = kind
    end
    return kinds
end

-- Native side: closures share one parent frame; a "cell" upvalue i is the
-- parent's register i (Runtime.ref), a "value" upvalue is copied (Runtime.val).
local function nativeSide(key, usage)
    local fx = assert(Fixtures[key], "no fixture for native template " .. key)
    local kinds = parseUsage(usage)
    local frame = Runtime.newFrame()
    local template = Runtime.template(VMT, key, fx.slot, fx.argc)
    local side = { label = "native [" .. key .. "]" }
    function side.set(i, v)
        frame.registers[i] = v
    end
    function side.get(i)
        return frame.registers[i]
    end
    function side.make(args, n)
        local d = {}
        for i = 1, n do
            if kinds[i] == "cell" then
                if args[i] ~= nil then
                    frame.registers[i] = args[i]
                end
                d[i] = Runtime.ref(i)
            else
                d[i] = Runtime.val(args[i])
            end
        end
        return Runtime.instantiate(template, frame, d)
    end
    return side
end

-- Editable side: parameters listed in cellParams receive the parent's Cell i.
local function editableSide(factory, cellParams)
    local cells = {}
    local isCell = {}
    for _, i in ipairs(cellParams) do
        isCell[i] = true
    end
    local function cell(i)
        cells[i] = cells[i] or Cell.new(nil)
        return cells[i]
    end
    local side = { label = "editable" }
    function side.set(i, v)
        cell(i).value = v
    end
    function side.get(i)
        return cell(i).value
    end
    function side.make(args, n)
        local a = {}
        for i = 1, n do
            if isCell[i] then
                local c = cell(i)
                if args[i] ~= nil then
                    c.value = args[i]
                end
                a[i] = c
            else
                a[i] = args[i]
            end
        end
        return factory(table.unpack(a, 1, n))
    end
    return side
end

-- Control side: the decompiler's semantics. Cell slots are passed as plain
-- values (their current parent value), so writes never reach the parent.
local function decompiledSide(factory, cellParams)
    local isCell = {}
    for _, i in ipairs(cellParams) do
        isCell[i] = true
    end
    local slots = {}
    local side = { label = "decompiled" }
    function side.set(i, v)
        slots[i] = v
    end
    function side.get(i)
        return slots[i]
    end
    function side.make(args, n)
        local a = {}
        for i = 1, n do
            if isCell[i] and args[i] == nil then
                a[i] = slots[i]
            else
                if isCell[i] then
                    slots[i] = args[i]
                end
                a[i] = args[i]
            end
        end
        return factory(table.unpack(a, 1, n))
    end
    return side
end

local controls = {}

local function differential(label, key, usage, factory, cellParams, scenario)
    test(label .. " == native [" .. key .. "]", function()
        assert(type(factory) == "function", "factory missing")
        local expected = scenario(nativeSide(key, usage))
        local got = scenario(editableSide(factory, cellParams))
        assert(#expected > 0, "scenario produced no trace")
        eq(got, expected)
    end)
    if #cellParams > 0 then
        table.insert(controls, { label = label, key = key, usage = usage, factory = factory, cellParams = cellParams, scenario = scenario })
    end
end

-- Shared mock helpers -------------------------------------------------------

local function newLog()
    local log = {}
    local L = {}
    function L.add(...)
        local parts = {}
        for i = 1, select("#", ...) do
            local v = select(i, ...)
            parts[i] = type(v) == "string" and v or dump(v)
        end
        table.insert(log, table.concat(parts, " "))
    end
    function L.text()
        return table.concat(log, "\n")
    end
    return L
end

local function obj(name, props)
    local o = props or {}
    o.__name = name
    return o
end

local function tweenService(L)
    local ts = obj("TweenService")
    function ts.Create(_, target, info, props)
        return {
            Play = function()
                L.add("tween", target, info, props)
            end,
        }
    end
    return ts
end

-------------------------------------------------------------------------------
-- 1. Structure
-------------------------------------------------------------------------------

test("every original.lua.txt function name resolves (173 names)", function()
    local n = 0
    for name, fn in pairs(F.byOriginalName) do
        assert(string.match(name, "^v%d+$"), "bad key " .. name)
        assert(type(fn) == "function", name)
        n += 1
    end
    eq(n, 173)
end)

test("every Pass 4/5 factory name resolves (29 names)", function()
    local n = 0
    for name, fn in pairs(F.byPass5Name) do
        assert(type(fn) == "function", name)
        n += 1
    end
    eq(n, 29)
    eq(F.byPass5Name.atlasSwitchSelectedTab, F.atlasSwitchSelectedTab)
    eq(F.byPass5Name.atlasRegisterSliderTarget, F.atlasRegisterSliderDragTarget)
end)

-------------------------------------------------------------------------------
-- 2. Differential tests against the working build's native templates
-------------------------------------------------------------------------------

-- Slider registration: the registry is created lazily IN the shared cell.
differential("atlasRegisterSliderDragTarget", 17, "1:cell 2:value", F.atlasRegisterSliderDragTarget, { 1 }, function(side)
    local L = newLog()
    local sliderA, sliderB = obj("sliderA"), obj("sliderB")
    side.set(1, nil)
    side.make({ nil, sliderA }, 2)()
    L.add("after A", side.get(1))
    side.make({ nil, sliderB }, 2)()
    L.add("after B", side.get(1))
    return L.text()
end)

-- Switch flip reads the CURRENT state, which the parent keeps changing.
differential("atlasFlipSwitchControl", 8, "1:value 2:cell", F.atlasFlipSwitchControl, { 2 }, function(side)
    local L = newLog()
    local switch = obj("switch")
    switch.Toggle = function(v)
        L.add("Toggle", v)
    end
    side.set(2, false)
    local flip = side.make({ switch, nil }, 2)
    flip()
    side.set(2, true)
    flip()
    side.set(2, nil)
    flip()
    return L.text()
end)

-- Tab switching: three tabs share the current-content / selected-button /
-- second-pane cells.
differential("atlasSwitchSelectedTab", 63, "1:cell 2:cell 3:value 4:cell 5:value 6:value 7:value 8:value 9:value 10:value", F.atlasSwitchSelectedTab, { 1, 2, 4 }, function(side)
    local L = newLog()
    local ts = tweenService(L)
    local container = obj("container")
    local tabs = {}
    for i = 1, 3 do
        tabs[i] = {
            button = obj("button" .. i),
            content = obj("content" .. i),
            second = obj("second" .. i),
        }
    end
    tabs[1].content.Parent = container
    side.set(1, tabs[1].content)
    side.set(2, tabs[1].button)
    side.set(4, nil)
    local click = {}
    for i = 1, 3 do
        click[i] = side.make({ nil, nil, tabs[i].button, nil, ts, tabs[i].content, container, true, i ~= 2, tabs[i].second }, 10)
    end
    for _, i in ipairs({ 2, 3, 3, 1, 2 }) do
        click[i]()
        local state = {}
        for j = 1, 3 do
            state[j] = { tabs[j].content.Parent, tabs[j].second.Parent }
        end
        L.add("click", i, state, side.get(1), side.get(2), side.get(4))
    end
    return L.text()
end)

local function hoverScenario(side)
    local L = newLog()
    local ts = tweenService(L)
    local a, b = obj("a"), obj("b")
    side.set(1, a)
    local hoverA = side.make({ nil, a, ts }, 3)
    local hoverB = side.make({ nil, b, ts }, 3)
    hoverA()
    hoverB()
    side.set(1, b) -- selection moved: hovering b must no longer animate
    hoverA()
    hoverB()
    return L.text()
end
differential("atlasCreateHoverHighlightHandler", 69, "1:cell 2:value 3:value", F.atlasCreateHoverHighlightHandler, { 1 }, hoverScenario)
differential("atlasCreateHoverFadeHandler", 96, "1:cell 2:value 3:value", F.atlasCreateHoverFadeHandler, { 1 }, hoverScenario)

-- Option check boxes: enabled flag (1) and option record (3) are cells.
-- order "tableFirst": (enabled, checkmark, record, optionsTable, optionName, refresh)
-- order "nameFirst" : (enabled, checkmark, record, optionName, optionsTable, refresh)
local function toggleScenario(order, optionName, existingRecord)
    return function(side)
        local L = newLog()
        local checkmark = obj("checkmark", { Text = "?" })
        local options = {}
        local refresh = function()
            L.add("refresh")
        end
        side.set(1, false)
        side.set(3, existingRecord and table.clone(existingRecord) or nil)
        local args
        if order == "tableFirst" then
            args = { nil, checkmark, nil, options, optionName, refresh }
        else
            args = { nil, checkmark, nil, optionName, options, refresh }
        end
        local click = side.make(args, 6)
        for _ = 1, 3 do
            click()
            L.add("state", side.get(1), side.get(3), options, checkmark.Text)
        end
        return L.text()
    end
end

local usage6 = "1:cell 2:value 3:cell 4:value 5:value 6:value"
local toggles = {
    { "atlasCreateAdvancedOptionToggle", 115, "tableFirst" },
    { "atlasCreateModeToggle", 123, "tableFirst" },
    { "atlasCreateOptionFlagToggleSlot7", 8407, "tableFirst" },
    { "atlasCreateOptionFlagToggle", 7000, "nameFirst" },
    { "atlasCreateOptionFlagToggleSlot4", 1825, "nameFirst" },
    { "atlasCreateOptionFlagToggleSlot5", 12300, "nameFirst" },
    { "atlasCreateOptionFlagToggleSlot6", 9723, "nameFirst" },
}
for _, t in ipairs(toggles) do
    local name, key, order = t[1], t[2], t[3]
    differential(name .. " (new record)", key, usage6, F[name], { 1, 3 }, toggleScenario(order, "Ladybug"))
    differential(name .. " (Stinger)", key, usage6, F[name], { 1, 3 }, toggleScenario(order, "Stinger"))
    differential(name .. " (existing record)", key, usage6, F[name], { 1, 3 }, toggleScenario(order, "Ladybug", { true, 7, true, true, true, true, true }))
end

-- Multi-select lists: two items share one record (4) and sub-selection (7).
-- order "nameFirst" : (set, item, button, record, optionName, optionsTable, sub, refresh)
-- order "tableFirst": (set, item, button, record, optionsTable, optionName, sub, refresh)
local function multiSelectScenario(order, optionName)
    return function(side)
        local L = newLog()
        local selection = {}
        local options = {}
        local refresh = function()
            L.add("refresh")
        end
        side.set(4, nil)
        side.set(7, nil)
        local clicks = {}
        for _, item in ipairs({ "Red", "Blue" }) do
            local button = obj("button" .. item, { Text = "" })
            local args
            if order == "nameFirst" then
                args = { selection, item, button, nil, optionName, options, nil, refresh }
            else
                args = { selection, item, button, nil, options, optionName, nil, refresh }
            end
            clicks[item] = { side.make(args, 8), button }
        end
        for _, item in ipairs({ "Red", "Blue", "Red", "Blue", "Blue" }) do
            clicks[item][1]()
            L.add(item, selection, options, side.get(4), side.get(7), clicks[item][2].Text)
        end
        return L.text()
    end
end
local usage8 = "1:value 2:value 3:value 4:cell 5:value 6:value 7:cell 8:value"
differential("atlasCreateMultiSelectToggleSlot3", 12, usage8, F.atlasCreateMultiSelectToggleSlot3, { 4, 7 }, multiSelectScenario("nameFirst", "Field"))
differential("atlasCreateMultiSelectToggleSlot3 (Stinger)", 12, usage8, F.atlasCreateMultiSelectToggleSlot3, { 4, 7 }, multiSelectScenario("nameFirst", "Stinger"))
differential("atlasCreateMultiSelectToggleSlot4", 87, usage8, F.atlasCreateMultiSelectToggleSlot4, { 4, 7 }, multiSelectScenario("tableFirst", "Field"))
differential("atlasCreateMultiSelectModeToggleSlot4", 14006, usage8, F.atlasCreateMultiSelectModeToggleSlot4, { 4, 7 }, multiSelectScenario("tableFirst", "Field"))

-- Resize drags start in the shared registry.
local function beginResizeScenario(side)
    local L = newLog()
    local target = obj("window")
    side.set(1, nil)
    local begin = side.make({ nil, target }, 2)
    begin({ UserInputType = Enum.UserInputType.Keyboard })
    L.add("keyboard", side.get(1))
    begin({ UserInputType = Enum.UserInputType.Touch })
    L.add("touch", side.get(1))
    side.set(1, nil)
    begin({ UserInputType = Enum.UserInputType.MouseButton1 })
    L.add("mouse", side.get(1))
    return L.text()
end
differential("atlasBeginSecondaryResize", 125, "1:cell 2:value", F.atlasBeginSecondaryResize, { 1 }, beginResizeScenario)
differential("atlasBeginPrimaryResize", 126, "1:cell 2:value", F.atlasBeginPrimaryResize, { 1 }, beginResizeScenario)

-- Input-changed handler: resize (clamped, size remembered in cells 4/5),
-- slider callbacks and frame drags, all read from the shared registry (1).
differential("atlasHandleDragInputChanged", 83, "1:cell 2:cell 3:value 4:cell 5:cell", F.atlasHandleDragInputChanged, { 1, 4, 5 }, function(side)
    local L = newLog()
    local window = obj("window", { AbsolutePosition = vec(100, 100) })
    local pane = obj("pane", { AbsolutePosition = vec(10, 10) })
    local frame = obj("frame", {
        Position = { X = { Scale = 0, Offset = 5 }, Y = { Scale = 0.5, Offset = 7 } },
    })
    local sliderCalls = {}
    local slider = function(input)
        table.insert(sliderCalls, tostring(input.Position))
    end
    local registry = {
        [window] = "resize",
        [pane] = "resize2",
        [slider] = "slider",
        [frame] = { vec(50, 50), frame.Position },
    }
    side.set(1, nil)
    local changed = side.make({ nil, vec(200, 150), vec(40, 40), nil, nil }, 5)
    changed({ UserInputType = Enum.UserInputType.MouseMovement, Position = vec(400, 400) })
    L.add("no registry", side.get(4), side.get(5), #sliderCalls)
    side.set(1, registry)
    for _, p in ipairs({ vec(400, 400), vec(150, 400), vec(400, 150), vec(120, 120) }) do
        changed({ UserInputType = Enum.UserInputType.MouseMovement, Position = p })
        L.add("move", p, window.Size, pane.Size, frame.Position, side.get(4), side.get(5), #sliderCalls)
    end
    changed({ UserInputType = Enum.UserInputType.Keyboard, Position = vec(0, 0) })
    L.add("keyboard ignored", #sliderCalls)
    return L.text()
end)

-- Detected-feature warning: at most once per 4 s, timestamp shared (cell 2).
differential("atlasWarnFastShowerTween", 2096, "1:cell 2:cell 3:cell", F.atlasWarnFastShowerTween, { 2 }, function(side)
    local L = newLog()
    local toggle = obj("toggle")
    toggle.Set = function(v)
        L.add("Set", v)
    end
    local notifier = obj("notifier")
    notifier.Notify = function(title, text)
        L.add("Notify", title, text)
    end
    side.set(2, nil)
    local changed = side.make({ toggle, nil, notifier }, 3)
    changed(false)
    changed(true) -- warns
    L.add("stamped", type(side.get(2)))
    changed(true) -- within 4 s: no warning
    side.set(2, os.clock() - 10)
    changed(true) -- old stamp: warns again
    return L.text()
end)

local function warningScenario(side)
    local L = newLog()
    local toggle = obj("toggle")
    toggle.Set = function(v)
        L.add("Set", v)
    end
    local notifier = obj("notifier")
    notifier.Notify = function(title, text)
        L.add("Notify", title, text)
    end
    side.set(2, nil)
    local changed = side.make({ toggle, nil, notifier }, 3)
    changed(false)
    changed(true)
    changed(true)
    side.set(2, os.clock() - 10)
    changed(true)
    return L.text()
end
differential("atlasWarnFastCoconutTween", 14287, "1:cell 2:cell 3:cell", F.atlasWarnFastCoconutTween, { 2 }, warningScenario)
differential("atlasWarnFastTweenToRares", 15586, "1:cell 2:cell 3:cell", F.atlasWarnFastTweenToRares, { 2 }, warningScenario)

-- Frame drag start: {input position, frame position} stored in the registry.
differential("atlasBeginFrameDrag", 108, "1:cell 2:value", F.atlasBeginFrameDrag, { 1 }, function(side)
    local L = newLog()
    local frame = obj("frame", { Position = "framePos" })
    side.set(1, nil)
    local begin = side.make({ nil, frame }, 2)
    begin({ UserInputType = Enum.UserInputType.Keyboard, Position = "p0" })
    L.add("keyboard", side.get(1))
    begin({ UserInputType = Enum.UserInputType.MouseButton1, Position = "p1" })
    L.add("mouse", side.get(1))
    begin({ UserInputType = Enum.UserInputType.Touch, Position = "p2" })
    L.add("touch", side.get(1))
    return L.text()
end)

-- Collapsible section: expanded flag (1) shared; size (5) read live.
differential("atlasToggleCollapsibleSection", 55, "1:cell 2:value 3:value 4:value 5:cell 6:value", F.atlasToggleCollapsibleSection, { 1 }, function(side)
    local L = newLog()
    local ts = tweenService(L)
    local section = obj("section", { Frame = obj("body", { Visible = false }) })
    side.set(1, false)
    local toggle = side.make({ nil, section, ts, obj("sectionFrame"), { X = 200, Y = 120 }, obj("arrow") }, 6)
    for _ = 1, 3 do
        toggle()
        L.add("state", side.get(1), section.Frame.Visible)
    end
    return L.text()
end)

-- Validated feature toggle: requirement checks, then flip + save + callback.
differential("atlasCreateValidatedFeatureToggle", 99, "1:cell 2:value 3:cell 4:cell 5:value 6:value 7:value 8:value 9:value 10:value 11:value 12:value", F.atlasCreateValidatedFeatureToggle, { 1 }, function(side)
    local L = newLog()
    local notifier = obj("notifier")
    notifier.Notify = function(title, text)
        L.add("Notify", title, text)
    end
    local flags = { vars = { movement = "Walk", cannon = false }, face = { fires = false }, hive = { bee = nil } }
    local player = obj("player")
    player.IsInGroup = function(_, id)
        L.add("IsInGroup", id)
        return false
    end
    local check = obj("check", { Text = "" })
    local config = {}
    local function make(requirements)
        side.set(1, false)
        return side.make({ nil, requirements, flags, notifier, "Feature", player, check, true, config, "feature", function()
            L.add("refreshConfig")
        end, function(v)
            L.add("onChange", v)
        end }, 12)
    end
    make({ Tween = true })()
    make({ FaceFires = true })()
    make({ Cannon = true })()
    make({ Group = true })()
    make({ Bee = true })()
    local plain = make(nil)
    plain()
    L.add("state", side.get(1), check.Text, config)
    side.set(1, false) -- the caller resets the flag (e.g. config load)
    plain()
    L.add("state", side.get(1), check.Text, config)
    return L.text()
end)

-- Hive balloon honey: the amount is written to the shared cell (2).
differential("atlasReadHiveBalloonHoneyAmount", 12526, "1:value 2:cell", F.atlasReadHiveBalloonHoneyAmount, { 2 }, function(side)
    local L = newLog()
    local function balloon(x, text)
        return { BalloonRoot = { Position = { X = x } }, BalloonBody = { GuiAttach = { Gui = { Bar = { TextLabel = { Text = text } } } } } }
    end
    local balloons = { balloon(1, "999"), balloon(5, "1,234,567"), balloon(9, "3") }
    local ws = { Balloons = { HiveBalloons = { GetChildren = function()
        return balloons
    end } } }
    getfenv(VMT[12526]).workspace = ws
    getfenv(F.atlasReadHiveBalloonHoneyAmount).workspace = ws
    getfenv(Decompiled.atlasReadHiveBalloonHoneyAmount).workspace = ws
    local holder = { SpawnPos = { Value = { Position = { X = 5 } } } }
    side.set(2, nil)
    local read = side.make({ holder, nil }, 2)
    read()
    L.add("amount", side.get(2))
    balloons[2] = balloon(5, "n/a")
    read()
    L.add("amount", side.get(2))
    return L.text()
end)

-- Protected task runner: the ticket counter (1) is shared between calls.
differential("atlasRunProtectedTask", 68, "1:cell 2:value", F.atlasRunProtectedTask, { 1 }, function(side)
    local L = newLog()
    local fakeTask = {
        spawn = function(fn, ...)
            fn(...)
            return "thread"
        end,
        wait = function() end,
    }
    for _, fn in ipairs({ VMT[68], F.atlasRunProtectedTask, Decompiled.atlasRunProtectedTask }) do
        local env = getfenv(fn)
        env.task = fakeTask
        env.setthreadidentity = function(n)
            L.add("identity", n)
        end
    end
    local registry = { list = {} }
    side.set(1, 10)
    local run = side.make({ nil, registry }, 2)
    L.add("ret", run(function(a, b)
        return a + b, "ok"
    end, 2, 3))
    L.add("ticket", side.get(1), registry.list)
    local ok, err = pcall(run, function()
        error("boom", 0)
    end)
    -- error() prefixes the rethrown message with the raising file:line, which
    -- differs between the two sources; compare the message itself.
    L.add("err", ok, (string.gsub(tostring(err), "^[^:]+:%d+: ", "")), side.get(1))
    side.set(1, 100) -- another runner on the same counter advanced it
    run(function() end)
    L.add("ticket", side.get(1))
    return L.text()
end)

-- Amulet type selection: also checks the spec patch that turned the lifter's
-- table-driven loop back into `for _ = 1, #statRows do`.
differential("atlasSelectAmuletType", 15081, "1:value 2:value 3:value 4:cell 5:cell 6:value 7:cell 8:value 9:cell 10:value 11:value 12:cell 13:value", F.atlasSelectAmuletType, { 4, 7, 12 }, function(side)
    local L = newLog()
    local button = obj("typeButton", { Text = "" })
    local rows = {}
    for i = 1, 4 do
        rows[i] = obj("row" .. i)
        rows[i].Destroy = function(self)
            L.add("Destroy", self)
        end
    end
    local data = { amulets = { ["Star Shell"] = obj("starShellInfo"), ["Moon Shell"] = obj("moonShellInfo") } }
    local config = { amulet = {} }
    side.set(4, "old")
    side.set(7, nil)
    side.set(12, nil)
    local select = side.make({
        button,
        "Star",
        function()
            L.add("closeMenu")
        end,
        nil,
        data,
        "Shell",
        nil,
        rows,
        config,
        "slot",
        function()
            L.add("rebuildRows")
        end,
        nil,
        function()
            L.add("refresh")
        end,
    }, 13)
    select()
    L.add("state", button.Text, side.get(4), side.get(7), #rows, config, side.get(12) == config.amulet.slot4)
    return L.text()
end)

-- Coconut crab kill method (all by value or read-only cells).
differential("atlasSetCoconutCrabMethod", 13706, "1:cell 2:cell 3:cell 4:value 5:value", F.atlasSetCoconutCrabMethod, {}, function(side)
    local L = newLog()
    local config = { vars = { movement = "Walk" } }
    local notifier = obj("notifier")
    notifier.Notify = function(title, text)
        L.add("Notify", title, text)
    end
    local dropdown = obj("dropdown")
    dropdown.Set = function(v)
        L.add("Set", v)
    end
    local settings = {}
    local set = side.make({ config, notifier, dropdown, settings, function()
        L.add("refresh")
    end }, 5)
    set("Tween")
    set("Normal")
    config.vars.movement = "Tween"
    set("Tween")
    L.add("settings", settings)
    return L.text()
end)

-- Pure by-value factories (no cells): a sample covering the remaining shapes.
differential("atlasSaveCoordinatePair", 85, "1:value 2:value 3:value 4:value 5:value 6:value", F.atlasSaveCoordinatePair, {}, function(side)
    local L = newLog()
    local target = {}
    local dialog = obj("dialog")
    dialog.Destroy = function(self)
        L.add("Destroy", self)
    end
    side.make({ target, "pos", 10, 20, function()
        L.add("refresh")
    end, dialog }, 6)()
    L.add("target", target)
    return L.text()
end)

differential("atlasCreateTextLabel", 73, "1:value 2:value 3:value 4:value", F.atlasCreateTextLabel, {}, function(side)
    local L = newLog()
    local registry = {}
    local templates = { label = { Clone = function()
        return obj("label")
    end } }
    local label = side.make({ templates, obj("container"), registry, "extra" }, 4)("Hello")
    L.add("label", label.Text, label.Size, label.Parent, registry)
    return L.text()
end)

-- Controls: without Cells (the decompiler's by-value parameters, as in Pass 5)
-- the same scenarios must diverge from the working build; otherwise the test
-- above would not be checking the cell semantics at all.
do
    local byFactory = {}
    for name, fn in pairs(F) do
        if type(fn) == "function" then
            byFactory[fn] = name
        end
    end
    local seen = {}
    for _, c in ipairs(controls) do
        local name = byFactory[c.factory]
        if not seen[name] then
            seen[name] = true
            test("control: decompiled (no Cell) " .. name .. " ~= native [" .. c.key .. "]", function()
                local expected = c.scenario(nativeSide(c.key, c.usage))
                local ok, got = pcall(c.scenario, decompiledSide(Decompiled[name], c.cellParams))
                if ok then
                    assert(got ~= expected, "decompiled semantics unexpectedly match the working build")
                end
            end)
        end
    end
end

-------------------------------------------------------------------------------
-- 3. Spec patches: patched == unpatched behaviour
-------------------------------------------------------------------------------

test("patched atlasSelectAmuletType == unpatched (0, 1 and 5 rows)", function()
    for _, count in ipairs({ 0, 1, 5 }) do
        local traces = {}
        for side, M in pairs({ patched = F, unpatched = Unpatched }) do
            local L = newLog()
            local rows = {}
            for i = 1, count do
                rows[i] = obj("row" .. i)
                rows[i].Destroy = function(self)
                    L.add("Destroy", self)
                end
            end
            local config = { amulet = {} }
            local cells = { Cell.new(nil), Cell.new(nil), Cell.new(nil) }
            M.atlasSelectAmuletType(obj("b", { Text = "" }), "Moon", function() end, cells[1], { amulets = {} }, "Shell", cells[2], rows, config, "k", function() end, cells[3], function() end)()
            L.add(#rows, config, cells[1].value)
            traces[side] = L.text()
        end
        eq(traces.patched, traces.unpatched, "rows=" .. count)
    end
end)

-- Executor/game mocks for the hook factories.
local function hookEnv(M, fname, L, modules)
    local env = getfenv(M[fname])
    local hooked = {}
    env.require = function(m)
        return modules[m]
    end
    env.isfunctionhooked = function(f)
        return hooked[f] ~= nil
    end
    env.hookfunction = function(f, replacement)
        hooked[f] = replacement
        L.add("hook", modules.names[f] or "?")
        return function(...)
            L.add("original", modules.names[f] or "?", ...)
            return "orig"
        end
    end
    env.newcclosure = function(f)
        return f
    end
    return hooked
end

test("patched atlasHookQuestCompletionWebhook == unpatched", function()
    local function run(M, questdone2, url)
        local L = newLog()
        local clientCall = function() end
        local modules = { names = { [clientCall] = "ClientCall" } }
        modules.EventsModule = { ClientCall = clientCall }
        local hooked = hookEnv(M, "atlasHookQuestCompletionWebhook", L, modules)
        local config = { webhook = { enabled = true, questdone2 = questdone2, url = url } }
        local taskManager = obj("tasks")
        taskManager.Add = function(_, id, fn)
            L.add("Add", id)
            fn()
        end
        local registry = { list = {}, ClientCall = function(name, arg)
            L.add("webhook", name, arg)
        end }
        local counter = Cell.new(0)
        local hook = M.atlasHookQuestCompletionWebhook({ Events = "EventsModule" }, { disconnect = false }, config, counter, taskManager, registry, obj("notifier"))
        hook(true)
        local replacement = hooked[clientCall]
        L.add("ret", replacement("CompleteQuest", "Q1"))
        L.add("ret", replacement("Other", "x"))
        L.add("ret", replacement("CompleteQuestFromPool", "Q2"))
        L.add("counter", counter.value)
        return L.text()
    end
    for _, case in ipairs({ { true, "https://x" }, { true, "" }, { false, "https://x" } }) do
        eq(run(F, case[1], case[2]), run(Unpatched, case[1], case[2]), "questdone2=" .. tostring(case[1]))
    end
end)

test("patched atlasHookHideParticles == unpatched", function()
    local function run(M, alreadyHooked, filterEnabled)
        local L = newLog()
        local create, clientRun = function() end, function() end
        local modules = { names = { [create] = "CreatePlayerAmulets", [clientRun] = "ClientRun" } }
        modules.AmuletsModule = { CreatePlayerAmulets = create }
        modules.FxModule = { ClientRun = clientRun }
        local hooked = hookEnv(M, "atlasHookHideParticles", L, modules)
        if alreadyHooked then
            hooked[create] = function() end
        end
        local registry = { list = {} }
        function registry:LocalFX(name, data)
            L.add("LocalFX", name, data)
            return name == "keep"
        end
        local detection = {}
        M.atlasHookHideParticles({ LocalAmulets = "AmuletsModule", LocalFX = "FxModule" }, registry, filterEnabled, detection, obj("notifier"))(true)
        local replacement = hooked[clientRun]
        if replacement then
            L.add("ret", replacement("keep", 1))
            L.add("ret", replacement("drop", 1))
            L.add("ret", replacement(nil, 1))
        end
        L.add("state", registry.list[create] ~= nil, registry.list[clientRun] ~= nil, detection.precise)
        return L.text()
    end
    for _, case in ipairs({ { false, true }, { true, true }, { false, false } }) do
        eq(run(F, case[1], case[2]), run(Unpatched, case[1], case[2]), "case " .. tostring(case[1]) .. "/" .. tostring(case[2]))
    end
end)

-------------------------------------------------------------------------------
-- 4. UI build hook and Pass 5 pacer
-------------------------------------------------------------------------------

test("UI build hook: default no-op; counts one op per built element when set", function()
    local templates = {
        ha = { Clone = function()
            return obj("spacer")
        end },
        label = { Clone = function()
            return obj("label")
        end },
        button = { Clone = function()
            local b = obj("button")
            b.MouseButton1Click = { Connect = function() end }
            return b
        end },
    }
    F.atlasCloneAndParentGuiElement(templates, obj("c"))(5)
    local count = 0
    F.setUiBuildHook(function()
        count += 1
    end)
    F.atlasCloneAndParentGuiElement(templates, obj("c"))(5)
    F.atlasCreateTextLabel(templates, obj("c"), {}, nil)("x")
    F.atlasAddModalButton({}, nil, templates, obj("c"), obj("m"))("Open", nil, 80)
    F.setUiBuildHook(nil)
    F.atlasCloneAndParentGuiElement(templates, obj("c"))(5)
    eq(count, 3)
end)

test("atlas-ui-pacer: yields every 6th op only while loading; latch completes", function()
    local yields, now = 0, 0
    local pacer = Pacer.new({
        wait = function(seconds)
            if seconds then
                now += seconds
            else
                yields += 1
            end
        end,
        clock = function()
            return now
        end,
    })
    for _ = 1, 12 do
        pacer.pace()
    end
    eq(yields, 2, "two frame yields for 12 ops")
    pacer.tabBuilt()
    pacer.runWatcherStep() -- first op seen
    pacer.runWatcherStep() -- quiet for 3 s with a tab built -> complete
    eq(pacer.isComplete(), true)
    for _ = 1, 12 do
        pacer.pace()
    end
    eq(yields, 2, "no yields after loading completes")
end)

test("atlas-ui-pacer: 60 s fallback completes even with no tab built", function()
    local now = 0
    local pacer = Pacer.new({
        wait = function(seconds)
            now += seconds or 0
        end,
        clock = function()
            return now
        end,
    })
    pacer.pace()
    pacer.runWatcherStep()
    local guard = 0
    while not pacer.isComplete() and guard < 100 do
        pacer.pace()
        pacer.runWatcherStep()
        guard += 1
    end
    eq(pacer.isComplete(), true)
    assert(now > 60 and now <= 66, "completed at " .. now)
end)

-------------------------------------------------------------------------------

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
    error("editable tests failed", 0)
end
