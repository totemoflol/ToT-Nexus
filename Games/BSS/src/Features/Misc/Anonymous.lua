--[[
    Features/Misc/Anonymous.lua
    Anonymous Mode (Debug tab, setting misc.anonymous): the player's own
    username and display name are shown as "X" wherever the game writes them,
    so a screenshot or a stream does not give the account away. Only the text
    on this client changes; nothing is sent to the game.

    Where the name shows (read live):
      workspace.Honeycombs.<Hive>.Display.Gui.Frame.OwnerName   the hive slot
      workspace.HivePlatforms.Platform.Circle.SurfaceGui.TextLabel
                                                                 the pad in front of the hive
      workspace.Leaderboards and the leaderboard models in workspace.Toys
        ("Honey Leaderboard", "Battle Leaderboard", ..., "Ant Challenge.ScoreBoard")
                                                                 the in-game leaderboards
      Roblox's player list (the corner leaderboard) is hidden while the mode is on.

    Every label under those places is watched: when the game writes a text
    that contains the name (an owner change, a leaderboard refresh) it is
    masked again at once. The game's own text is kept per label and put back
    when the mode is turned off. Other players' names are not touched.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binder = require("Features/Binder")
local TaskManager = require("Core/TaskManager")
local Services = require("Core/Services")
local Util = require("Core/Util")
local Player = require("Game/Player")

local Anonymous = {}

local MASK = "X"
local TASK = "anonymous"
local WORKSPACE_ROOTS = { "Honeycombs", "HivePlatforms", "Leaderboards" }
local LEADERBOARD_WORDS = { "leaderboard", "scoreboard" } -- models in workspace.Toys

local originals = Util.instanceMap() -- label -> the game's text
local watched = Util.instanceMap() -- label -> its change connection
local connections = {}
local playerListWasOn = nil

-- The names to hide, longest first so a display name that contains the user name goes first.
local function names()
    local player = Player.get()
    local list = {}
    local seen = {}
    for _, name in ipairs({ player.DisplayName, player.Name }) do
        local lower = string.lower(name or "")
        if #lower >= 3 and not seen[lower] then -- a one- or two-letter name would hit ordinary words
            seen[lower] = true
            table.insert(list, lower)
        end
    end
    table.sort(list, function(a, b)
        return #a > #b
    end)
    return list
end

-- `text` with every occurrence of the user's names (any case) replaced by MASK.
local function mask(text)
    local changed = false
    for _, name in ipairs(names()) do
        local lowered = string.lower(text)
        local pieces, position = {}, 1
        while true do
            local first, last = string.find(lowered, name, position, true)
            if not first then
                break
            end
            table.insert(pieces, string.sub(text, position, first - 1))
            table.insert(pieces, MASK)
            position = last + 1
            changed = true
        end
        if position > 1 then
            table.insert(pieces, string.sub(text, position))
            text = table.concat(pieces)
        end
    end
    return text, changed
end

Anonymous.mask = mask -- exposed for the offline test

local function isLabel(instance)
    return instance:IsA("TextLabel") or instance:IsA("TextButton")
end

local function guard(label)
    if watched[label] then
        return
    end
    local function apply()
        local current = label.Text
        local masked, changed = mask(current)
        if changed then
            originals[label] = current -- the game's own text, for turning the mode off
            label.Text = masked
        end
    end
    watched[label] = label:GetPropertyChangedSignal("Text"):Connect(apply)
    apply()
end

local function watchRoot(root)
    for _, descendant in ipairs(root:GetDescendants()) do
        if isLabel(descendant) then
            guard(descendant)
        end
    end
    table.insert(connections, root.DescendantAdded:Connect(function(descendant)
        if isLabel(descendant) then
            guard(descendant)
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
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    table.clear(connections)
    for label, connection in pairs(watched) do
        connection:Disconnect()
        local original = originals[label]
        if original and label.Parent then
            label.Text = original
        end
    end
    table.clear(watched)
    table.clear(originals)
    if playerListWasOn then
        pcall(function()
            Services.StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, true)
        end)
    end
    playerListWasOn = nil
end

local function start()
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
    TaskManager:Add(TASK, stop) -- Unload / Reload run this too
end

function Anonymous.init()
    -- Not paused by Stop Everything: hiding the name is not a farming action.
    Binder.toggle("misc.anonymous", start, function()
        TaskManager:Cancel(TASK)
    end, { automation = false })
end

return Anonymous
