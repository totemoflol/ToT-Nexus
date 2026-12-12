--!nonstrict
-- Generic native differential for every editable factory that has a native
-- counterpart in the captured working build (editable/factory-manifest.lua,
-- `generic = true`).
--
-- Both sides receive recording proxies (harness/recorder.lua) for every
-- parameter and every non-standard global, are run with the same six
-- argument variants (five constants, then proxies), then every function they handed to a proxy (Connect
-- callbacks, task.spawn bodies, hook replacements, ...) is run once. Each
-- side's log of observable operations (field reads/writes, calls, returned
-- values, final shared-cell values) must be identical.
--
-- Native side: upvalues built by Runtime.ref (shared register = cell) /
-- Runtime.val, exactly as the CLOSURE opcode does; zero-upvalue natives are
-- instantiated as VMT[key](VMT)(). Editable side: Cell objects for the spec's
-- Cell parameters, plain values otherwise.
--
-- What this proves: same operations in the same order for these inputs.
-- What it does not: proxies are always truthy and never equal to strings or
-- numbers, so branches taken only for specific values are not exercised.
-- The hand-written scenarios in test-editable.luau cover those for the
-- factories that matter most. Offline only; nothing here ran in Roblox.

local Runtime = require("../runtime/atlas-lifter-runtime")
local VMT = require("./.generated/vm_table")
local Fixtures = require("./fixtures/native_templates")
local F = require("../editable/atlas-factories")
local Manifest = require("../editable/factory-manifest")
local Recorder = require("../harness/recorder")
local Decompiled = require("./.generated/atlas-factories-decompiled")
local Unpatched = require("./.generated/atlas-factories-unpatched")
local Cell = F.Cell

local passed, failed = 0, 0
local function report(ok, name, why)
    if ok then
        passed += 1
        print("PASS  " .. name)
    else
        failed += 1
        print("FAIL  " .. name .. "\n      " .. tostring(why))
    end
end

-- Globals the factories read that are not Luau builtins. Every one becomes a
-- proxy on both sides. The vm_table generator gives the native side local
-- UDim2/Vector2/Color3 stubs; the editable side gets identical ones.
local PROXIED = {
    "workspace", "game", "task", "Enum", "TweenInfo", "Instance", "UserSettings", "require",
    "hookfunction", "isfunctionhooked", "restorefunction", "newcclosure",
    "setthreadidentity", "getthreadidentity", "setclipboard",
    "stopMovement", "removelinks", "current",
}
local function stub(name)
    return { new = function(...) return { __stub = name, ... } end }
end

local function install(env, R, editable)
    for _, g in ipairs(PROXIED) do
        env[g] = R.proxy(g)
    end
    env.os = { clock = function() return 1000 end, time = function() return 2000 end }
    if editable then
        env.UDim2, env.Vector2, env.Color3 = stub("UDim2"), stub("Vector2"), stub("Color3")
    end
end

local function norm(e)
    return (string.gsub(tostring(e), "^[^:\n]*:%d+: ", ""))
end

-- Sentinel variant: the closure's own arguments are fresh proxies (an
-- instance, an input object, ...), so code that indexes its argument runs.
local PROXY_ARGS = { n = 0 }

local function run(entry, side, variant, module)
    local R = Recorder.new()
    local n = #entry.params
    local kinds = {}
    for i, k in string.gmatch(entry.native.usage, "(%d+):(%a+)") do
        kinds[tonumber(i)] = k
    end
    local isCell = {}
    for _, i in ipairs(entry.cells) do
        isCell[i] = true
    end
    local args = {}
    for i = 1, n do
        args[i] = R.proxy("p" .. i)
    end

    local closure, readCell
    if side == "native" then
        local key = entry.native.key
        install(getfenv(VMT[key]), R, false)
        if entry.native.usage == "none" then
            closure = VMT[key](VMT)()
        else
            local fx = assert(Fixtures[key], "no fixture for native " .. key)
            local frame = Runtime.newFrame()
            local d = {}
            for i = 1, n do
                if kinds[i] == "cell" then
                    frame.registers[i] = args[i]
                    d[i] = Runtime.ref(i)
                else
                    d[i] = Runtime.val(args[i])
                end
            end
            closure = Runtime.instantiate(Runtime.template(VMT, key, fx.slot, fx.argc), frame, d)
            readCell = function(i) return frame.registers[i] end
        end
    else
        module = module or F
        if module == Decompiled then
            isCell = {} -- the decompiler's by-value parameters
        end
        install(getfenv(module[entry.name]), R, true)
        local a = {}
        for i = 1, n do
            a[i] = isCell[i] and Cell.new(args[i]) or args[i]
        end
        closure = module[entry.name](table.unpack(a, 1, n))
        readCell = function(i)
            if isCell[i] then
                return a[i].value
            end
            return args[i]
        end
    end

    if variant == PROXY_ARGS then
        variant = table.pack(R.proxy("a1"), R.proxy("a2"), R.proxy("a3"))
    end
    local res = table.pack(pcall(closure, table.unpack(variant, 1, variant.n)))
    local out = {}
    for i = 2, res.n do
        out[#out + 1] = res[1] and R.describe(res[i]) or norm(res[i])
    end
    table.insert(R.log, "return " .. tostring(res[1]) .. " " .. table.concat(out, ", "))
    local i = 1
    while i <= #R.callbacks and i <= 12 do
        local cb = R.callbacks[i]
        local ok, err = pcall(cb.fn, R.proxy("cb" .. i .. "a"), R.proxy("cb" .. i .. "b"))
        table.insert(R.log, "callback " .. i .. " of " .. cb.owner .. " -> " .. tostring(ok) .. (ok and "" or (" " .. norm(err))))
        i += 1
    end
    -- Shared state after the run: the native cells (= register values).
    for j = 1, n do
        if kinds[j] == "cell" then
            table.insert(R.log, "cell " .. j .. " = " .. R.describe(readCell(j)))
        end
    end
    return table.concat(R.log, "\n"), #R.log
end

local variants = { table.pack(), table.pack(false), table.pack(true), table.pack(1), table.pack("Tween"), PROXY_ARGS }

-- The editable Cell parameters must be exactly the native cell upvalues that
-- are written by the function (cells that are only read can stay values).
local function cellCheck(entry)
    local kinds = {}
    for i, k in string.gmatch(entry.native.usage, "(%d+):(%a+)") do
        kinds[tonumber(i)] = k
    end
    for _, i in ipairs(entry.cells) do
        if kinds[i] ~= "cell" then
            return false, "editable Cell parameter " .. i .. " is a native " .. tostring(kinds[i])
        end
    end
    return true
end

local checked, skipped, opsTotal = 0, {}, 0
for _, e in ipairs(Manifest) do
    if not e.generic then
        table.insert(skipped, e.name .. (e.native and " (native " .. e.native.key .. ", not generic)" or ""))
        continue
    end
    checked += 1
    local ok, why = cellCheck(e)
    if ok then
        for vi, v in ipairs(variants) do
            local a, na = run(e, "native", v)
            local b = run(e, "editable", v)
            opsTotal += na
            if a ~= b then
                ok = false
                local la, lb = string.split(a, "\n"), string.split(b, "\n")
                for k = 1, math.max(#la, #lb) do
                    if la[k] ~= lb[k] then
                        why = "variant " .. vi .. " op " .. k .. "\n        native  : " .. tostring(la[k]) .. "\n        editable: " .. tostring(lb[k])
                        break
                    end
                end
                break
            end
        end
    end
    report(ok, "generic differential " .. e.name .. " vs native [" .. e.native.key .. "]", why)
end

-- Sensitivity: the same comparison must REJECT builds known to be wrong,
-- otherwise passing it would mean nothing.
--  * decompiled build (no Cells): shared-state writes are lost;
--  * unpatched build: dropped statement / reordered reads come back.
local function diverges(e, module)
    for _, v in ipairs(variants) do
        if run(e, "native", v) ~= run(e, "editable", v, module) then
            return true
        end
    end
    return false
end
local cellEntries, cellCaught, missed = 0, 0, {}
for _, e in ipairs(Manifest) do
    if e.generic and #e.cells > 0 then
        cellEntries += 1
        if diverges(e, Decompiled) then
            cellCaught += 1
        else
            table.insert(missed, e.name)
        end
    end
end
print(string.format("control: decompiled (no-Cell) build diverges from native for %d of %d Cell factories", cellCaught, cellEntries))
if #missed > 0 then
    print("  not caught here (the stale value only shows once another closure or a specific input changes the shared state; the hand-written controls in test-editable.luau cover these): " .. table.concat(missed, ", "))
end
report(cellCaught > 0, "control: generic differential rejects the no-Cell decompiled build", "no divergence detected")
for _, name in ipairs({ "atlasCancelMoveToFinishedTask", "atlasApplyAntiLagTextures" }) do
    local entry
    for _, e in ipairs(Manifest) do
        if e.name == name then
            entry = e
        end
    end
    report(entry ~= nil and diverges(entry, Unpatched), "control: unpatched " .. name .. " diverges from native", "unpatched build matched native")
end

-- The similarity matcher once paired these factories with the wrong native
-- (they differ only in a constant: true/false, 0/1, true/nil). The spec now
-- pins the right one; the comparison must reject each old pairing.
local WRONG_PAIRINGS = {
    { "atlasSetBackgroundOpaque", 6131, "1:value" },
    { "atlasDisableInstance", 5651, "1:value" },
    { "atlasEnableWorldTouchTriggers", 12797, "none" },
    { "atlasTrackInstanceByDisplayName", 10161, "1:value 2:cell" },
}
for _, w in ipairs(WRONG_PAIRINGS) do
    local wrong
    for _, e in ipairs(Manifest) do
        if e.name == w[1] then
            wrong = table.clone(e)
            wrong.native = { key = w[2], usage = w[3] }
        end
    end
    report(wrong ~= nil and diverges(wrong, F), "control: " .. w[1] .. " vs the old wrong pairing [" .. w[2] .. "] diverges", "wrong pairing matched")
end

print(string.format("\n%d factories compared against native (%d logged operations on the native side)", checked, opsTotal))
print(#skipped .. " factories have no native counterpart to compare against:")
for _, s in ipairs(skipped) do
    print("  - " .. s)
end
print(string.format("\ngeneric differential: %d passed, %d failed", passed, failed))
if failed > 0 then
    error("generic differential failures", 0)
end
