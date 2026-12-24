--[[
    Features/Misc/FpsLimit.lua
    FPS Limit (Settings > Performance, special.fpslimit; 0 = none). Several accounts on one device: each client
    takes all it can get, so the one in front runs at 60 and the others crawl. With a limit each, the
    device has something left for all of them. Not below 10: Roblox simulates at most 1/15 s per frame,
    so under 15 frames a second everything on the client slows down.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binder = require("Features/Binder")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")

local FpsLimit = {}

local LOWEST = 10

local before = nil -- the limit the executor had

local function apply(limit)
    limit = tonumber(limit) or 0
    if limit <= 0 then
        if before then
            pcall(Env.setfpscap, before)
            before = nil
        end
        return
    end
    if not Env.setfpscap then
        Logger.warn("FPS Limit: this executor cannot limit the frame rate")
        return
    end
    if not before then
        local ok, now = pcall(Env.getfpscap or function() end)
        before = ok and tonumber(now) or 60
    end
    pcall(Env.setfpscap, math.max(limit, LOWEST))
end

function FpsLimit.possible()
    return Env.setfpscap ~= nil
end

function FpsLimit.init()
    Binder.watch("special.fpslimit", apply)
    TaskManager:Add("fpslimit", function()
        apply(0) -- unload: as it was
    end)
end

return FpsLimit
