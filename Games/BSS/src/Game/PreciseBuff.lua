--[[
    Game/PreciseBuff.lua
    The Precision buff (the Precise bee's boost) and whether Precise targets need to be touched.

    Atlas (the farm loop, handler 288) reads the buff's tile in the buff bar: with the tile reading
    "x10" and its bar above half (the buff lasts 60 s, so more than 30 s left) a Precise Mark target
    is left alone; otherwise it is walked to, which refreshes the buff. ToT Hub does this for EVERY
    Precise target (Farm Precise and Farm Precise Mark), with the time as a setting in seconds
    (autofarm.preciserefresh, 0-60):

        touch targets when the buff is missing, below x10, or has this many seconds left or fewer

    At 60 targets are always touched (the buff never has more than 60 s left); at 0 only when the
    buff has run out or dropped below x10. One exception: Precise Convert (convert.standInPrecise)
    needs targets to be touched, so that a group turns purple and the bee's shot can hit the player;
    while the bag is at or above Precise At (convert.standInPreciseAt) the buff does not matter.

    The tile: PlayerGui.ScreenGui.TileGrid, one tile per buff (Game/Hive.buffTile). Its picture is the
    buff's icon (ReplicatedStorage.Buffs: Buffs.Get("Precision").Icon); the stack count is a text
    "x10" in the tile and the bar's height is the time left as a share of the 60 s. Anything that
    cannot be read (no module, no tile, no text) counts as "needs refreshing": the marks are then
    farmed as if this feature did not exist.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Paused = require("Configuration/Paused")
local Logger = require("Core/Logger")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Player = require("Game/Player")

local PreciseBuff = {}

local BUFF_NAME = "Precision"
local BUFF_SECONDS = 60 -- how long the buff lasts (a full bar)
local MAX_STACKS = 10 -- "x10"
local READ_TTL = 0.5 -- seconds a reading is reused (the target lists ask every frame)

local ICON_RETRY = 30 -- seconds before the buff is looked up again after a miss

local iconId = nil -- digits of the buff's picture
local iconMissedAt = -math.huge
local readAt, reading = -math.huge, nil
local lastFresh = nil

-- The picture id of the Precision buff, from the game's own Buffs module.
local function resolveIcon()
    if iconId or os.clock() - iconMissedAt < ICON_RETRY then
        return iconId
    end
    local buffs = GameModules.get("Buffs")
    local ok, definition = pcall(function()
        return buffs.Get(BUFF_NAME)
    end)
    iconId = ok and type(definition) == "table" and definition.Icon and tostring(definition.Icon):match("%d+") or nil
    if not iconId then
        iconMissedAt = os.clock()
        Logger.warnEvery(3600, "Precise Refresh: the game's Precision buff was not found; Precise targets are always touched")
    end
    return iconId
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

-- Precise Convert wants targets touched: it is on and the bag is at Precise At or fuller.
local function convertNeedsTargets()
    return not Paused.Precise
        and Config.get("convert.standInPrecise") == true
        and Player.pollen() > 0
        and Player.pollenPercent() >= (tonumber(Config.get("convert.standInPreciseAt")) or 100)
end

-- True while Precise targets (and marks) can be left alone: Farm Precise or Farm Precise Mark is on,
-- the buff is at full stacks and has more than "Precise Refresh" seconds left, and Precise Convert
-- does not need them.
function PreciseBuff.skipTargets()
    if Config.get("autofarm.farmprecise") ~= true and Config.get("autofarm.farmprecisemark") ~= true then
        return false
    end
    local threshold = tonumber(Config.get("autofarm.preciserefresh")) or 0
    if threshold >= BUFF_SECONDS then
        return false -- always touch: nothing to read
    end
    if convertNeedsTargets() then
        return false
    end
    local state = PreciseBuff.read()
    local fresh = state ~= nil and state.stacks ~= nil and state.stacks >= MAX_STACKS and state.left > threshold
    if fresh ~= lastFresh then
        lastFresh = fresh
        if state then
            Logger.debug(
                ("Precise buff: x%s, %d s left -> Precise targets %s"):format(
                    tostring(state.stacks or "?"),
                    math.floor(state.left),
                    fresh and "left alone" or "touched"
                )
            )
        else
            Logger.debug("Precise buff: not running -> Precise targets touched")
        end
    end
    return fresh
end

return PreciseBuff
