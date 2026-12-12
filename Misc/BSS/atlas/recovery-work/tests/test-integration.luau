--!nonstrict
-- Integration tests: editable factories wired together as the readable
-- callers wire them (harness/integration.lua), on Roblox and Atlas test
-- doubles (harness/roblox-mocks.lua, harness/atlas-doubles.lua).
--
-- Every scenario runs three times on fresh doubles:
--   editable  factories from editable/atlas-factories.lua
--   native    the captured build's native templates (harness/native-backend)
--   mixed     editable switch/registration factories + native hover/input
--             handlers sharing the SAME Cell objects
-- The traces must be identical, and the editable trace must match the
-- behaviour written below, which was read off the factory source and the
-- transcribed handler code. Offline only: nothing here ran in Roblox.

local Runtime = require("../runtime/atlas-lifter-runtime")
local VMT = require("./.generated/vm_table")
local Fixtures = require("./fixtures/native_templates")
local F = require("../editable/atlas-factories")
local Manifest = require("../editable/factory-manifest")
local Roblox = require("../harness/roblox-mocks")
local Doubles = require("../harness/atlas-doubles")
local Env = require("../harness/env")
local NativeBackend = require("../harness/native-backend")
local Integration = require("../harness/integration")
local Decompiled = require("./.generated/atlas-factories-decompiled")
local Unpatched = require("./.generated/atlas-factories-unpatched")

local Native = NativeBackend.new({ Runtime = Runtime, VMT = VMT, Fixtures = Fixtures, Manifest = Manifest })
local Mixed = setmetatable({
    atlasSwitchSelectedTab = F.atlasSwitchSelectedTab,
    atlasBeginFrameDrag = F.atlasBeginFrameDrag,
    atlasRegisterSliderDragTarget = F.atlasRegisterSliderDragTarget,
    atlasCreateOptionFlagToggle = F.atlasCreateOptionFlagToggle,
    atlasTrackInstanceByDisplayName = F.atlasTrackInstanceByDisplayName,
}, { __index = Native })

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

local function newContext()
    local world = Roblox.newWorld()
    local globals = Roblox.globals(world)
    Env.install(F.atlasSwitchSelectedTab, globals)
    Env.install(Native.envFunction, globals)
    Env.install(Decompiled.atlasSwitchSelectedTab, globals)
    Env.install(Unpatched.atlasSwitchSelectedTab, globals)
    return {
        Cell = F.Cell,
        Roblox = Roblox,
        world = world,
        doubles = { taskManager = Doubles.newTaskManager(), notifier = Doubles.newNotifier() },
    }
end

local function run(backend, scenario, ...)
    return table.concat(Integration[scenario](backend, newContext(), ...), "\n")
end

local function sameAcrossBackends(scenario, ...)
    local e = run(F, scenario, ...)
    for label, backend in pairs({ native = Native, mixed = Mixed }) do
        local o = run(backend, scenario, ...)
        if o ~= e then
            local le, lo = string.split(e, "\n"), string.split(o, "\n")
            for k = 1, math.max(#le, #lo) do
                if le[k] ~= lo[k] then
                    error(label .. " differs at step " .. k .. "\n        editable: " .. tostring(le[k]) .. "\n        " .. label .. ": " .. tostring(lo[k]), 0)
                end
            end
        end
    end
    return string.split(e, "\n")
end

local function expect(lines, i, pattern)
    local line = lines[i]
    if not line or not string.find(line, pattern, 1, true) then
        error(string.format("step %d: expected to contain %q\n        got: %s", i, pattern, tostring(line)), 0)
    end
end

-------------------------------------------------------------------------------

for _, split in ipairs({ false, true }) do
    test("tab bar (handler 236 wiring), split view " .. tostring(split), function()
        local t = sameAcrossBackends("tabBar", split)
        expect(t, 1, "init: shown=[Farming] selected=FarmingButton tweens={FarmingButton:BackgroundTransparency=0.85}")
        expect(t, 2, "hover Combat: shown=[Farming] selected=FarmingButton tweens={CombatButton:BackgroundTransparency=0.93}")
        expect(t, 3, "leave Combat: shown=[Farming] selected=FarmingButton tweens={CombatButton:BackgroundTransparency=0.96}")
        if split then
            expect(t, 4, "click Combat: shown=[Combat,Combat2] selected=CombatButton tweens={FarmingButton:BackgroundTransparency=0.96; CombatButton:BackgroundTransparency=0.85}")
        else
            expect(t, 4, "click Combat: shown=[Combat] selected=CombatButton tweens={FarmingButton:BackgroundTransparency=0.96; CombatButton:BackgroundTransparency=0.85}")
        end
        expect(t, 5, "hover Combat (selected): shown=")
        expect(t, 5, "tweens={}")
        expect(t, 6, "tweens={}")
        expect(t, 7, "click Misc: shown=[Misc] selected=MiscButton tweens={CombatButton:BackgroundTransparency=0.96; MiscButton:BackgroundTransparency=0.85}")
        expect(t, 8, "click Misc again: shown=[Misc] selected=MiscButton tweens={}")
        expect(t, 9, "click Farming: shown=[Farming] selected=FarmingButton")
        -- The second-pane Cell keeps the last pane (Atlas never clears it;
        -- it is only un-parented when another tab is chosen).
        expect(t, 10, split and "second pane cell=<Combat2>" or "second pane cell=nil")
    end)
end

test("window drag / resize / slider share one drag registry", function()
    local t = sameAcrossBackends("windowDrag")
    expect(t, 1, "keyboard on frame (ignored): registry=0 main.Pos=UDim2(0.5,-250,0.5,-150)")
    expect(t, 2, "drag frame by (20,25): registry=1 main.Pos=UDim2(0.5,-230,0.5,-125)")
    expect(t, 3, "keyboard move (ignored): registry=1 main.Pos=UDim2(0.5,-230,0.5,-125)")
    expect(t, 4, "resize primary to (550,280): registry=1 main.Pos=UDim2(0.5,-230,0.5,-125) main.Size=UDim2(0,550,0,280)")
    expect(t, 4, "primary=Vector2(550,280)")
    expect(t, 5, "main.Size=UDim2(0,400,0,280)")
    expect(t, 5, "primary=Vector2(400,280)")
    expect(t, 6, "main.Size=UDim2(0,400,0,250)")
    expect(t, 7, "second.Size=UDim2(0,280,0,250)")
    expect(t, 7, "secondary=Vector2(280,250)")
    expect(t, 8, "slider drag: registry=1")
    expect(t, 8, "slider=42,57")
end)

for _, name in ipairs({ "Gumdrops", "Stinger" }) do
    test("option record shared by three toggles: " .. name, function()
        local t = sameAcrossBackends("optionRecords", name)
        expect(t, 1, "init: options={} record-is-entry=false")
        if name == "Stinger" then
            expect(t, 2, 'flag on (creates record): options={["Stinger"]={[1]=false,[2]=15,[3]=true,[4]=false,[5]=false,[6]=false,[7]=false}} record-is-entry=true')
        else
            expect(t, 2, 'flag on (creates record): options={["Gumdrops"]={[1]=false,[2]=15,[3]=true,[4]=false,[5]=false,[6]=false}} record-is-entry=true')
        end
        expect(t, 2, 'checks="","\226\156\147","" refreshes=1')
        expect(t, 3, "[2]=true,[3]=true")
        expect(t, 4, "[5]=true")
        expect(t, 5, "[2]=true,[3]=false")
        expect(t, 5, "refreshes=4")
    end)
end

test("multi-select list writes the option record's slot-3 set", function()
    local t = sameAcrossBackends("multiSelect", "Planters")
    -- As recovered (and identical in the native build): the record's set
    -- stores `not selected or nil`, i.e. the opposite of the visible list.
    expect(t, 1, 'pick Sunflower: selection={["Sunflower"]=true} options={["Planters"]={[1]=false,[2]=15,[3]={}}} sub-is-slot3=true')
    expect(t, 2, 'pick Dandelion: selection={["Dandelion"]=true,["Sunflower"]=true}')
    expect(t, 3, 'unpick Sunflower: selection={["Dandelion"]=true} options={["Planters"]={[1]=false,[2]=15,[3]={["Sunflower"]=true}}}')
    expect(t, 3, "refreshes=3")
end)

test("RBC mob tracking (handler 211) through the task manager", function()
    local t = sameAcrossBackends("rbcMobTracking")
    expect(t, 1, "enable (initial scan): mech=Mechsquito cogs= goldcogs= tasks=Get rbcmobs,Add rbcmobs,Add rbcmobs2")
    expect(t, 2, "Gold Cogmower spawns: mech=Mechsquito cogs= goldcogs=Gold Cogmower")
    expect(t, 3, "Gold Cogmower removed: mech=Mechsquito cogs= goldcogs= ")
    expect(t, 4, "enable again (already running): mech=Mechsquito cogs= goldcogs= tasks=Get rbcmobs")
    expect(t, 5, "disable: mech=Mechsquito cogs= goldcogs= tasks=Cancel rbcmobs,Cancel rbcmobs2")
    -- depends on the task-manager double's ASSUMED Cancel = Disconnect
    expect(t, 6, "Cogmower spawns after disable: mech=Mechsquito cogs= goldcogs=")
end)

test("sprout tracking toggle (atlasTrackSprouts)", function()
    local t = sameAcrossBackends("sproutTracking")
    expect(t, 1, "enable: tracked=1 tasks=Get sprouts,Add sprouts,Add sprouts2")
    expect(t, 2, "sprout added: tracked=2 tasks=")
    expect(t, 3, "sprout removed: tracked=1 tasks=")
    expect(t, 4, "disable: tracked=1 tasks=Cancel sprouts,Cancel sprouts2")
    expect(t, 5, "sprout added after disable: tracked=1")
end)

test("cancel move-to task (handler 190) sets the shared flag first", function()
    local t = sameAcrossBackends("cancelMoveTo")
    expect(t, 1, "finished=true")
    expect(t, 2, "tasks=Cancel movetofinished")
    expect(t, 3, "registered=false")
    expect(t, 4, "connections=0")
end)

test("section API: AddHorizontalAlignment + AddLabel (handler 236)", function()
    local t = sameAcrossBackends("sectionApi", false)
    expect(t, 1, 'returned label text=Hello size=UDim2(1,0,0,17)')
    expect(t, 2, "box=ha:UDim2(1,0,0,12) ha:nil label:UDim2(1,0,0,17)")
    expect(t, 3, 'registry={[1]={[1]="Hello",[2]=<TabButton>}}')
end)

-- atlasAddModalButton has no native counterpart: editable only, asserted
-- against its source (registry entry first, button width from the third
-- argument, click forwards (a, b, c) to modalController.Modal).
test("section API: AddModal (editable only; no native counterpart)", function()
    assert(Native.atlasAddModalButton == nil, "native backend unexpectedly has AddModal")
    local t = Integration.sectionApi(F, newContext(), true)
    expect(t, 2, 'modal button size=UDim2(0,90,0,20) modal calls={[1]={["n"]=3,[1]="a",[2]="b",[3]="c"}}')
    expect(t, 4, 'registry={[1]={[1]="Hello",[2]=<TabButton>},[2]={[1]="Open",[2]=<TabButton>}}')
end)

-- Cells really are shared: a native hover handler must see a selection made
-- by an editable switch handler (and the reverse) through one Cell object.
test("Cell interop: native and editable closures share one Cell", function()
    newContext()
    local tweenService = Roblox.newTweenService()
    local selected = F.Cell.new(nil)
    local current = F.Cell.new(nil)
    local a = Roblox.Instance.make("TextButton", { Name = "A" })
    local nativeHover = Native.atlasCreateHoverHighlightHandler(selected, a, tweenService)
    nativeHover()
    assert(#tweenService.log == 1, "native hover should tween an unselected button")
    current.value = Roblox.Instance.make("Frame", { Name = "Old" })
    selected.value = Roblox.Instance.make("TextButton", { Name = "B" })
    F.atlasSwitchSelectedTab(current, selected, a, F.Cell.new(nil), tweenService, Roblox.Instance.make("Frame", { Name = "New" }), Roblox.Instance.make("Frame"), false, false, nil)()
    assert(selected.value == a, "editable switch did not write the shared Cell")
    nativeHover()
    assert(#tweenService.log == 3, "native hover must now see A as selected (no tween)")
    local nativeSwitch = Native.atlasSwitchSelectedTab(current, selected, selected.value, F.Cell.new(nil), tweenService, nil, nil, false, false, nil)
    nativeSwitch() -- clicking the selected tab: no-op
    assert(#tweenService.log == 3 and selected.value == a, "native switch on selected tab must be a no-op")
end)

-- Controls: the scenarios must reject builds known to be wrong.
-- ByValue = the decompiler's semantics: every shared Cell is read once when
-- the factory is called (what the by-value parameters of original.lua.txt
-- do). Unpatched = renamed source without the spec patches.
local ByValue = {}
for _, entry in ipairs(Manifest) do
    ByValue[entry.name] = function(...)
        local args = table.pack(...)
        for _, i in ipairs(entry.cells) do
            args[i] = args[i] and args[i].value
        end
        return Decompiled[entry.name](table.unpack(args, 1, args.n))
    end
end

-- Must run to completion and produce a different trace (an error would
-- prove nothing about behaviour).
local function differs(backend, scenario, ...)
    local ok, out = pcall(run, backend, scenario, ...)
    assert(ok, "control run raised an error: " .. tostring(out))
    return out ~= run(F, scenario, ...)
end
for _, sc in ipairs({ { "tabBar", false }, { "windowDrag" }, { "optionRecords", "Gumdrops" }, { "multiSelect", "Planters" }, { "cancelMoveTo" } }) do
    test("control: by-value (decompiled) Cells fail scenario " .. sc[1], function()
        assert(differs(ByValue, sc[1], sc[2]), "decompiled semantics produced the same trace")
    end)
end
test("control: unpatched build fails scenario cancelMoveTo", function()
    assert(differs(Unpatched, "cancelMoveTo"), "unpatched build produced the same trace")
end)

print(string.format("\nintegration: %d passed, %d failed", passed, failed))
if failed > 0 then
    error("integration test failures", 0)
end
