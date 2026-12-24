--[[
    Features/Misc/AutoItems.lua
    Use Materials (Extras): uses the ticked items by itself (PlayerActivesCommand { Name = item }).

    An item is used again when
      * its buff has run out: an Oil works for 10 minutes, a second one meanwhile would be wasted (Game's
        own timer, GameModules.buffLeft). A buff that covers it counts too: a Super Smoothie has the Oil,
        the Enzymes, the Glue and the extracts in it;
      * its cooldown is over (Glitter: 15 minutes);
      * and items.interval seconds have passed: the only rule for what gives no buff, such as Gumdrops.
    One use at a time; when several are due the one that covers the others goes first.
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

local GAP, BUFF_GAP = 0.3, 3 -- s to the next use: the game counts a new buff a moment after the item was used
local lastUse = {} -- item -> os.clock()

-- Seconds until `item` is to be used again; 0 or less: now.
local function due(item)
    local wait = math.max(tonumber(Config.get("items.interval")) or 60, 1)
    local active = GameModules.active(item)
    local buff = GameModules.buffLeft(item)
    wait = math.max(wait, active and tonumber(active.Cooldown) or 0)
    return math.max((lastUse[item] or -math.huge) + wait - os.clock(), buff or 0)
end

local function step()
    local best, covers = nil, -1
    for _, item in ipairs(Util.setToList(Config.get("items.list"))) do
        if due(item) <= 0 then
            local count, known = GameModules.itemCount(item)
            if known and count <= 0 then
                lastUse[item] = os.clock()
                Logger.warnEvery(1800, ("Use Materials: you have no %s left"):format(item))
            else
                local seconds = GameModules.buffSeconds(item) or 0 -- the drinks that cover others last longest
                if seconds > covers then
                    best, covers = item, seconds
                end
            end
        end
    end
    if not best then
        return
    end
    lastUse[best] = os.clock()
    local ok, err = Remotes.useItem(best)
    if ok then
        Logger.debug("Used " .. best)
    else
        Logger.warn("Could not use " .. best .. ": " .. tostring(err))
    end
    task.wait(covers > 0 and BUFF_GAP or GAP)
end

function AutoItems.init()
    Binder.toggle("items.autouse", function()
        table.clear(lastUse)
        TaskManager:Loop("items.autouse", 1, function()
            step()
        end)
    end, function()
        TaskManager:Cancel("items.autouse")
    end)
end

return AutoItems
