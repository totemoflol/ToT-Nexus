--!nonstrict
--=============================================================================
-- Native backend: the factories of the CAPTURED working build, exposed with
-- the editable factories' calling convention (harness wiring, not Atlas).
--
-- NativeBackend.new(deps) returns a table name -> factory for every manifest
-- entry with a usable native template (`generic = true`). Calling
-- backend.atlasX(args...) takes exactly the arguments editable
-- Factories.atlasX takes and returns the native closure:
--   * an editable Cell argument is handed to the native code as the cell
--     itself: the upvalue {[5] = "value", [6] = cell} reads and writes
--     cell.value, so native and editable closures can share one Cell;
--   * a by-value argument for a native `cell` upvalue is boxed in a private
--     cell (the editable side proved by tests that it is never written);
--   * other arguments are passed by value, as Runtime.val.
-- Zero-upvalue natives are instantiated as VMT[key](VMT)().
--
-- deps = { Runtime = ..., VMT = ..., Fixtures = ..., Manifest = ... }
--=============================================================================

local NativeBackend = {}

function NativeBackend.new(deps)
    local Runtime, VMT, Fixtures = deps.Runtime, deps.VMT, deps.Fixtures
    local backend = { missing = {} }
    for _, entry in ipairs(deps.Manifest) do
        if not entry.generic then
            backend.missing[entry.name] = entry.native and "native template not instantiable" or "no native counterpart"
            continue
        end
        local key = entry.native.key
        local kinds = {}
        for i, k in string.gmatch(entry.native.usage, "(%d+):(%a+)") do
            kinds[tonumber(i)] = k
        end
        local isCell = {}
        for _, i in ipairs(entry.cells) do
            isCell[i] = true
        end
        local n = #entry.params
        backend[entry.name] = function(...)
            if entry.native.usage == "none" then
                return VMT[key](VMT)()
            end
            local args = table.pack(...)
            local fx = assert(Fixtures[key], "no fixture for native " .. key)
            local descriptors = {}
            for i = 1, n do
                if isCell[i] then
                    descriptors[i] = Runtime.up({ [5] = "value", [6] = args[i] })
                elseif kinds[i] == "cell" then
                    descriptors[i] = Runtime.up({ [5] = 1, [6] = { args[i] } })
                else
                    descriptors[i] = Runtime.val(args[i])
                end
            end
            return Runtime.instantiate(Runtime.template(VMT, key, fx.slot, fx.argc), Runtime.newFrame(), descriptors)
        end
    end
    -- Native functions run in the vm_table module's environment; this is the
    -- function harness/env.lua installs globals through.
    for _, entry in ipairs(deps.Manifest) do
        if entry.generic then
            backend.envFunction = VMT[entry.native.key]
            break
        end
    end
    return backend
end

return NativeBackend
