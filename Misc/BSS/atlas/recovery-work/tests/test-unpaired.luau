--!nonstrict
-- Behavioural tests for editable factories that have NO native counterpart
-- in the captured build (26 of 124, see editable/INTEGRATION-MAP.md).
--
-- There is no independent reference for these: the expected values below
-- are read directly off the recovered source and the renaming is proven by
-- the bytecode alpha check. What these tests add is that each factory runs
-- with the harness doubles, and that its observable behaviour is pinned, so
-- a later edit that changes it is noticed.
--
-- Not tested here, and why:
--   atlasRunMainLoop          endless loop over missing Atlas helpers
--                             (getHumanoid, runRbc, stepA..C, logger)
--   atlasHookHideTokens, atlasHookHideDupedTokens, atlasHookHidePreciseTargets,
--   atlasHookHideMarks, atlasHookTrackMobs, atlasHookTrackPrecise
--                             hook Bee Swarm game modules through the
--                             hook registry; the registry's real behaviour
--                             and the hooked modules are missing (two hook
--                             factories have patch-equivalence tests in
--                             test-editable.luau)
--   atlasHookQuestCompletionWebhook, atlasAddModalButton
--                             covered by test-editable.luau / test-integration.luau

local F = require("../editable/atlas-factories")
local Roblox = require("../harness/roblox-mocks")
local Doubles = require("../harness/atlas-doubles")
local Env = require("../harness/env")
local Cell = F.Cell
local Instance = Roblox.Instance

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
        error((msg or "values differ") .. ": expected " .. tostring(b) .. ", got " .. tostring(a), 2)
    end
end

local function world(extra)
    local w = Roblox.newWorld()
    local globals = Roblox.globals(w)
    for k, v in pairs(extra or {}) do
        globals[k] = v
    end
    Env.install(F.packInto, globals)
    return w
end

test("packInto copies varargs (including nils) after offset", function()
    local t = { "a" }
    F.packInto(t, 1, "b", nil, "d")
    eq(t[1], "a")
    eq(t[2], "b")
    eq(t[3], nil)
    eq(t[4], "d")
end)

test("atlasIgnorePointerInput accepts any input and does nothing", function()
    world()
    local f = F.atlasIgnorePointerInput()
    for _, kind in ipairs({ "MouseButton1", "Touch", "Keyboard" }) do
        eq(select("#", f({ UserInputType = Roblox.Enum.UserInputType[kind] })), 0)
    end
end)

test("forwarding helpers call through in order", function()
    local log = {}
    local function rec(tag)
        return function(v)
            table.insert(log, tag .. "=" .. tostring(v))
        end
    end
    F.atlasForwardArgument(rec("a"))(1)
    F.atlasForwardToTwoCallbacks(rec("first"), rec("second"))(2)
    F.atlasCallWithBoundArgument(rec("bound"), 3)()
    F.atlasCreateNoOpCallback()()
    eq(table.concat(log, " "), "a=1 first=2 second=2 bound=3")
end)

test("atlasIncrementNumericString adds one to a numeric string", function()
    local f = F.atlasIncrementNumericString()
    eq(f("41"), 42)
    eq(f("9"), 10)
    eq(pcall(f, "x"), false, "non-numeric text raises (tonumber -> nil)")
end)

test("atlasCreateModeToggleWithExtra: record layout {false, enabled, extra}", function()
    local function run(skipExtra, extraValue)
        local options, record, refreshes = {}, Cell.new(nil), 0
        local check = { Text = "" }
        local toggle = F.atlasCreateModeToggleWithExtra(Cell.new(false), check, record, options, "Opt", skipExtra, extraValue, function()
            refreshes += 1
        end)
        toggle()
        local first = options.Opt
        toggle()
        return first, record.value, check.Text, refreshes
    end
    local r, rec, text, n = run(false, 5)
    eq(r[1], false)
    eq(r[2], false, "second click wrote slot 2 of the same record")
    eq(r[3], 5)
    eq(rec, r, "record Cell holds the options entry")
    eq(text, "")
    eq(n, 2)
    r = run(true, 5)
    eq(r[3], nil, "skipExtra stores nil (not skipExtra = false -> nil)")
    r = run(false, false)
    eq(r[3], nil, "a false extra value is stored as nil")
end)

test("atlasCreateBooleanOptionToggle: slot 2 is the unresolved `current` global", function()
    -- `current` has no definition anywhere in readable or native source; in
    -- Roblox an undefined global reads nil. The harness declares it nil.
    world({ current = nil })
    local options, record = {}, Cell.new(nil)
    local check = { Text = "" }
    local toggle = F.atlasCreateBooleanOptionToggle(Cell.new(false), check, record, options, "Opt", function() end)
    toggle()
    eq(options.Opt[1], false)
    eq(options.Opt[2], nil)
    eq(options.Opt[3], true)
    eq(check.Text, utf8.char(10003))
    toggle()
    eq(options.Opt[3], false, "existing record: slot 3 updated in place")
end)

test("atlasResetTimeStats clears both time tables and refreshes with true", function()
    local a, b = { time = { 1 } }, { time = { 2 } }
    local arg
    F.atlasResetTimeStats(nil, a, b, function(v)
        arg = v
    end)()
    eq(next(a.time), nil)
    eq(next(b.time), nil)
    eq(arg, true)
end)

test("atlasAddAmuletConfigButton adds a 130px button opening AmuletModal", function()
    world()
    local registry, calls = {}, {}
    local templates = { button = Instance.make("TextButton", { Name = "button" }) }
    local box = Instance.make("Frame", { Name = "Box" })
    local add = F.atlasAddAmuletConfigButton(registry, "tab", templates, box, {
        AmuletModal = function(...)
            table.insert(calls, table.pack(...))
        end,
    })
    add("Star", "slot", "cfg")
    local button = box:GetChildren()[1]
    eq(button.Text, "Configure Amulet")
    eq(button.Size[2], 130)
    eq(registry[1][1], "Star")
    eq(registry[1][2], "tab")
    button.MouseButton1Click:Fire()
    eq(calls[1][1], "Star")
    eq(calls[1][3], "cfg")
end)

test("atlasRemoveBeeModels destroys existing and new bee models once enabled", function()
    local w = world()
    local bees = Instance.make("Folder", { Name = "Bees", Parent = w.workspace })
    local old = Instance.make("Model", { Name = "Bee", Parent = bees })
    local manager = Doubles.newTaskManager()
    local f = F.atlasRemoveBeeModels(manager, w.services.RunService)
    f(false)
    eq(#bees:GetChildren(), 1, "disabled: nothing removed")
    f(true)
    eq(Instance.isDestroyed(old), true)
    local new = Instance.make("Model", { Name = "Bee", Parent = bees })
    eq(Instance.isDestroyed(new), true)
    f(true)
    eq(table.concat(manager.log, ","), "Get bees,Add bees,Get bees")
end)

test("atlasTrackPuppyBalls tracks ReindeerBall/TennisBall in workspace", function()
    local w = world()
    local manager, sets = Doubles.newTaskManager(), { puppyball = {} }
    local f = F.atlasTrackPuppyBalls(manager, sets)
    f(true)
    local ball = Instance.make("Part", { Name = "TennisBall", Parent = w.workspace })
    Instance.make("Part", { Name = "Football", Parent = w.workspace })
    local reindeer = Instance.make("Part", { Name = "ReindeerBall", Parent = w.workspace })
    eq(sets.puppyball[ball], true)
    eq(sets.puppyball[reindeer], true)
    ball:Destroy()
    eq(sets.puppyball[ball], nil)
    f(false)
    eq(manager.tasks.puppyball, nil)
    eq(manager.tasks.puppyball2, nil)
end)

test("atlasToggleAutoDig registers / cancels the autodig task (loop not run)", function()
    local w = world()
    local manager = Doubles.newTaskManager()
    local f = F.atlasToggleAutoDig(manager, w.services.RunService, {}, function() end, {})
    f(true)
    eq(type(manager.tasks.autodig), "function")
    f(true)
    f(false)
    eq(manager.tasks.autodig, nil)
    eq(table.concat(manager.log, ","), "Get autodig,Add autodig,Get autodig,Cancel autodig")
end)

test("atlasRemoveOtherPlayerCharacters + atlasWatchCharacterDeath share the connection counter", function()
    local w = world()
    local players = Instance.make("Players", { Name = "Players", Parent = w.game })
    Instance.properties(players).GetPlayers = function(self)
        return self:GetChildren()
    end
    local me = Instance.make("Player", { Name = "Me", Parent = players })
    local other = Instance.make("Player", { Name = "Other", Parent = players })
    local myChar, otherChar = Instance.make("Model", { Name = "MeChar" }), Instance.make("Model", { Name = "OtherChar" })
    me.Character, other.Character = myChar, otherChar
    local manager, counter = Doubles.newTaskManager(), Cell.new(0)
    F.atlasRemoveOtherPlayerCharacters(manager, me, counter)(true)
    eq(Instance.isDestroyed(otherChar), true)
    eq(Instance.isDestroyed(myChar), false)
    local joined = Instance.make("Player", { Name = "Joined" })
    players.PlayerAdded:Fire(joined)
    eq(counter.value, 1)
    local char = Instance.make("Model")
    joined.CharacterAdded:Fire(char)
    eq(Instance.isDestroyed(char), true)
    -- second factory, same Cell: the next key is 2, not a collision on 1
    local humanoid = Instance.make("Humanoid")
    local state = { field = "Sunflower" }
    F.atlasWatchCharacterDeath(counter, manager, function()
        return humanoid
    end, state)()
    eq(counter.value, 2)
    eq(manager.tasks[1] ~= nil and manager.tasks[2] ~= nil, true)
    humanoid.Died:Fire()
    eq(state.field, nil)
end)

print(string.format("\nunpaired factories: %d passed, %d failed", passed, failed))
if failed > 0 then
    error("unpaired test failures", 0)
end
