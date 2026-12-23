--!nonstrict
--=============================================================================
-- TEST DOUBLES for executor (exploit runtime) functions used by factories.
-- Not Atlas code. Each records its calls; none reaches into a real process.
--=============================================================================

local Executor = {}

function Executor.new()
    local state = { identity = 2, clipboard = nil, hooks = {}, log = {} }
    local g = {}
    function g.newcclosure(fn)
        table.insert(state.log, "newcclosure")
        return function(...)
            return fn(...)
        end
    end
    function g.hookfunction(target, replacement)
        table.insert(state.log, "hookfunction")
        table.insert(state.hooks, { target = target, replacement = replacement })
        return target
    end
    function g.isfunctionhooked(target)
        for _, h in ipairs(state.hooks) do
            if h.target == target then
                return true
            end
        end
        return false
    end
    function g.restorefunction(target)
        table.insert(state.log, "restorefunction")
    end
    function g.setthreadidentity(n)
        state.identity = n
    end
    function g.getthreadidentity()
        return state.identity
    end
    function g.setclipboard(text)
        state.clipboard = text
    end
    return g, state
end

return Executor
