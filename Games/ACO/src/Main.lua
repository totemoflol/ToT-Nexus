--[[
    ToT Hub for AFK Clone Obby (place 122834286334543)

        loadstring(game:HttpGet("https://raw.githubusercontent.com/totemoflol/ToT-Nexus/main/Games/ACO/Main.lua"))()

    Games/ACO/Main.lua is one file made by Research/build.py from Games/ACO/src and the window parts of the
    Bee Swarm script (Games/BSS/src); edit those, not the finished file. Every file in there is a module that gets
    the loader below as its first argument. Running the script again replaces the running copy, and so does a new
    version on GitHub (Games/ACO/Version.lua); getgenv().ToTCloneObby.Stop() ends it.
]]

local globals = (type(getgenv) == "function" and getgenv()) or _G
local MODULES = nil -- @@MODULES@@

if game.PlaceId ~= 122834286334543 then
    error("This script is for AFK Clone Obby", 0)
end
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local gameRequire = require

-- context: from the hub { status = function(text, seconds) end }, from the copy before it
-- { update = { From, Hidden, Minimized } }, or nothing.
local function run(context)
    context = type(context) == "table" and context or {}
    if type(globals.ToTCloneObby) == "table" then
        pcall(globals.ToTCloneObby.Stop)
        globals.ToTCloneObby = nil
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

    globals.ToTCloneObby = load("App")({
        status = function(text)
            if type(context.status) == "function" then
                context.status(text, 30)
            end
        end,
        run = run,
        update = context.update,
    })
    return globals.ToTCloneObby
end

return run(...)
