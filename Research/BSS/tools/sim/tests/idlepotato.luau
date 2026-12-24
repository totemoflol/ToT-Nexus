-- The Idle Potato script (Games/IPG/MainScript.lua) with a stand-in for its window library and the game's remotes:
-- it starts, its toggles do something, and a new version on GitHub takes over with them. Says nothing about the real game.
SIM.layoutEvery = 0
local mk = SIM.w.mk
recOf(game).p.PlaceId = 122079988266644
local BUILD, VERSION = "Games/IPG/MainScript.lua", "Games/IPG/Version.lua"
local current = SIM.fileAt(SIM.commit, BUILD)
local number = current:match("^%-%- ToT Hub ([%d%.]+),")

-- the game: every remote counts what it gets
local fired = {}
local remotes = mk("Folder", { Name = "Remotes" }, game:GetService("ReplicatedStorage"))
for _, name in ipairs({ "PerformClick", "SellGoldenPotatoes", "SellPotatoes", "PerformPrestige", "PurchaseGenerator", "DeleteGenerator" }) do
    local remote = mk("RemoteEvent", { Name = name }, remotes)
    fired[name] = function()
        return SIM.sent[name] or 0
    end
end
mk("RemoteEvent", { Name = "DataUpdated" }, remotes)
SIM.invoke.GetPlayerData = function()
    return { Stats = { Potatoes = 500, GoldenPotatoes = 20, Cash = 3 } }
end
mk("RemoteFunction", { Name = "GetPlayerData" }, remotes)

-- the window library: one table for all copies, as its saved file is
SAVED, WINDOWS, NOTES = {}, {}, {}
getgenv().TatoNexusRayfieldSrc = [[
local Library, elements = {}, {}
local gui = Instance.new("ScreenGui")
gui.Name = "Rayfield"
gui.Parent = gethui()
table.insert(WINDOWS, gui)
local function element(options)
    local made = { value = options.CurrentValue }
    function made:Set(value)
        if type(value) == "table" then return end
        made.value = value
        if options.Flag then SAVED[options.Flag] = value end
        if options.Callback then task.spawn(options.Callback, value) end
    end
    if options.Flag then elements[options.Flag] = made end
    return made
end
function Library:CreateWindow()
    local Window = {}
    function Window:CreateTab()
        local tab = {}
        for _, name in ipairs({ "Section", "Label", "Divider" }) do tab["Create" .. name] = function() return {} end end
        for _, name in ipairs({ "Toggle", "Input", "Button", "Paragraph" }) do
            tab["Create" .. name] = function(_, options) return element(options) end
        end
        return tab
    end
    return Window
end
function Library:LoadConfiguration()
    for flag, value in pairs(table.clone(SAVED)) do if elements[flag] then elements[flag]:Set(value) end end
end
function Library:Notify(options) table.insert(NOTES, options.Content) end
function Library:Destroy() gui:Destroy() end
Library.elements = elements
RAYFIELD = Library
return Library
]]

-- as the hub does (Loader.lua)
local registry = {}
getgenv().ToTNexusStartScript = function(id, cleanup)
    if registry[id] then
        pcall(registry[id].cleanup)
    end
    local token = {}
    registry[id] = { token = token, cleanup = cleanup }
    return function()
        return registry[id].token == token
    end
end

local function release(version, build)
    SIM.push({ [VERSION] = 'return "' .. version .. '"', [BUILD] = build or (current:gsub(number:gsub("%.", "%%."), version)) }, 300)
end
local function windows()
    local count = 0
    for _, gui in ipairs(WINDOWS) do
        count += gui.Parent and 1 or 0
    end
    return count
end
local function frames()
    local count = 0
    for _, object in ipairs(gethui():GetChildren()) do
        count += object:IsA("Frame") and 1 or 0
    end
    return count
end
local function sounds()
    local count = 0
    for _, object in ipairs(workspace:GetChildren()) do
        count += object:IsA("Sound") and 1 or 0
    end
    return count
end
local function perSecond(name)
    local before = fired[name]()
    SIM.run(10, 1 / 60)
    return (fired[name]() - before) / 10
end

SIM.run(1)
task.spawn(assert(loadstring(current, "=IPG")), {})
SIM.run(3)
local first = getgenv().Tato
SIM.check("it starts, every tab", first ~= nil and windows() == 1 and SIM.logged("Macro Tab Loaded") ~= nil and SIM.logged("Smart Macro Loaded") ~= nil
    and SIM.logged("Shop Tab Loaded") ~= nil and SIM.logged("Boosts Tab Loaded") ~= nil and not SIM.logged("error: "))
SIM.check("it says its number", SIM.logged("ToT Hub " .. number) ~= nil)
if not first or not RAYFIELD.elements.AutoClickToggle then
    SIM.printLogs(1, 60)
    SIM.report()
    return
end
RAYFIELD.elements.AutoClickToggle:Set(true)
RAYFIELD.elements.AutoSellGolden:Set(true)
local clicks, sales = perSecond("PerformClick"), perSecond("SellGoldenPotatoes")
SIM.print(("%.1f clicks and %.1f sales a second"):format(clicks, sales))
SIM.check("the toggles work", clicks > 20 and sales > 2)
SIM.check("one hud frame, two sounds", frames() == 1 and sounds() == 2)

SIM.push({ ["Games/BSS/Test/Version.lua"] = 'return "99.0.1"', ["Games/ACO/Version.lua"] = 'return "99.0.1"' })
SIM.run(60, 1 / 30)
SIM.check("another game's push is not ours", getgenv().Tato == first and SIM.asked[SIM.RAW .. SIM.commit .. "/" .. BUILD] == nil)

local connections = STAT.connected
release("99.0.1")
SIM.run(30, 1 / 30)
local second = getgenv().Tato
SIM.check("the new version runs within half a minute", second ~= nil and second ~= first and SIM.logged("Updated from version " .. number .. " to 99.0.1") ~= nil
    and NOTES[#NOTES] == "Updated to version 99.0.1")
SIM.check("one window, one hud frame, one sound", windows() == 1 and frames() == 1 and sounds() == 1)
SIM.print("connections", connections, STAT.connected)
SIM.check("nothing of the old one is left", math.abs(STAT.connected - connections) <= 2)
local clicksNow, salesNow = perSecond("PerformClick"), perSecond("SellGoldenPotatoes")
SIM.print(("%.1f clicks and %.1f sales a second"):format(clicksNow, salesNow))
SIM.check("the toggles are as they were, once", math.abs(clicksNow - clicks) < 3 and math.abs(salesNow - sales) < 1)
SIM.check("the loader is queued once for the next server", #QUEUED == 1)

release("99.0.2", "-- ToT Hub 99.0.2, Idle Potato Game\ngetgenv().ToTNexusStartScript('idle-potato-game-main', function() end)\nerror('it breaks')")
SIM.run(60, 1 / 30)
SIM.check("one that breaks: the one before goes on", getgenv().Tato ~= nil and getgenv().Tato ~= second and windows() == 1 and SIM.logged("Version 99.0.2 did not start") ~= nil)
SIM.check("with its toggles", perSecond("PerformClick") > 20)
SIM.check("and it is not tried again", SIM.asked[SIM.RAW .. SIM.commit .. "/" .. BUILD] == 1)
release("99.0.3", "-- ToT Hub 99.0.3, Idle Potato Game\nlocal function (")
SIM.run(60, 1 / 30)
SIM.check("nor one that is no Lua", SIM.asked[SIM.RAW .. SIM.commit .. "/" .. BUILD] == 1 and perSecond("PerformClick") > 20)
SIM.printLogs(1, 60)
SIM.report()
