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

-- Returns the initial value and subscribes `applyToUi(value)` to config changes.
function Binding.attach(control, options, applyToUi)
    if not options.Flag then
        return options.Default
    end
    local value = Config.get(options.Flag)
    if value == nil then
        value = options.Default
    end
    local connection = Config.onChanged(options.Flag, function(newValue)
        if not control._writing then
            applyToUi(newValue)
        end
    end)
    control.Section.Window.Maid:Give(connection)
    return value
end

-- Writes a user change to the config and runs the control's callback.
function Binding.write(control, options, value)
    if options.Flag then
        control._writing = true
        local ok, err = pcall(Config.set, options.Flag, value)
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
