--!nonstrict
-- Tests for runtime/atlas-lifter-runtime.luau against the CAPTURED interpreter.
--
-- tests/run-tests.sh builds .generated/vm_table.luau from the unmodified
-- recovery/atlas-recovered-vm.lua by cutting the final `:ul(...)` boot call,
-- so the interpreter table is loaded but the VM is never started and no Atlas
-- code runs except the individual native templates exercised below.

local Runtime = require("../runtime/atlas-lifter-runtime")
local VMT = require("./.generated/vm_table")
local Fixtures = require("./fixtures/native_templates")
local Reconstructed = require("../reconstructed/atlas-native-templates")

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

local function collectNative(f, s, c)
    local out = {}
    for k, v in f, s, c do
        out[#out + 1] = tostring(k) .. "=" .. tostring(v)
    end
    return table.concat(out, ",")
end

-- Drive a TFORPREP/TFORLOOP pair exactly like the interpreter does.
local function collectWith(step)
    local out = {}
    while true do
        local more, k, v = step()
        if not more then
            break
        end
        out[#out + 1] = tostring(k) .. "=" .. tostring(v)
    end
    return table.concat(out, ",")
end

-- Template source under test: the captured VM table, or the reconstructed
-- (StyLua-formatted) file. Section 3/4 tests run once against each.
local templateSource = VMT
local function template(key)
    local fx = Fixtures[key]
    assert(fx, "no fixture for template " .. key)
    return Runtime.template(templateSource, key, fx.slot, fx.argc)
end

-------------------------------------------------------------------------------
-- 1. U is the captured E.vl
-------------------------------------------------------------------------------

test("captured interpreter exposes vl, coroutine.wrap at [119], coroutine.yield at [47]", function()
    eq(type(VMT.vl), "function", "E.vl")
    eq(VMT[119], coroutine.wrap, "E[119]")
    eq(VMT[47], coroutine.yield, "E[47]")
end)

local iteratorCases = {
    { "pairs over array", function() return ipairs({ "a", "b", "c" }) end },
    { "pairs over map", function() return next, { x = 1 }, nil end },
    { "empty table", function() return next, {}, nil end },
    { "string.gmatch", function() return string.gmatch("one two three", "%a+") end },
    { "stateful closure", function()
        local i = 0
        return function()
            i += 1
            if i <= 3 then
                return i, i * i
            end
            return nil
        end
    end },
}

for _, case in ipairs(iteratorCases) do
    test("captured vl == Runtime.U == native for: " .. case[1], function()
        local expected = collectNative(case[2]())

        local captured = coroutine.wrap(VMT.vl)
        captured(VMT, case[2]())
        eq(collectWith(captured), expected, "captured vl")

        eq(collectWith(Runtime.forPrep(case[2]())), expected, "Runtime.forPrep")
    end)
end

-------------------------------------------------------------------------------
-- 2. The Pass 5 rendering of TFORPREP is broken as written
-------------------------------------------------------------------------------

test("Pass 5 TFORPREP text (three separate coroutine.wrap(U)) fails on first TFORLOOP", function()
    local U, E = VMT.vl, VMT
    local __vm = Runtime.__vm
    local items = { 10, 20 }
    -- Verbatim shape of e.g. pass5 lines 985-988:
    coroutine.wrap(U)(__vm(E), ipairs(items))
    local scratchVal10 = coroutine.wrap(U)
    local wrapFn = coroutine.wrap(U)
    local ok = pcall(function()
        local more, k, v = wrapFn() -- unprimed: vl runs with E == nil
        return more, k, v
    end)
    eq(ok, false, "unprimed coroutine should error (E[47] on nil)")
    eq(type(scratchVal10), "function")
end)

test("repaired TFORPREP (one coroutine, primed, reused) iterates correctly", function()
    local U, E = VMT.vl, VMT
    local step = coroutine.wrap(U)
    step(E, ipairs({ 10, 20 }))
    eq(collectWith(step), "1=10,2=20")
end)

-------------------------------------------------------------------------------
-- 3. Native templates through __closure with ref / up / val
-------------------------------------------------------------------------------

test("every catalogued native template instantiates with its recorded slot/argc", function()
    local count = 0
    for key, fx in pairs(Fixtures) do
        local tpl = Runtime.template(VMT, key, fx.slot, fx.argc)
        -- 64 dummy cells: enough for any template, never executed.
        local ups = {}
        for i = 1, 64 do
            ups[i] = { [5] = 1, [6] = {} }
        end
        local fn = Runtime.__closure(tpl, ups)
        assert(type(fn) == "function", "template " .. key .. " returned " .. type(fn))
        count += 1
    end
    assert(count >= 170, "expected the full catalogue, got " .. count)
end)

local function templateBehaviourTests(label)
test(label .. ": ref(): [8190] writes through an open cell into the frame register", function()
        local frame = Runtime.newFrame()
        frame.registers[3] = "old"
        local setter = Runtime.instantiate(template(8190), frame, { Runtime.ref(3) })
        setter("new")
        eq(frame.registers[3], "new", "open cell write")
    end)
    
    test(label .. ": RETURN closes cells: later writes no longer reach the register", function()
        local frame = Runtime.newFrame()
        frame.registers[3] = "old"
        local setter = Runtime.instantiate(template(8190), frame, { Runtime.ref(3) })
        local cell = frame.open[3]
        setter("before close")
        Runtime.closeFrame(frame)
        assert(Runtime.isClosed(cell), "cell should be closed")
        eq(cell[4], "before close", "closed cell captured the last register value")
        setter("after close")
        eq(frame.registers[3], "before close", "register untouched after close")
        eq(Runtime.cellGet(cell), "after close", "closure keeps its own closed value")
    end)
    
    test(label .. ": two closures capturing the same register share one cell", function()
        local frame = Runtime.newFrame()
        local seen
        frame.registers[1] = function(value)
            seen = value
        end
        frame.registers[2] = 42
        -- [10442]: return function() s[6][s[5]](M[6][M[5]]) end  (cell, cell)
        local caller = Runtime.instantiate(template(10442), frame, { Runtime.ref(1), Runtime.ref(2) })
        local setter = Runtime.instantiate(template(8190), frame, { Runtime.ref(2) })
        caller()
        eq(seen, 42)
        setter(99)
        caller()
        eq(seen, 99, "setter and caller must alias register 2")
    end)
    
    test(label .. ": up(): a forwarded cell stays shared with its owner", function()
        local frame = Runtime.newFrame()
        frame.registers[5] = 1
        local owned = Runtime.buildUpvalues(frame, { Runtime.ref(5) })[1]
        local inner = Runtime.newFrame()
        local setter = Runtime.instantiate(template(8190), inner, { Runtime.up(owned) })
        setter(7)
        eq(frame.registers[5], 7, "write through forwarded cell")
    end)
    
    test(label .. ": val(): [88] receives the instance by value", function()
        local frame = Runtime.newFrame()
        local gui = { BackgroundTransparency = 0 }
        local fade = Runtime.instantiate(template(88), frame, { Runtime.val(gui) })
        fade()
        eq(gui.BackgroundTransparency, 1)
    end)
    
    test(label .. ": val() + val(): [16324] stores key and calls refresh", function()
        local frame = Runtime.newFrame()
        local record, refreshed = {}, 0
        local fn = Runtime.instantiate(template(16324), frame, {
            Runtime.val(record),
            Runtime.val(function()
                refreshed += 1
            end),
        })
        fn("F")
        eq(record.key, "F")
        eq(refreshed, 1)
    end)
    
    -------------------------------------------------------------------------------
    -- 4. Decompiled factories lose cell writes (behavioural difference)
    -------------------------------------------------------------------------------
    
    test(label .. ": [7454] native slider registration creates the registry IN the parent's cell", function()
        local frame = Runtime.newFrame()
        local slider = {}
        frame.registers[4] = nil -- shared drag registry not created yet
        local register = Runtime.instantiate(template(7454), frame, { Runtime.ref(4), Runtime.val(slider) })
        register()
        eq(type(frame.registers[4]), "table", "registry must be created in the parent register")
        eq(frame.registers[4][slider], "slider")
    end)
end

templateBehaviourTests("captured VM")
templateSource = Reconstructed
templateBehaviourTests("reconstructed file")
templateSource = VMT

test("Pass 5 atlasRegisterSliderTarget (decompiled) drops that write", function()
    -- Verbatim from pass5-loadspread.lua.txt lines 445-450.
    local function atlasRegisterSliderTarget(dragTargetState, sliderControl)
        return function()
            dragTargetState = dragTargetState or {}
            dragTargetState[sliderControl] = "slider"
        end
    end
    local u6 = nil
    local slider = {}
    atlasRegisterSliderTarget(u6, slider)()
    eq(u6, nil, "decompiled factory cannot write back to the caller's upvalue")
end)

test("reconstructed file holds exactly the catalogued templates, all instantiable", function()
    local n = 0
    for key, fx in pairs(Fixtures) do
        assert(type(Reconstructed[key]) == "function", "missing template " .. key)
        local ups = {}
        for i = 1, 64 do
            ups[i] = { [5] = 1, [6] = {} }
        end
        assert(type(Runtime.__closure(Runtime.template(Reconstructed, key, fx.slot, fx.argc), ups)) == "function")
        n += 1
    end
    for key in pairs(Reconstructed) do
        assert(type(VMT[key]) == "function", "reconstructed key not in captured VM: " .. tostring(key))
    end
    assert(n >= 170)
end)

-------------------------------------------------------------------------------

print(string.format("\n%d passed, %d failed", passed, failed))
if failed > 0 then
    error("runtime tests failed", 0)
end
