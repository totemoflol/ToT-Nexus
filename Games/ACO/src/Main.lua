--[[
    ToT Hub for AFK Clone Obby (place 122834286334543)

        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/ACO/Main.lua"))()

    Games/ACO/Main.lua is one file made by Research/ACO/build.py from Games/ACO/src and the window parts of the
    Bee Swarm script (Games/BSS/src); edit those, not the finished file. Every file in there is a module that gets
    the loader below as its first argument. Running the script again replaces the running copy;
    getgenv().ToTCloneObby.Stop() ends it.
]]

local context = ...
local globals = (type(getgenv) == "function" and getgenv()) or _G
local MODULES = nil -- @@MODULES@@

if game.PlaceId ~= 122834286334543 then
    error("This script is for AFK Clone Obby", 0)
end
if not game:IsLoaded() then
    game.Loaded:Wait()
end
if type(globals.ToTCloneObby) == "table" then
    pcall(globals.ToTCloneObby.Stop)
end

local gameRequire = require
local loaded = {}
local function load(name)
    if typeof(name) == "Instance" then -- one of the game's own modules
        return gameRequire(name)
    end
    local known = loaded[name]
    if not known then
        local module = MODULES[name]
        if not module then
            error("module " .. tostring(name) .. " is missing", 2)
        end
        known = { module(load) }
        loaded[name] = known
    end
    return known[1]
end

globals.ToTCloneObby = load("App")(function(text)
    if type(context) == "table" and type(context.status) == "function" then
        context.status(text, 30)
    end
end)
return globals.ToTCloneObby
