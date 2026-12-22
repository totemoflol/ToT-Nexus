--[[
    Features/Toys/MemoryMatch.lua
    Plays Memory Match, Mega, Night, Extreme and Winter Memory Match.

    From the recovered Atlas handlers (memorymatch.basic/mega/extreme,
    MemoryMatchGuiSlot solver):
      * the game board is a frame in PlayerGui with a "GuiGrid" child; the
        board is open while its Position.Y.Scale is not 1;
      * tiles are the GuiGrid children that hold a "MemoryMatchGuiSlot";
      * "ChancesFrame.CountLabel" shows the attempts left ("0" = finished).

    Atlas X's solver: flip an unknown tile, remember what it shows; if its
    partner has already been seen, flip the partner, otherwise flip another
    unknown tile. Known pairs are always played first, so no attempt is
    wasted on a tile seen before. What a tile shows is read from its images
    and texts, so it does not depend on item names.

    Starting a game: walk to the toy and press E (like the other toys).
    Next-play times are kept in AtlasX/cache/memorymatch-<player>.json.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local FileSystem = require("Core/FileSystem")
local Runner = require("Features/Runner")
local QuestFarming = require("Features/Quests/QuestFarming")
local Data = require("Game/Data")
local Input = require("Game/Input")
local Player = require("Game/Player")
local Toys = require("Game/Toys")

local MemoryMatch = {}

local NOT_READY_RETRY = 10 * 60
local MISSING_RETRY = 30 * 60
local OPEN_TIMEOUT = 6
local GAME_TIMEOUT = 180
local REVEAL_TIMEOUT = 2
local START_WORDS = { "Yes", "Play", "Start", "Confirm", "Okay", "OK" }

local nextPlay = {}
local lastResult = "Not played yet"

-- Cooldown cache ---------------------------------------------------------------

local function cachePath()
    return Info.Folder .. "/cache/memorymatch-" .. Player.get().Name .. ".json"
end

local function save()
    local json = Util.jsonEncode(nextPlay)
    if json then
        FileSystem.write(cachePath(), json, false)
    end
end

local function load()
    local ok, content = FileSystem.read(cachePath())
    local decoded = ok and Util.jsonDecode(content) or nil
    nextPlay = type(decoded) == "table" and decoded or {}
end

function MemoryMatch.resetTimers()
    nextPlay = {}
    save()
end

local function selectedGames()
    local list = {}
    local forQuest = QuestFarming.wants("memorymatch")
    if not Config.get("memorymatch.enabled") and not forQuest then
        return list
    end
    for _, entry in ipairs(Data.MemoryMatchGames) do
        if Config.get("memorymatch." .. entry.flag) or (forQuest and entry.flag == "basic") then
            table.insert(list, entry)
        end
    end
    return list
end

local function nextDueGame()
    local now = os.time()
    for _, entry in ipairs(selectedGames()) do
        if (nextPlay[entry.name] or 0) <= now then
            return entry
        end
    end
    return nil
end

-- Board reading ------------------------------------------------------------------

-- The open board frame and its GuiGrid, or nil.
function MemoryMatch.findBoard()
    local playerGui = Player.get():FindFirstChild("PlayerGui")
    if not playerGui then
        return nil
    end
    for _, object in ipairs(playerGui:GetDescendants()) do
        if object.Name == "GuiGrid" then
            local board = object.Parent
            if board and board:IsA("GuiObject") and board.Position.Y.Scale ~= 1 and Input.isShown(board) then
                return board, object
            end
        end
    end
    return nil
end

function MemoryMatch.chancesLeft(board)
    local chances = board:FindFirstChild("ChancesFrame")
    local label = chances and chances:FindFirstChild("CountLabel")
    if not label then
        return nil
    end
    return tonumber(string.match(label.Text, "%d+"))
end

function MemoryMatch.tiles(grid)
    local tiles = {}
    for _, child in ipairs(grid:GetChildren()) do
        if child:FindFirstChild("MemoryMatchGuiSlot") then
            table.insert(tiles, child)
        end
    end
    table.sort(tiles, function(a, b)
        if a.LayoutOrder ~= b.LayoutOrder then
            return a.LayoutOrder < b.LayoutOrder
        end
        return a.Name < b.Name
    end)
    return tiles
end

-- What a tile currently shows: its visible images and texts.
function MemoryMatch.face(tile)
    local parts = {}
    for _, object in ipairs(tile:GetDescendants()) do
        if object:IsA("GuiObject") and Input.isShown(object) then
            if (object:IsA("ImageLabel") or object:IsA("ImageButton")) and object.Image ~= "" then
                table.insert(parts, "i:" .. object.Image)
            elseif (object:IsA("TextLabel") or object:IsA("TextButton")) and object.Text ~= "" then
                table.insert(parts, "t:" .. object.Text)
            end
        end
    end
    table.sort(parts)
    return table.concat(parts, "|")
end

-- Solver ----------------------------------------------------------------------------

local function mostCommon(values)
    local counts, best, bestCount = {}, nil, 0
    for _, value in ipairs(values) do
        counts[value] = (counts[value] or 0) + 1
        if counts[value] > bestCount then
            best, bestCount = value, counts[value]
        end
    end
    return best
end

--[[
    Plays the open board. Returns pairs found and a reason it stopped.
    `continue()` aborts when it returns false.
]]
function MemoryMatch.solve(board, grid, continue)
    local tiles = MemoryMatch.tiles(grid)
    if #tiles < 2 then
        return 0, "no tiles"
    end
    local faces = {}
    for index, tile in ipairs(tiles) do
        faces[index] = MemoryMatch.face(tile)
    end
    local hidden = mostCommon(faces) -- every tile starts face down
    local seen = {} -- index -> face
    local matched = {}
    local pairsFound = 0
    local started = os.clock()

    local function open()
        return board.Parent ~= nil and Input.isShown(board) and board.Position.Y.Scale ~= 1
    end

    -- Flips a tile and waits until it shows its face. Returns the face or nil.
    local function flip(index)
        Input.clickGui(tiles[index])
        local deadline = os.clock() + REVEAL_TIMEOUT
        repeat
            task.wait(0.1)
            local face = MemoryMatch.face(tiles[index])
            if face ~= hidden then
                seen[index] = face
                return face
            end
        until os.clock() > deadline or not open()
        return nil
    end

    local function partnerOf(index, face)
        for other, otherFace in pairs(seen) do
            if other ~= index and not matched[other] and otherFace == face then
                return other
            end
        end
        return nil
    end

    local function nextUnknown(except)
        for index = 1, #tiles do
            if not seen[index] and not matched[index] and index ~= except then
                return index
            end
        end
        return nil
    end

    local function knownPair()
        for index, face in pairs(seen) do
            if not matched[index] then
                local partner = partnerOf(index, face)
                if partner then
                    return index, partner
                end
            end
        end
        return nil
    end

    local function settle()
        -- wait for an unmatched pair to turn face down again
        local deadline = os.clock() + 2.5
        task.wait(0.4)
        while os.clock() < deadline and open() do
            local anyUp = false
            for index, tile in ipairs(tiles) do
                if not matched[index] and MemoryMatch.face(tile) ~= hidden then
                    anyUp = true
                    break
                end
            end
            if not anyUp then
                return
            end
            task.wait(0.15)
        end
    end

    while continue() and open() and os.clock() - started < GAME_TIMEOUT do
        local chances = MemoryMatch.chancesLeft(board)
        if chances == 0 then
            return pairsFound, "no chances left"
        end
        local first, second = knownPair()
        local firstFace, secondFace
        if first then
            firstFace, secondFace = flip(first), flip(second)
        else
            first = nextUnknown()
            if not first then
                return pairsFound, "board finished"
            end
            firstFace = flip(first)
            if not firstFace then
                return pairsFound, "tile did not turn over"
            end
            second = partnerOf(first, firstFace) or nextUnknown(first)
            if not second then
                return pairsFound, "board finished"
            end
            secondFace = flip(second)
        end
        if firstFace and firstFace == secondFace then
            matched[first], matched[second] = true, true
            pairsFound += 1
            task.wait(0.3)
        else
            settle()
        end
    end
    return pairsFound, open() and "stopped" or "board closed"
end

-- Job ----------------------------------------------------------------------------------

local function waitForBoard(continue)
    local deadline = os.clock() + OPEN_TIMEOUT
    while os.clock() < deadline and continue() do
        local board, grid = MemoryMatch.findBoard()
        if board then
            return board, grid
        end
        -- Confirmation prompt ("Play?") or an NPC-style dialog in front of the board.
        local button = Input.findButton(START_WORDS)
        if button then
            Input.clickGui(button)
        elseif Input.dialog() then
            Input.advanceDialog(3)
        end
        task.wait(0.3)
    end
    return nil
end

function MemoryMatch.run(job)
    local entry = nextDueGame()
    if not entry then
        return
    end
    local continue = function()
        return Runner.shouldContinue(job)
    end
    Runner.setStatus("Playing " .. entry.name)
    local ok, reason, why = Toys.activate(entry.name, continue)
    local now = os.time()
    if not ok then
        if reason == "could not reach" then
            nextPlay[entry.name] = now + 300 -- a failed trip waits before the next try
            Logger.warn(("%s: the trip failed (%s); trying again in 5 min"):format(entry.name, tostring(why)))
        elseif reason == "not found" then
            nextPlay[entry.name] = now + MISSING_RETRY
            Logger.debug(entry.name .. " is not in this server")
        elseif reason == "not ready" then
            nextPlay[entry.name] = now + NOT_READY_RETRY
            Logger.debug(entry.name .. " is not ready")
        else
            return -- interrupted
        end
        save()
        return
    end

    local board, grid = waitForBoard(function()
        return true
    end)
    if not board then
        nextPlay[entry.name] = now + NOT_READY_RETRY
        save()
        Logger.warn(entry.name .. ": the board did not open (no tickets, or on cooldown)")
        return
    end

    -- The board is open: finish it even if another job becomes ready.
    local found, stopReason = MemoryMatch.solve(board, grid, function()
        return Player.alive()
    end)
    nextPlay[entry.name] = os.time() + entry.cooldown
    save()
    lastResult = ("%s: %d pairs (%s)"):format(entry.name, found, stopReason)
    Logger.success("Memory Match: " .. lastResult)
end

-- { { Name, Seconds (<= 0: ready) }, ... } of the games that are switched on.
function MemoryMatch.timers()
    local list = {}
    local now = os.time()
    for _, entry in ipairs(selectedGames()) do
        table.insert(list, { Name = entry.name, Seconds = (nextPlay[entry.name] or 0) - now })
    end
    return list
end

function MemoryMatch.status()
    local lines = { "Last game: " .. lastResult }
    for _, game in ipairs(MemoryMatch.timers()) do
        table.insert(lines, game.Name .. ": " .. (game.Seconds > 0 and Util.formatDuration(game.Seconds) or "ready"))
    end
    return table.concat(lines, "\n")
end

function MemoryMatch.init()
    load()
    Runner.register({
        Name = "Memory Match",
        Priority = 88,
        TripPauseMax = 0, -- each board waits by itself
        Ready = function()
            return nextDueGame() ~= nil
        end,
        Run = MemoryMatch.run,
    })
end

return MemoryMatch
