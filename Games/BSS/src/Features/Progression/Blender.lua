--[[
    Features/Progression/Blender.lua
    Crafts the materials an Auto Progression purchase is missing at the
    Blender (a route step with "Craft": true), like Atlas (handler 127 and
    the Purchase step of handler 91).

    How the game's Blender works (read from ReplicatedStorage.Gui.BlenderGui):
        BlenderRecipes.Get(material) -> { Ingredients = { {Type, Amount,
            Category}, ... }, Requirements, Time (s per unit) }
        Events.ClientCall("BlenderCommand", "PlaceOrder", { Recipe, Count })
            starts an order (one order at a time) and returns its state
            { Recipe, Count, StartTime }; the game stores it as the stat
            "BlenderState"
        Events.ClientCall("BlenderCommand", "StopOrder") claims what is done
        An order is complete when
            PlaytimeAtLoad + OfflineProgressTime + (GetServerTimeNow() - LoadTime)
            - StartTime >= Count * Time

    ToT Hub flow: Auto Progression calls Blender.want(material, amount) with
    the first craftable material a step is missing; this module's Runner job
    walks to the Blender, claims a finished order and places the wanted one.
    The order runs on the server while the character goes back to farming.
    A material whose own ingredients are short is made from its ingredients
    first (Swirled Wax -> Purple Potion -> Red Extract ...), up to DEPTH levels.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Config = require("Configuration/ConfigManager")
local Env = require("Core/Env")
local Runner = require("Features/Runner")
local GameModules = require("Game/GameModules")
local Movement = require("Game/Movement")
local Toys = require("Game/Toys")
local Notify = require("UI/Notify")

local Blender = {}

local JELLY = "RoyalJelly"
local ORDER_SECONDS = 3600 -- Royal Jelly is bought for so much work at a time
local DEPTH = 6 -- levels of ingredients made from other ingredients
local MAX_COUNT = 100 -- units per order
local ARRIVE_TOLERANCE = 6

local wanted = nil -- { material, amount }
local blockedUntil = 0 -- os.clock(): a failed trip to the Blender waits before the next try
local TRIP_RETRY_SECONDS = 180
local lastText = "Idle"
local rejected = {} -- material -> os.clock() until which it is not tried again
local REJECT_SECONDS = 600

local function recipe(material)
    local module = GameModules.get("BlenderRecipes")
    if not module or type(module.Get) ~= "function" then
        return nil
    end
    local ok, result = Env.gameCall(module.Get, material)
    return ok and type(result) == "table" and result or nil
end

local function have(stats, material)
    local eggs = stats and type(stats.Eggs) == "table" and stats.Eggs or {}
    return tonumber(eggs[material]) or 0
end

-- The order in progress: state, seconds left (<= 0 when complete) or nil.
function Blender.order()
    local stats = GameModules.stats()
    local state = stats and stats.BlenderState
    if type(state) ~= "table" or not state.Recipe then
        return nil
    end
    local info = recipe(state.Recipe)
    -- ReplicatedStorage.OsTime is just workspace:GetServerTimeNow(). It is not
    -- required here: running a game module from the UI-building thread
    -- lowered that thread's permissions (the tab then failed to build).
    local now = workspace:GetServerTimeNow()
    local playtime = tonumber(stats.PlaytimeAtLoad)
    local loaded = tonumber(stats.LoadTime)
    if not (info and playtime and loaded) then
        return state, math.huge
    end
    local elapsed = playtime + (tonumber(stats.OfflineProgressTime) or 0) + (now - loaded) - (tonumber(state.StartTime) or 0)
    return state, (tonumber(state.Count) or 1) * (tonumber(info.Time) or 300) - elapsed
end

-- How many of `material` the order in the Blender gives (ready or not): they count as there for what is still to
-- be got. Without that the item they are for looked out of reach while its last ingredient was being made.
function Blender.making(material)
    local stats = GameModules.stats()
    local state = stats and stats.BlenderState
    return type(state) == "table" and state.Recipe == material and (tonumber(state.Count) or 1) or 0
end

--[[
    What to craft so that `amount` of `material` exists: returns
    recipeName, count, or nil, reason. A short ingredient is crafted first.
    `keep` ({ Type = amount }) is left alone: other items need it.
    `endless`: as if there were Royal Jelly without end.
]]
local function plan(stats, material, amount, depth, keep, endless)
    local function free(kind)
        if endless and kind == JELLY then
            return math.huge
        end
        return math.max(have(stats, kind) - (keep[kind] or 0), 0)
    end
    local info = recipe(material)
    if not info then
        return nil, material .. " cannot be crafted"
    end
    if rejected[material] and rejected[material] > os.clock() then
        return nil, material .. " was refused by the Blender"
    end
    local count = math.clamp(math.ceil(amount), 1, MAX_COUNT)
    -- the most units the ingredients on hand make
    local affordable = math.huge
    local shortIngredient
    for _, ingredient in ipairs(info.Ingredients or {}) do
        local per = tonumber(ingredient.Amount) or 1
        local units = math.floor(free(ingredient.Type) / per)
        if units < affordable then
            affordable = units
            shortIngredient = ingredient
        end
    end
    if affordable >= 1 then
        return material, math.min(count, affordable)
    end
    if depth >= DEPTH or not shortIngredient then
        return nil, ("missing %s for %s"):format(tostring(shortIngredient and shortIngredient.Type), material)
    end
    local need = (tonumber(shortIngredient.Amount) or 1) - free(shortIngredient.Type)
    return plan(stats, shortIngredient.Type, need, depth + 1, keep, endless)
end

--[[
    The Royal Jelly the next order for `amount` of `material` lacks (0: it can be placed as it is), and what one
    unit of it takes. nil when something else is missing for it. `keep`: see Blender.reserve.
]]
function Blender.jellyShort(material, amount, keep)
    local stats = GameModules.stats()
    local name, count = nil, 0
    if stats then
        name, count = plan(stats, material, amount, 1, keep, true)
    end
    if not name then
        return nil
    end
    local info, per = recipe(name), 0
    for _, ingredient in ipairs(info.Ingredients or {}) do
        per = ingredient.Type == JELLY and tonumber(ingredient.Amount) or per
    end
    count = math.min(count, math.max(ORDER_SECONDS // (tonumber(info.Time) or 300), 1))
    return math.max(count * per - math.max(have(stats, JELLY) - (keep[JELLY] or 0), 0), 0), per
end

--[[
    What `required` ({ Type = amount }) is short of, as { Type = amount missing }:
    the materials not on hand and, for craftable ones, what their recipes are
    short of in turn (DEPTH levels).
]]
function Blender.shortages(required, stats)
    local left, short = {}, {}
    local function take(material: string, amount: number, depth: number)
        local onHand: number = left[material] or have(stats, material) + Blender.making(material)
        local used = math.min(onHand, amount)
        left[material] = onHand - used
        if amount <= used then
            return
        end
        short[material] = (short[material] or 0) + amount - used
        local info = depth < DEPTH and recipe(material)
        for _, ingredient in ipairs(info and info.Ingredients or {}) do
            take(ingredient.Type, (amount - used) * (tonumber(ingredient.Amount) or 1), depth + 1)
        end
    end
    for material, amount in pairs(required) do
        take(material, amount, 1)
    end
    return short
end

--[[
    Adds to `keep` ({ Type = amount }) all that `required` takes, with the ingredients of what is still
    to be crafted: an order for a later item must not use it up (one Royal Jelly at a time went into
    Moon Charms for a mask while the guard ahead of it waited for ten).
]]
function Blender.reserve(keep, required)
    local stats = GameModules.stats()
    local function take(material: string, amount: number, depth: number)
        local free = math.max(have(stats, material) + Blender.making(material) - (keep[material] or 0), 0)
        keep[material] = (keep[material] or 0) + amount
        local info = amount > free and depth < DEPTH and recipe(material)
        for _, ingredient in ipairs(info and info.Ingredients or {}) do
            take(ingredient.Type, (amount - free) * (tonumber(ingredient.Amount) or 1), depth + 1)
        end
    end
    for material, amount in pairs(required) do
        take(material, amount, 1)
    end
end

function Blender.craftable(material)
    return recipe(material) ~= nil
end

-- What one unit of `material` is made of: { { Type, Amount } }, nil when it cannot be crafted.
function Blender.ingredients(material)
    local info = recipe(material)
    return info and info.Ingredients or nil
end

-- Why nothing can be crafted (the Blender's gate asks for 15 badges), or nil.
local CLOSED_SECONDS = 10
local closedAt, closedReason = -math.huge, nil
function Blender.closed()
    if os.clock() - closedAt >= CLOSED_SECONDS then
        closedAt, closedReason = os.clock(), Toys.blockedReason("Blender")
    end
    return closedReason
end

--[[
    Asks for `amount` of `material` to be crafted. Returns true when it can
    be done (an order will be placed, or one is running), false, reason when
    not (not craftable, ingredients out of reach). `keep`: see Blender.reserve.
]]
function Blender.want(material, amount, keep)
    if not Config.get("progression.enabled") then
        return false, "Auto Progression is off"
    end
    local blocked = Toys.blockedReason("Blender")
    if blocked then
        lastText = "The Blender is " .. blocked
        return false, "the Blender is " .. blocked
    end
    local stats = GameModules.stats()
    if not stats then
        return false, "no stats"
    end
    local recipeName, count = plan(stats, material, amount, 1, keep or {})
    if not recipeName then
        return false, count -- the reason
    end
    wanted = { material = recipeName, amount = count }
    return true
end

-- Nothing is to be crafted any more: an order that is not placed yet is dropped.
function Blender.forget()
    wanted = nil
end

-- Set by Auto Progression: asks for what is to be crafted now.
Blender.askAgain = nil

function Blender.status()
    local state, left = Blender.order()
    if state then
        if left <= 0 then
            return ("%s x%d is ready to claim"):format(tostring(state.Recipe), tonumber(state.Count) or 0)
        end
        local minutes = math.ceil(left / 60)
        return ("Crafting x%d %s (%s left)"):format(tonumber(state.Count) or 0, tostring(state.Recipe),
            minutes >= 60 and ("%dh %dm"):format(minutes // 60, minutes % 60) or (minutes .. "m"))
    end
    return lastText
end

-- True while an order is running or waits to be placed.
function Blender.busy()
    return Blender.order() ~= nil or wanted ~= nil
end

local function ready()
    if Config.get("progression.enabled") ~= true or os.clock() < blockedUntil then
        return false
    end
    local state, left = Blender.order()
    if state and left > 0 or not state and wanted == nil then
        return false -- still crafting, or nothing to craft
    end
    return Toys.blockedReason("Blender") == nil -- a finished order to claim, or one to place
end

local function call(...)
    local events = GameModules.get("Events")
    if not events or type(events.ClientCall) ~= "function" then
        return false, "Events.ClientCall is missing"
    end
    local args = table.pack(...)
    local ok, result = pcall(function()
        return events.ClientCall(table.unpack(args, 1, args.n))
    end)
    return ok, result
end

local function setState(value)
    local cache = GameModules.get("ClientStatCache")
    if cache and type(cache.Set) == "function" then
        pcall(cache.Set, cache, "BlenderState", value)
    end
end

local function goToBlender(job)
    local position = Toys.platformPosition("Blender")
    if not position then
        return false, "the Blender is not in this server"
    end
    local arrived, why = Movement.to(position, {
        tolerance = ARRIVE_TOLERANCE,
        label = "Blender",
        shouldContinue = function()
            return Runner.shouldContinue(job)
        end,
    })
    if not arrived then
        if why == "cancelled" then
            return false, "cancelled"
        end
        return false, "could not reach the Blender (" .. tostring(why) .. ")"
    end
    return true
end

-- Show Blender Messages: orders placed, claimed and refused also show as a message.
local function tell()
    if Config.get("progression.blendermessages") == true then
        Notify.show("Blender", lastText, 6)
    end
end

local function run(job)
    local state, left = Blender.order()
    local claiming = state ~= nil and left <= 0
    if not claiming and not wanted then
        return
    end
    Runner.setStatus(claiming and "Claiming from the Blender" or "Placing a Blender order")
    local arrived, reason = goToBlender(job)
    if not arrived then
        lastText = "Blender: " .. tostring(reason)
        if reason ~= "cancelled" then
            blockedUntil = os.clock() + TRIP_RETRY_SECONDS
            Logger.warn("Blender: " .. tostring(reason) .. "; trying again in " .. TRIP_RETRY_SECONDS .. " s")
        end
        if reason == "the Blender is not in this server" then
            wanted = nil
        end
        return
    end
    task.wait(0.3)
    if claiming then
        local ok = call("BlenderCommand", "StopOrder")
        setState(nil)
        lastText = ("Claimed %d %s from the Blender"):format(tonumber(state.Count) or 0, tostring(state.Recipe))
        Logger.success("Blender: " .. lastText)
        tell()
        task.wait(1)
        if not ok then
            Logger.warn("Blender: StopOrder failed")
        end
        -- What was wanted meanwhile was worked out without what has just been claimed: it would be made again.
        Blender.forget()
        if Blender.askAgain then
            Blender.askAgain()
        end
        return
    end
    local order = wanted
    if not order then
        return -- no longer needed when it got here
    end
    wanted = nil
    local ok, result = call("BlenderCommand", "PlaceOrder", { Recipe = order.material, Count = order.amount })
    if ok and result then
        setState(result)
        lastText = ("Crafting x%d %s"):format(order.amount, order.material)
        Logger.info("Blender: " .. lastText)
        tell()
    else
        rejected[order.material] = os.clock() + REJECT_SECONDS
        lastText = ("The Blender refused %s"):format(order.material)
        Logger.warn("Blender: " .. lastText .. " (requirements or ingredients?)")
        tell()
    end
    task.wait(1)
end

function Blender.init()
    Runner.register({
        Name = "Blender",
        Priority = 82, -- between planters (80) and the wind shrine (85)
        StuckWatch = true,
        TripPauseMax = 0, -- waits by itself (blockedUntil)
        Ready = ready,
        Run = run,
    })
end

return Blender
