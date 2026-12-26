--[[
    Configuration/ConfigManager.lua
    The settings: one flat list, saved in one file a moment after a change. Has the functions the shared window
    parts of the Bee Swarm script (Games/BSS/src/UI) ask for.

        Config.get(flag) / .set(flag, value) / .default(flag) / .onChanged(flag, fn) -> connection
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")

local HttpService = game:GetService("HttpService")
local SAVE_AFTER = 1 -- s

local DEFAULTS = {
    -- Player tab (Features/Body.lua, Features/Fly.lua, UI/FlyPanel.lua)
    ["player.walk"] = false,
    ["player.walkspeed"] = 40, -- studs a second; the game's own is 16
    ["player.jump"] = false,
    ["player.jumppower"] = 80, -- the game's own is 50
    ["player.noclip"] = false,
    ["player.infinitejump"] = false,
    ["player.btools"] = false,
    ["player.harddrag"] = false,
    ["fly.enabled"] = false, -- never kept: a start in mid-air would surprise (App.lua)
    ["fly.speed"] = 60,
    ["fly.key"] = "None",
    ["fly.gui"] = false, -- the small panel for phones
    ["fly.guiplace"] = {},

    -- Game tab (Features/World.lua)
    ["game.day"] = false,
    ["game.night"] = false,
    ["game.nofog"] = false,
    ["game.fullbright"] = false,
    ["game.waterwalk"] = false,
    ["game.nowater"] = false,
    -- Auto Buy tab (Features/AutoBuy.lua)
    ["buy.items"] = {}, -- { [label] = true }
    ["buy.amount"] = 1,
    ["buy.bybudget"] = false, -- as many as buy.budget pays for instead of buy.amount
    ["buy.budget"] = 10000,
    ["buy.open"] = false,
    ["buy.fast"] = true, -- with a truck (was buy.truck, for which the player had to sit in one)
    -- Items tab (Features/Selection.lua, UI/ArrangeView.lua, UI/ItemsPanel.lua)
    ["items.select"] = false, -- off at every start
    ["items.mode"] = "Single", -- Single, Group, Smart, Drag
    ["items.reach"] = 150, -- studs
    ["items.skiptrucks"] = true,
    ["items.wide"] = 5,
    ["items.long"] = 5,
    ["items.tome"] = false, -- Teleport brings them to the player at once, without asking where
    ["items.fast"] = true, -- Teleport, Organise and Load Truck with a truck (was items.truck)
    ["items.double"] = true, -- a truck is loaded in two layers, off: one
    ["items.higher"] = 0, -- studs above a truck's walls; more than 0: as many layers as fit up to there
    ["items.xkey"] = "X", -- free in the game (it uses W A S D Q E R T F L B, the arrows, Shift and Backspace)
    ["items.ykey"] = "Y",
    ["items.zkey"] = "Z",
    ["items.turnkey"] = "C",
    ["items.deselectkey"] = "V",
    ["items.donekey"] = "G",
    ["items.selectkey"] = "None",
    ["items.panelplace"] = {},
    -- Wood tab (Features/Woodcutter.lua)
    ["wood.tree"] = "Oak",
    ["wood.amount"] = 1,
    ["wood.select"] = false, -- choosing trees to sell; off at every start
    ["wood.mode"] = "Single", -- Single, Group
    ["wood.panelplace"] = {},
    ["wood.mill"] = "All, by size", -- or the title of one sawmill
    -- Autofarm tab (Features/WoodFarm.lua)
    ["farm.tree"] = "Best Money", -- or one kind (Game/Trees.NAMES)
    ["farm.fast"] = true, -- with a truck
    ["farm.axes"] = true, -- Features/AxeRack.lua: better axes that lie on the land
    ["land.expand"] = false, -- UI/ExpandView.lua; closed at every start
    -- Vehicle tab (Features/Driving.lua, Features/Repainter.lua)
    ["vehicle.fast"] = false,
    ["vehicle.speed"] = 2, -- times the vehicle's own
    ["vehicle.drift"] = false,
    ["vehicle.driftangle"] = 45, -- degrees
    ["vehicle.flipkey"] = "H",
    ["vehicle.driftkey"] = "None",
    ["vehicle.select"] = false, -- choosing spawn pads; off at every start
    ["vehicle.colour"] = "Hot pink",
    ["vehicle.budget"] = 10000, -- $ in one go at most
    ["vehicle.panelplace"] = {},
    ["vehicle.flipplace"] = {},

    -- Gift Opener tab (Features/Opener.lua, Features/RangeView.lua)
    ["opener.enabled"] = false, -- off at every start
    ["opener.range"] = 9, -- studs round the character, across the ground
    ["opener.everywhere"] = false, -- Ignore Range: every chosen gift on the map; off at every start
    ["opener.showrange"] = true,
    ["opener.persecond"] = 250, -- presses a second at most
    ["opener.boxes"] = true, -- also the box a gift turns into
    ["opener.smart"] = true,
    ["opener.shared"] = false, -- also gifts of players who gave this one the Interact permission
    ["opener.gifts"] = "All Gifts",
    ["dice.deleteplain"] = false, -- Features/DiceCleaner.lua; off at every start

    ["misc.antiafk"] = true,

    ["ui.autoupdate"] = true, -- no longer read: auto update is always on; kept so old files stay valid
    ["ui.theme"] = "ToT",
    ["ui.animatedbg"] = true,
    ["ui.toggleicon"] = "ToT Hub",
    ["ui.scale"] = 100,
    ["ui.ministatus"] = true,
    ["ui.notifications"] = true,
    ["ui.togglekey"] = "RightShift",
    ["ui.lasttab"] = "Home",
    ["ui.folders"] = {},
    ["ui.windowplace"] = {},
    ["ui.buttonspot"] = {},
    ["ui.width"] = 0,
    ["ui.height"] = 0,
}

local Config = {}
local values, listeners = {}, {}
local pending = false

for flag, value in pairs(DEFAULTS) do
    values[flag] = type(value) == "table" and table.clone(value) or value
end

function Config.load()
    if not Env.hasFileSystem() then
        return
    end
    local ok, stored = pcall(function()
        return Env.isfile(Info.File) and HttpService:JSONDecode(Env.readfile(Info.File)) or {}
    end)
    if not ok or type(stored) ~= "table" then
        Logger.warn("The saved settings could not be read, starting with the defaults")
        return
    end
    for flag, value in pairs(stored) do
        if DEFAULTS[flag] ~= nil and type(value) == type(DEFAULTS[flag]) then
            values[flag] = value
        end
    end
end

function Config.save()
    pending = false
    if not Env.hasFileSystem() then
        return
    end
    local ok, problem = pcall(function()
        if Env.makefolder and not (Env.isfolder and Env.isfolder(Info.Folder)) then
            Env.makefolder(Info.Folder)
        end
        Env.writefile(Info.File, HttpService:JSONEncode(values))
    end)
    if not ok then
        Logger.warn("The settings could not be saved: " .. tostring(problem))
    end
end

function Config.get(flag)
    return values[flag]
end

function Config.default(flag)
    return DEFAULTS[flag]
end

function Config.set(flag, value)
    if values[flag] == value and type(value) ~= "table" then
        return
    end
    values[flag] = value
    for _, fn in ipairs(table.clone(listeners[flag] or {})) do
        local ok, problem = pcall(fn, value)
        if not ok then
            Logger.error(flag .. ": " .. tostring(problem))
        end
    end
    if not pending then
        pending = true
        task.delay(SAVE_AFTER, function()
            if pending then
                Config.save()
            end
        end)
    end
end

function Config.onChanged(flag, fn)
    local list = listeners[flag] or {}
    listeners[flag] = list
    table.insert(list, fn)
    return {
        Disconnect = function()
            local index = table.find(list, fn)
            if index then
                table.remove(list, index)
            end
        end,
    }
end

-- fn(value) now and on every change.
function Config.watch(flag, fn)
    fn(values[flag])
    return Config.onChanged(flag, fn)
end

-- Config.group("auto").run is Config.get("auto.run")
function Config.group(name)
    return setmetatable({}, {
        __index = function(_, key)
            return values[name .. "." .. key]
        end,
    })
end

-- Saves what is still waiting (when the script is closed).
function Config.shutdown()
    if pending then
        Config.save()
    end
end

return Config
