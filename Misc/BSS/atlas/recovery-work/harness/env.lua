--!nonstrict
--=============================================================================
-- Installs globals into a module's environment (harness wiring, not Atlas).
--
-- In the Luau CLI each required module has its own sandboxed environment and
-- globals are not shared across require(). getfenv(fn) of any function the
-- module defines returns that environment; assigning keys there makes them
-- visible as globals to every function of the module. Do not setmetatable
-- the environment: that hides the builtins.
--=============================================================================

local Env = {}

function Env.install(anyFunctionOfModule, globals)
    local env = getfenv(anyFunctionOfModule)
    for k, v in pairs(globals) do
        env[k] = v
    end
    return env
end

-- Merge several global tables; later tables win.
function Env.merge(...)
    local out = {}
    for _, t in ipairs({ ... }) do
        for k, v in pairs(t) do
            out[k] = v
        end
    end
    return out
end

return Env
