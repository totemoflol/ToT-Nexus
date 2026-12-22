--[[
    Features/Misc/AutoItems.lua
    Uses the selected inventory items every `items.interval` seconds
    (Atlas "material usage": Stinger, Gumdrops, Snowflake, Enzymes, Oil ...,
    PlayerActivesCommand { Name = item }).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local GameModules = require("Game/GameModules")
local Remotes = require("Game/Remotes")

local AutoItems = {}

local lastUse = {}

local function step()
    local interval = math.max(Config.get("items.interval"), 1)
    for _, item in ipairs(Util.setToList(Config.get("items.list"))) do
        if os.clock() - (lastUse[item] or -math.huge) >= interval then
            lastUse[item] = os.clock()
            local count, known = GameModules.itemCount(item)
            if known and count <= 0 then
                Logger.warnEvery(1800, ("Auto Items: you have no %s left"):format(item))
            else
                local ok, err = Remotes.useItem(item)
                if ok then
                    Logger.debug("Used " .. item)
                else
                    Logger.warn("Could not use " .. item .. ": " .. tostring(err))
                end
                task.wait(0.3)
            end
        end
    end
end

function AutoItems.init()
    Binder.toggle("items.autouse", function()
        table.clear(lastUse)
        TaskManager:Loop("items.autouse", 1, step)
    end, function()
        TaskManager:Cancel("items.autouse")
    end)
end

return AutoItems
