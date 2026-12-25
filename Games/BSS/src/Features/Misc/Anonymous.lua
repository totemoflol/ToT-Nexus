--[[
    Features/Misc/Anonymous.lua
    Anonymous Mode (Settings > Tools, misc.anonymous): the names of the player's accounts are not shown, so a
    screenshot or a stream does not give them away. Only texts on this client change; nothing is sent.

    In the game they are "X" (read live):
      workspace.Honeycombs.<Hive>.Display.Gui.Frame.OwnerName   the hive slot
      workspace.HivePlatforms.Platform.Circle.SurfaceGui.TextLabel
                                                                 the pad in front of the hive
      workspace.Leaderboards and the leaderboard models in workspace.Toys
        ("Honey Leaderboard", "Battle Leaderboard", ..., "Ant Challenge.ScoreBoard")
                                                                 the in-game leaderboards
      Roblox's player list (the corner leaderboard) is hidden while the mode is on.
    In ToT Hub's own window this account is "Account 1", the others "Account 2", "Account 3" ..., so that
    the Accounts tab can still be used. That goes for every text in it, whatever writes it: the list of
    configs, messages, the log.

    Whose names: this account's, those of every account that has a report or an autoload on this device
    (AtlasX/accounts, AtlasX/autoload-<player>.json), and the player followed. Other players' names are not
    touched, and neither are the name tags the game draws over characters.

    Every label under those places is watched: a text with a name in it is changed the moment it is written.
    The text behind it is kept and put back when the mode is turned off.

        Anonymous.cover(gui)      one of ToT Hub's own surfaces (UI/Preferences)
        Anonymous.text(text)      for a text that leaves the window (copying the log)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Binder = require("Features/Binder")
local FileSystem = require("Core/FileSystem")
local TaskManager = require("Core/TaskManager")
local Services = require("Core/Services")
local Util = require("Core/Util")
local Player = require("Game/Player")

local Anonymous = {}

local MASK = "X"
local ALIAS = "Account %d"
local SHORTEST = 3 -- a shorter name would hit ordinary words
local TASK = "anonymous"
local NAMES_EVERY = 10 -- s: accounts that are new on this device
local WORKSPACE_ROOTS = { "Honeycombs", "HivePlatforms", "Leaderboards" }
local LEADERBOARD_WORDS = { "leaderboard", "scoreboard" } -- models in workspace.Toys

local active = false
local windows = {} -- ToT Hub's surfaces
local names = {} -- { lower, number, display }, longest first: a name can be part of another one
local numbers, highest = {}, 1 -- lower-case name -> the number it goes by for as long as ToT Hub runs
local watched = Util.instanceMap() -- label -> { apply, link, own = the text behind ours, shown = ours }
local connections = {}
local playerListWasOn = nil

-- Reads whose names to hide. True when there is one more than before.
local function readNames()
    local found, count = {}, 0
    local function add(name, number, display)
        local lower = string.lower(tostring(name or ""))
        if #lower < SHORTEST or found[lower] then
            return numbers[lower]
        end
        number = numbers[lower] or number
        if not number then
            highest += 1
            number = highest
        end
        numbers[lower] = number
        found[lower] = { lower = lower, number = number, display = display }
        count += 1
        return number
    end
    local function addPlayer(name, number)
        local player = name and Services.Players:FindFirstChild(name)
        number = add(name, number)
        if number and player and player:IsA("Player") then
            add(player.DisplayName, number, true)
        end
    end
    addPlayer(Player.get().Name, 1)
    for _, place in ipairs({ { "/accounts", "^([%w_]+)%.json$" }, { "", "^autoload%-([%w_]+)%.json$" } }) do
        for _, file in ipairs(FileSystem.list(Info.MainFolder .. place[1], ".json")) do
            addPlayer(string.match(file, place[2]))
        end
    end
    addPlayer(Config.get("follow.player"))
    local more = count > #names
    names = {}
    for _, entry in pairs(found) do
        table.insert(names, entry)
    end
    table.sort(names, function(a, b)
        if #a.lower ~= #b.lower then
            return #a.lower > #b.lower
        end
        return a.lower < b.lower
    end)
    return more
end

-- `text` with every name in it (any case) replaced. inWindow: by "Account 2" instead of "X", and without the
-- display names: those are often ordinary words, and ToT Hub does not write them.
local function mask(text, inWindow)
    local lowered, changed = string.lower(text), false
    for _, entry in ipairs(names) do
        if not (inWindow and entry.display) and string.find(lowered, entry.lower, 1, true) then
            local put = inWindow and string.format(ALIAS, entry.number) or MASK
            local pieces, position = {}, 1
            while true do
                local first, last = string.find(lowered, entry.lower, position, true)
                if not first then
                    break
                end
                table.insert(pieces, string.sub(text, position, first - 1))
                table.insert(pieces, put)
                position = last + 1
            end
            table.insert(pieces, string.sub(text, position))
            text = table.concat(pieces)
            lowered, changed = string.lower(text), true
        end
    end
    return text, changed
end

function Anonymous.text(text)
    if not active then
        return text
    end
    return (mask(tostring(text), true))
end

local function isLabel(instance)
    return instance:IsA("TextLabel") or instance:IsA("TextButton")
end

local function guard(label, inWindow)
    if watched[label] then
        return
    end
    local entry = {}
    function entry.apply()
        local text = label.Text
        if entry.shown and text == entry.shown then
            text = entry.own -- what stands there is ours
        end
        local masked, changed = mask(text, inWindow)
        entry.own, entry.shown = changed and text or nil, changed and masked or nil
        if changed and label.Text ~= masked then
            label.Text = masked
        end
    end
    entry.link = label:GetPropertyChangedSignal("Text"):Connect(entry.apply)
    watched[label] = entry
    entry.apply()
end

local function watchRoot(root, inWindow)
    for _, descendant in ipairs(root:GetDescendants()) do
        if isLabel(descendant) then
            guard(descendant, inWindow)
        end
    end
    table.insert(connections, root.DescendantAdded:Connect(function(descendant)
        if isLabel(descendant) then
            guard(descendant, inWindow)
        end
    end))
end

local function isLeaderboardModel(instance)
    local name = string.lower(instance.Name)
    for _, word in ipairs(LEADERBOARD_WORDS) do
        if string.find(name, word, 1, true) then
            return true
        end
    end
    return false
end

local function watchToys(toys)
    for _, child in ipairs(toys:GetChildren()) do
        if isLeaderboardModel(child) then
            watchRoot(child)
        else
            -- the Ant Challenge's scoreboard is a part inside another toy
            local board = child:FindFirstChild("ScoreBoard")
            if board then
                watchRoot(board)
            end
        end
    end
    table.insert(connections, toys.ChildAdded:Connect(function(child)
        if isLeaderboardModel(child) then
            watchRoot(child)
        end
    end))
end

local function hidePlayerList()
    pcall(function()
        local starterGui = Services.StarterGui
        playerListWasOn = starterGui:GetCoreGuiEnabled(Enum.CoreGuiType.PlayerList)
        if playerListWasOn then
            starterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
        end
    end)
end

local function stop()
    active = false
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    table.clear(connections)
    for label, entry in pairs(watched) do
        entry.link:Disconnect()
        if entry.own and label.Parent and label.Text == entry.shown then
            label.Text = entry.own
        end
    end
    table.clear(watched)
    if playerListWasOn then
        pcall(function()
            Services.StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, true)
        end)
    end
    playerListWasOn = nil
end

local function start()
    active = true
    readNames()
    TaskManager:Add(TASK, stop) -- Unload / Reload run this too
    for _, gui in ipairs(windows) do
        watchRoot(gui, true)
    end
    for _, rootName in ipairs(WORKSPACE_ROOTS) do
        local root = workspace:FindFirstChild(rootName)
        if root then
            watchRoot(root)
        end
    end
    local toys = workspace:FindFirstChild("Toys")
    if toys then
        watchToys(toys)
    end
    hidePlayerList()
    TaskManager:Loop(TASK .. ".names", NAMES_EVERY, function()
        if readNames() then
            for _, entry in pairs(watched) do
                entry.apply()
            end
        end
    end)
end

function Anonymous.cover(gui)
    table.insert(windows, gui)
    if active then
        watchRoot(gui, true)
    end
end

function Anonymous.init()
    -- Not paused by Stop Everything: hiding a name is not a farming action.
    Binder.toggle("misc.anonymous", start, function()
        TaskManager:Cancel(TASK .. ".names")
        TaskManager:Cancel(TASK)
    end, { automation = false })
end

return Anonymous
