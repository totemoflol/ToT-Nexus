--[[
    Tabs/Notes.lua
    The short notes in the rows of features (`Detail` in UI/Controls/Feature): what is set inside the
    mini window, so it need not be opened to look.

        Detail = Notes.on(ITEMS)                 "7 on" for a list of { Flag = ... } (chips), "" for none
        Detail = Notes.value("vars.walkspeed")   the value of a setting; a suffix or a function(value) may follow
        Detail = Notes.names("toys.nectars")     the ticked names of a set, two at most
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Util = require("Core/Util")

local Notes = {}

function Notes.on(items)
    return function()
        local count = 0
        for _, item in ipairs(items) do
            local value = item.Flag and Config.get(item.Flag)
            if item.Member then
                value = type(value) == "table" and value[item.Member]
            end
            count += value == true and 1 or 0
        end
        return count > 0 and count .. " on" or ""
    end
end

function Notes.value(flag, format)
    return function()
        local value = Config.get(flag)
        if type(format) == "function" then
            return format(value)
        end
        return tostring(value) .. (format or "")
    end
end

function Notes.names(flag, none)
    return function()
        local set = Config.get(flag)
        return Util.countSet(set) > 0 and Util.summarizeSet(set, 2) or none or ""
    end
end

return Notes
