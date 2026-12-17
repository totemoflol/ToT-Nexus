--[[
    Game/PreciseBuff.lua
    The Precision buff (the Precise bee's boost) and whether Precise Marks need to be farmed.

    Atlas (the farm loop, handler 288) reads the buff's tile in the buff bar when Farm Precise Mark is
    on: with the tile reading "x10" and its bar above half (the buff lasts 60 s, so more than 30 s
    left) a Precise Mark target is left alone; otherwise it is walked to, which refreshes the buff.
    Atlas X does the same, with the time as a setting in seconds (autofarm.preciserefresh, 0-60):

        refresh when the buff is missing, below x10, or has this many seconds left or fewer

    At 60 a mark is always farmed (the buff never has more than 60 s left); at 0 only when the buff
    has run out or dropped below x10.

    The tile: PlayerGui.ScreenGui.TileGrid, one tile per buff (Game/Hive.buffTile). Its picture is the
    buff's icon (ReplicatedStorage.Buffs: Buffs.Get("Precision").Icon); the stack count is a text
    "x10" in the tile and the bar's height is the time left as a share of the 60 s. Anything that
    cannot be read (no module, no tile, no text) counts as "needs refreshing": the marks are then
    farmed as if this feature did not exist.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Logger = require("Core/Logger")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")

local PreciseBuff = {}

local BUFF_NAME = "Precision"
local BUFF_SECONDS = 60 -- how long the buff lasts (a full bar)
local MAX_STACKS = 10 -- "x10"
local READ_TTL = 0.5 -- seconds a reading is reused (the target lists ask every frame)

local iconId = nil -- digits of the buff's picture; false once the lookup failed
local readAt, reading = -math.huge, nil
local lastFresh = nil

-- The picture id of the Precision buff, from the game's own Buffs module.
local function resolveIcon()
    if iconId ~= nil then
        return iconId or nil
    end
    local buffs = GameModules.get("Buffs")
    local ok, definition = pcall(function()
        return buffs.Get(BUFF_NAME)
    end)
    local id = ok and type(definition) == "table" and definition.Icon and tostring(definition.Icon):match("%d+")
    iconId = id or false
    if not id then
        Logger.warn("Precise Refresh: the game's Precision buff was not found; Precise Marks are always farmed")
    end
    return id
end

-- The stack count written in a buff tile ("x10" -> 10), or nil.
local function stacksIn(tile)
    for _, item in ipairs(tile:GetDescendants()) do
        if item:IsA("TextLabel") or item:IsA("TextButton") then
            local count = string.match(item.Text, "^%s*[xX]%s*(%d+)%s*$")
            if count then
                return tonumber(count)
            end
        end
    end
    return nil
end

-- { stacks = number|nil, left = seconds } of the running buff, or nil when it is not running or unreadable.
function PreciseBuff.read()
    local now = os.clock()
    if now - readAt < READ_TTL then
        return reading
    end
    readAt = now
    reading = nil
    local id = resolveIcon()
    local tile = id and Hive.buffTile(id)
    if tile then
        local bar = tile:FindFirstChild("Bar", true)
        local fill = bar and bar.Size.Y.Scale or 1
        reading = { stacks = stacksIn(tile), left = math.clamp(fill, 0, 1) * BUFF_SECONDS }
    end
    return reading
end

-- True while Precise Marks can be left alone: Farm Precise Mark is on, the buff is at full stacks
-- and has more than "Precise Refresh" seconds left.
function PreciseBuff.skipMarks()
    if Config.get("autofarm.farmprecisemark") ~= true then
        return false
    end
    local threshold = tonumber(Config.get("autofarm.preciserefresh")) or 0
    if threshold >= BUFF_SECONDS then
        return false -- always refresh: nothing to read
    end
    local state = PreciseBuff.read()
    local fresh = state ~= nil and state.stacks ~= nil and state.stacks >= MAX_STACKS and state.left > threshold
    if fresh ~= lastFresh then
        lastFresh = fresh
        if state then
            Logger.debug(
                ("Precise buff: x%s, %d s left -> Precise Marks %s"):format(
                    tostring(state.stacks or "?"),
                    math.floor(state.left),
                    fresh and "left alone" or "farmed"
                )
            )
        else
            Logger.debug("Precise buff: not running -> Precise Marks farmed")
        end
    end
    return fresh
end

return PreciseBuff
