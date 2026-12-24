--[[
    ToT Hub for Flee the Facility (place 893973440)

        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/FTF/Main.lua"))()

    Games/FTF/Main.lua is one file made by Research/build.py from Games/FTF/src and the window parts of the
    Bee Swarm script (Games/BSS/src); edit those, not the finished file. Every file in there is a module that gets
    the loader below as its first argument. Running the script again replaces the running copy, and so does a new
    version on GitHub (Games/FTF/Version.lua); getgenv().ToTFleeFacility.Stop() ends it.
]]

local globals = (type(getgenv) == "function" and getgenv()) or _G
local MODULES = nil -- @@MODULES@@

if game.PlaceId ~= 893973440 then
    error("This script is for Flee the Facility", 0)
end
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local gameRequire = require

-- context: from the hub { status = function(text, seconds) end }, from the copy before it
-- { update = { From, Hidden, Minimized } }, or nothing.
local function run(context)
    context = type(context) == "table" and context or {}
    if type(globals.ToTFleeFacility) == "table" then
        pcall(globals.ToTFleeFacility.Stop)
        globals.ToTFleeFacility = nil
    end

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

    globals.ToTFleeFacility = load("App")({
        status = function(text)
            if type(context.status) == "function" then
                context.status(text, 30)
            end
        end,
        run = run,
        update = context.update,
    })
    return globals.ToTFleeFacility
end

return run(...)
