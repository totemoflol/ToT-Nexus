--[[
    Features/Toys/StickerStacker.lua
    Activates the Sticker Stack with the selected item every N minutes
    (Atlas "Auto Sticker Stacker": StickerStackActivate("Tickets")).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Remotes = require("Game/Remotes")

local StickerStacker = {}

function StickerStacker.activate()
    local item = Config.get("toys.stackselect")
    local ok, err = Remotes.event("StickerStackActivate", item)
    if ok then
        Logger.info("Doing Sticker Stacker (" .. tostring(item) .. ")")
    else
        Logger.warn("Sticker Stacker failed: " .. tostring(err))
    end
    return ok
end

function StickerStacker.init()
    Binder.toggle("toys.stickerstacker", function()
        TaskManager:Loop("toys.stickerstacker", function()
            return math.max(Config.get("toys.stackinterval"), 1) * 60
        end, StickerStacker.activate)
    end, function()
        TaskManager:Cancel("toys.stickerstacker")
    end)
end

return StickerStacker
