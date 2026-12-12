--[[
    UI/Binding.lua
    Connects a control to a setting (its `Flag`).

    * The control's initial value comes from the config (falling back to
      options.Default when the control has no Flag).
    * User changes are written to the config and passed to options.Callback.
    * Config changes from elsewhere (profile load, Stop Everything, another
      control) update the control.

    Features listen to the config, not to the controls, so loading a profile
    starts/stops features exactly like clicking the controls would.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")

local Binding = {}

-- With options.Member the control shows and edits one member of a set
-- setting ({ [name] = true }): Atlas has one toggle per dispenser or quest
-- giver where Atlas X keeps one list.
local function read(options, value)
    if options.Member then
        return type(value) == "table" and value[options.Member] == true
    end
    return value
end

-- Returns the initial value and subscribes `applyToUi(value)` to config changes.
--
-- options.Compute = { Flags = { ... }, Get = fn() -> value, Set = fn(value) }
-- shows a value worked out from several settings (Atlas's "Auto Royal
-- Jelly" is Atlas X's bee roller in Royal Jelly mode).
function Binding.attach(control, options, applyToUi)
    if options.Compute then
        for _, flag in ipairs(options.Compute.Flags) do
            control.Section.Window.Maid:Give(Config.onChanged(flag, function()
                if not control._writing then
                    applyToUi(options.Compute.Get())
                end
            end))
        end
        return options.Compute.Get()
    end
    if not options.Flag then
        return options.Default
    end
    local value = read(options, Config.get(options.Flag))
    if value == nil then
        value = options.Default
    end
    local connection = Config.onChanged(options.Flag, function(newValue)
        if not control._writing then
            applyToUi(read(options, newValue))
        end
    end)
    control.Section.Window.Maid:Give(connection)
    return value
end

-- Writes a user change to the config and runs the control's callback.
function Binding.write(control, options, value)
    if options.Compute then
        control._writing = true
        local ok, err = pcall(options.Compute.Set, value)
        control._writing = false
        if not ok then
            Logger.error(tostring(options.Text) .. ": " .. tostring(err))
        end
    elseif options.Flag then
        local stored = value
        if options.Member then
            local current = Config.get(options.Flag)
            stored = {}
            if type(current) == "table" then
                for key, member in pairs(current) do
                    stored[key] = member
                end
            end
            stored[options.Member] = value == true or nil
        end
        control._writing = true
        local ok, err = pcall(Config.set, options.Flag, stored)
        control._writing = false
        if not ok then
            Logger.error("Could not save " .. options.Flag .. ": " .. tostring(err))
        end
    end
    if options.Callback then
        task.spawn(function()
            local ok, err = pcall(options.Callback, value)
            if not ok then
                Logger.error(("%s: %s"):format(tostring(options.Text or options.Flag), tostring(err)))
            end
        end)
    end
end

return Binding
