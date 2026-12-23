--!nonstrict
--=============================================================================
-- TEST DOUBLES for Atlas's own helper objects whose source is MISSING.
--
-- The real task manager, notifier and hook registry are created by VM
-- prototypes that are not in readable form (data/missing-prototypes.txt).
-- Nothing below is recovered Atlas code. Each double implements only the
-- contract the readable factories and lifted handlers rely on, and records
-- every call so tests can assert on it. Where the contract does not say what
-- the real object does, the double does the minimum and the assumption is
-- written next to it.
--=============================================================================

local Doubles = {}

-- Task manager ------------------------------------------------------------
-- Contract (15 editable factories, handlers 211/212/...):
--   manager:Add(name, value)   value is an RBXScriptConnection or a function
--   manager:Get(name)          truthy while `name` is registered
--   manager:Cancel(name)       ends `name`
-- ASSUMPTIONS (not visible in readable source):
--   * Cancel disconnects a registered connection and forgets the entry;
--   * a registered function is NOT started automatically (whether the real
--     manager spawns, loops or defers it is unknown); tests call
--     manager:RunTask(name) explicitly.
function Doubles.newTaskManager()
    local manager = { tasks = {}, log = {} }
    function manager:Add(name, value)
        table.insert(self.log, "Add " .. tostring(name))
        self.tasks[name] = value
    end
    function manager:Get(name)
        table.insert(self.log, "Get " .. tostring(name))
        return self.tasks[name]
    end
    function manager:Cancel(name)
        table.insert(self.log, "Cancel " .. tostring(name))
        local value = self.tasks[name]
        if type(value) == "table" and value.Disconnect then
            value:Disconnect()
        end
        self.tasks[name] = nil
    end
    function manager:RunTask(name, ...)
        return assert(self.tasks[name], "no task " .. tostring(name))(...)
    end
    return manager
end

-- Notifier ------------------------------------------------------------------
-- Contract (17 factories): notifier.Notify(title, text) -- dot call.
function Doubles.newNotifier()
    local notifier = { messages = {} }
    function notifier.Notify(title, text)
        table.insert(notifier.messages, { title, text })
    end
    return notifier
end

-- Hook registry ---------------------------------------------------------------
-- Contract (8 factories): registry.list[] holds restore records; dotted
-- fields (TokenSpawn, ClientCall, ...) hold original functions saved by the
-- hooks; :LocalFX / :DupedTokenSpawn are called as methods. The meaning of
-- those methods is not in readable source, so they only record the call.
function Doubles.newHookRegistry()
    local registry = { list = {}, calls = {} }
    return setmetatable(registry, {
        __index = function(_, k)
            return function(...)
                table.insert(registry.calls, k)
            end
        end,
    })
end

return Doubles
