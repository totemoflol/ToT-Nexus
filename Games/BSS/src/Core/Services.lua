--[[
    Core/Services.lua
    Cached Roblox services. Use `Services.Players` instead of
    game:GetService("Players") so references are created (and cloneref'd) once.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")

local cache = {}

return setmetatable({}, {
    __index = function(_, serviceName)
        local cached = cache[serviceName]
        if cached then
            return cached
        end
        local service = Env.cloneref(game:GetService(serviceName))
        cache[serviceName] = service
        return service
    end,
})
