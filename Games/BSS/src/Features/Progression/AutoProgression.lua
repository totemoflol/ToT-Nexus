--[[
    Features/Progression/AutoProgression.lua
    Atlas "Auto Progression": works through the route (Atlas's route format,
    stored in config.toys.route; see Features/Progression/Route.lua).

    Recovered Atlas behaviour kept here (Pass 5 handlers 60, 61 and 91):
      * route import/export as JSON with Atlas's checks and messages: the
        text must contain "{" and "}", is decoded with pcall ("Route
        imported", "Failed to import route", "Invalid route data",
        "Exported route to clipboard"); importing resets the progress
        (Atlas: cache.time = nil); an empty route means the built-in one;
      * the route is walked in order every cycle, but its items are bought
        cheapest first (progression.cheapest; off: as the route names them).
        See "The shopping" below;
      * Purchase: item category from the progression item table (tools,
        sprinklers, gliders, planters, accessories), ownership from the
        player's stats, cost from ItemPackages.GetCost; an item that cannot
        be identified turns Auto Progression off ("Unknown progression
        item:"); a cost in materials is reported as "Auto Progression
        (<item>): Missing x<n>";
      * crafted items cost honey plus materials (GetCost returns a list).
        An item whose materials are missing is passed over for now and the
        next one is tried; the step finishes only when every item is owned.
      * planters go by the game's name ("PlasticPlanter", "Blue
        ClayPlanter"; display names work too) and count as owned while
        one is in the player's inventory or standing in a field;
      * items no shop sells (ToT Hub found Blue Clay, Red Clay, Candy and
        Pesticide planters this way) are passed over with a message; Atlas
        buys some of them at the Dapper Bear's planter shop, which ToT Hub
        does not do;
      * Bees: hive slots ("Purchasing hive slot") and basic eggs ("Buying
        basic eggs") until the hive has that many bees;
      * Field: the last field in the list the bee count allows becomes
        autofarm.field1;
      * Codes: PromoCodeEvent, in the main Bee Swarm place only.
      * Event bees: not a step, looked after in every pass (eventBees).
    Not included: Beesmas present delivery ("Present" steps are kept in the route and passed over).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Util = require("Core/Util")
local Backoff = require("Core/Backoff")
local FileSystem = require("Core/FileSystem")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Runner = require("Features/Runner")
local Stats = require("Features/Home/Stats")
local Route = require("Features/Progression/Route")
local Data = require("Game/Data")
local HiveComps = require("Game/HiveComps")
local HivePlan = require("Game/HivePlan")
local RoutePresets = require("Game/RoutePresets")
local GameModules = require("Game/GameModules")
local Hive = require("Game/Hive")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")
local Toys = require("Game/Toys")
local Blender = require("Features/Progression/Blender")
local JellyShop = require("Features/Progression/JellyShop")
local Materials = require("Features/Progression/Materials")
local TicketShop = require("Features/Progression/TicketShop")

local AutoProgression = {}

local MAX_ATTEMPTS = 3
local MAIN_PLACE_ID = 1537690962 -- Atlas redeems route codes only here
local PROBE_CATEGORIES = { "Accessory", "Collector", "Sprinkler", "Parachute", "Eggs" }

-- bought: { { name, at = os.time() } }, what it paid for, oldest first (for View Progress); pace: honey an hour
local progress = { skipped = {}, attempts = {}, codes = {}, bought = {} }
local BOUGHT_KEPT = 100
local statusText = "Off"
local workingOn = nil -- { step = index, item = name or nil }: what the last whole pass ended with
local currentIndex = nil
local LOG_AGAIN = 600 -- seconds before the same line (whatever its numbers) is logged again
local lastLogged = {} -- the text without its numbers -> os.clock()
local warnedTypes = {}
local UNDO_STEPS = 20
local undo = {} -- { route, name, grind } before the last edits
local glanceAt = -math.huge -- os.clock() of the last look at the shopping (see glance)

local function remember()
    table.insert(undo, { route = Util.deepCopy(Config.get("progression.route") or {}), name = Config.get("progression.preset"), grind = Config.get("progression.grind") })
    if #undo > UNDO_STEPS then
        table.remove(undo, 1)
    end
end

-- Route helpers ----------------------------------------------------------

-- The route in use: config.toys.route (ToT Hub path progression.route), or
-- the built-in route when it is empty.
function AutoProgression.route()
    local custom = Config.get("progression.route")
    local route = Route.normalize(custom)
    if #route > 0 then
        return route
    end
    return Data.DefaultRoute
end

-- Atlas handler 61. Returns ok, message.
function AutoProgression.importRoute(text)
    text = Util.trim(text or "")
    if text == "" or not (string.find(text, "{", 1, true) and string.find(text, "}", 1, true)) then
        return false, "Invalid route data"
    end
    local decoded = Util.jsonDecode(text)
    if type(decoded) ~= "table" then
        return false, "Failed to import route"
    end
    if type(decoded.toys) == "table" and type(decoded.toys.route) == "table" then
        decoded = decoded.toys.route -- a whole config was pasted: take its route
    elseif type(decoded.route) == "table" then
        decoded = decoded.route
    end
    local route = Route.normalize(decoded)
    local problem = Route.validate(route)
    if problem then
        return false, "Invalid route data (" .. problem .. ")"
    end
    remember()
    Config.set("progression.preset", "Imported")
    Config.set("progression.route", route)
    AutoProgression.resetProgress() -- Atlas: cache.time = nil
    Logger.info("Auto Progression: route imported (" .. #route .. " steps)")
    return true, "Route imported"
end

-- Atlas handler 60: JSONEncode(config.toys.route or default).
function AutoProgression.exportRoute()
    return Util.jsonEncode(AutoProgression.route())
end

-- Atlas "reset route": toys.route = false (built-in route).
function AutoProgression.resetRoute()
    Config.set("progression.route", {})
end

-- Route editor (Progression tab) -----------------------------------------------

-- `change(route)` edits a copy of the route in use; returning false drops the edit.
function AutoProgression.editRoute(change)
    local route = Util.deepCopy(AutoProgression.route())
    if change(route) == false or #route == 0 then
        return false
    end
    remember()
    Config.set("progression.route", route)
    return true
end

function AutoProgression.undoEdit()
    local before = table.remove(undo)
    if not before then
        return false
    end
    if before.name ~= Config.get("progression.preset") then
        Config.set("progression.grind", before.grind) -- choosing a colour had switched it on
    end
    Config.set("progression.preset", before.name)
    Config.set("progression.route", before.route)
    return true
end

-- A route to build from nothing: only a bee goal.
function AutoProgression.newRoute()
    remember()
    Config.set("progression.preset", "My Route")
    Config.set("progression.route", { Route.newStep("Bees") })
end

-- The player's own routes, by name.
function AutoProgression.savedNames()
    local own = {}
    for name in pairs(Config.get("progression.saved") or {}) do
        table.insert(own, name)
    end
    table.sort(own)
    return own
end

local function presetRoute(name)
    local saved = (Config.get("progression.saved") or {})[name]
    if saved then
        return Route.normalize(saved), "Your own route"
    end
    return RoutePresets.get(name)
end

-- The name of the route in use, with "(changed)" once it was edited.
function AutoProgression.presetLabel()
    local name = tostring(Config.get("progression.preset"))
    local route = presetRoute(name)
    local same = route and Util.valuesEqual(route, Route.normalize(Config.get("progression.route")))
    return same and name or name .. " (changed)"
end

-- Loads a preset or a saved route (Undo brings the old one back). What is owned already is
-- passed over, so the progress stays. Returns its note, or nil when there is no such route.
function AutoProgression.loadPreset(name)
    local route, note = presetRoute(name)
    if not route then
        return nil
    end
    remember()
    Config.set("progression.preset", name)
    Config.set("progression.route", route)
    if #route > 0 and not (Config.get("progression.saved") or {})[name] then
        Config.set("progression.grind", true) -- Blue and Red live from their materials
    end
    return note
end

-- Saves the route in use under `name`. Returns ok, message.
function AutoProgression.savePreset(name)
    name = Util.trim(tostring(name or ""))
    if name == "" or #name > 40 then
        return false, "Give the route a name (40 letters at most)"
    elseif RoutePresets.get(name) then
        return false, name .. " is a built-in preset; choose another name"
    end
    local saved = Util.deepCopy(Config.get("progression.saved") or {})
    saved[name] = Util.deepCopy(AutoProgression.route())
    Config.set("progression.saved", saved)
    Config.set("progression.preset", name)
    return true, "Saved as " .. name
end

function AutoProgression.deletePreset(name)
    local saved = Util.deepCopy(Config.get("progression.saved") or {})
    if not saved[name] then
        return false
    end
    saved[name] = nil
    Config.set("progression.saved", saved)
    Config.set("progression.preset", RoutePresets.BUILT_IN)
    return true
end

-- Hive stages --------------------------------------------------------------------

local STAGE_SECONDS = 2 -- the Hive builder asks many times a second
local stageAt, stage = -math.huge, nil

-- The hive stage the Hive builder works towards now, or nil.
function AutoProgression.hiveStage()
    if not (Config.get("progression.enabled") and Config.get("progression.buildhive")) then
        return nil
    end
    if os.clock() - stageAt >= STAGE_SECONDS then
        stageAt, stage = os.clock(), (Route.stageFor(AutoProgression.route(), Hive.beeCount()))
    end
    return stage
end

-- Saved progress -------------------------------------------------------------

local function progressPath()
    return Info.Folder .. "/cache/progression-" .. Player.get().Name .. ".json"
end

local function saveProgress()
    local json = Util.jsonEncode(progress)
    if json then
        FileSystem.write(progressPath(), json, false)
    end
end

local function loadProgress()
    local ok, content = FileSystem.read(progressPath())
    local decoded = ok and Util.jsonDecode(content) or nil
    progress = { skipped = {}, attempts = {}, codes = {}, bought = {} }
    if type(decoded) == "table" then
        for key in pairs(progress) do
            if type(decoded[key]) == "table" then
                progress[key] = decoded[key]
            end
        end
        progress.pace = tonumber(decoded.pace)
    end
end

function AutoProgression.resetProgress()
    progress = { skipped = {}, attempts = {}, codes = {}, bought = progress.bought, pace = progress.pace }
    saveProgress()
    table.clear(lastLogged)
    glanceAt = -math.huge
    Logger.info("Auto Progression: progress reset")
end

local function rememberBought(name)
    local list = progress.bought
    for index = #list, 1, -1 do
        if list[index].name == name then
            table.remove(list, index) -- bought again (a planter that was used up): only the last time counts
        end
    end
    table.insert(list, { name = name, at = os.time() })
    if #list > BOUGHT_KEPT then
        table.remove(list, 1)
    end
end

-- What Auto Progression bought on this account, oldest first: { { name, at = os.time() } }.
function AutoProgression.bought()
    return progress.bought
end

-- Items ------------------------------------------------------------------

-- Shop category of `item`: the item table first, then ItemPackages.GetCost.
function AutoProgression.category(item)
    local category = Data.progressionCategory(item)
    if category then
        return category
    end
    for _, candidate in ipairs(PROBE_CATEGORIES) do
        if GameModules.price(item, candidate) then
            return candidate
        end
    end
    return nil
end

-- The name the shop and the stats use for `item` (planters have their own).
local function gameName(item, category)
    if category == "Eggs" then
        return Data.planterId(item) or item
    end
    return item
end

local function listHas(list, item)
    if type(list) ~= "table" then
        return false
    end
    if list[item] then
        return true
    end
    for _, value in pairs(list) do
        if value == item or (type(value) == "table" and value.Type == item) then
            return true
        end
    end
    return false
end

-- True when the stats say the player owns `item`; nil when unknown.
function AutoProgression.owns(stats, item, category)
    if type(stats) ~= "table" then
        return nil
    end
    if category == "Eggs" then
        local eggs = stats.Eggs
        if type(eggs) ~= "table" then
            return nil
        end
        local id = Data.planterId(item) or item
        if (tonumber(eggs[id]) or 0) > 0 then
            return true
        end
        if Data.planterId(item) then
            -- A planter standing in a field is not in the inventory.
            for _, planter in ipairs(GameModules.myPlacedPlanters()) do
                if tostring(planter.Type) .. "Planter" == id then
                    return true
                end
            end
        end
        return false
    end
    local plural = category == "Accessory" and "Accessories" or (category .. "s")
    if listHas(stats[plural], item) then
        return true
    end
    return listHas(stats.Accessories, item) or listHas(stats.Collectors, item) or nil
end

local function honeyBudget()
    return Player.honey() - math.max(Config.get("progression.keephoney") or 0, 0)
end

local function setStatus(text)
    statusText = text
end

-- Logs `text`, unless the same line with other numbers was logged in the last LOG_AGAIN seconds
-- (a route waits for several things at once, and all of them are looked at in every cycle).
local function logOnce(text)
    local key = text:gsub("%d[%d%.,]*%a?", "#")
    local now = os.clock()
    if now - (lastLogged[key] or -math.huge) >= LOG_AGAIN then
        lastLogged[key] = now
        Logger.info(text)
    end
end

-- Steps ----------------------------------------------------------------------
-- Each returns "done" (move on), "busy" (worked on it this cycle), "wait"
-- (needs honey, bees or time) or "stop" (Auto Progression turned off).

-- Value of an accessory (Accessories.Get: Slot, Cost) or nil.
local function accessoryInfo(name)
    local module = GameModules.get("Accessories")
    if not module or type(module.Get) ~= "function" then
        return nil
    end
    local ok, info = Env.gameCall(module.Get, name)
    return ok and type(info) == "table" and info or nil
end

--[[
    True when equipping the item just bought would be an upgrade. Routes buy
    items in their own order, and an earlier item bought late (or one bought
    after a skip) must not replace better gear: an accessory is put on only
    when its slot is empty or holds something cheaper (Accessories.Cost),
    and a collector only when the one held costs less in the shop (one with
    no shop price, such as an event or quest collector, is kept).
]]
function AutoProgression.isUpgrade(name, category, equippedBefore)
    local stats = GameModules.stats()
    if type(stats) ~= "table" then
        return false
    end
    if category == "Accessory" then
        local info = accessoryInfo(name)
        if not info or type(info.Slot) ~= "string" then
            return false
        end
        local equipped = equippedBefore
        if equipped == nil then
            equipped = type(stats.EquippedAccessories) == "table" and stats.EquippedAccessories[info.Slot]
        end
        if not equipped or equipped == "" then
            return true
        end
        local current = accessoryInfo(equipped)
        return current ~= nil and tonumber(current.Cost) ~= nil and tonumber(info.Cost) ~= nil
            and tonumber(info.Cost) > tonumber(current.Cost)
    elseif category == "Collector" then
        local equipped = equippedBefore
        if equipped == nil then
            equipped = stats.EquippedCollector
        end
        if not equipped or equipped == "" then
            return true
        end
        local new, current = GameModules.price(name, "Collector"), GameModules.price(equipped, "Collector")
        return new ~= nil and current ~= nil and new.honey > current.honey
    end
    return false
end

--[[
    True when `item` would be no better than what is worn now, so buying it only wastes honey
    (a Backpack while a Canister is on). Only said when both can be compared: the same accessory
    slot with a shop cost each, or a collector / sprinkler with a shop price each.
]]
function AutoProgression.isNoBetter(name, category)
    local stats = GameModules.stats()
    if type(stats) ~= "table" then
        return false
    end
    if category == "Accessory" then
        local info = accessoryInfo(name)
        if not info or type(info.Slot) ~= "string" or type(stats.EquippedAccessories) ~= "table" then
            return false
        end
        local equipped = stats.EquippedAccessories[info.Slot]
        local current = equipped and equipped ~= "" and accessoryInfo(equipped)
        return current and tonumber(current.Cost) ~= nil and tonumber(info.Cost) ~= nil
            and tonumber(current.Cost) >= tonumber(info.Cost) or false
    elseif category == "Collector" or category == "Sprinkler" then
        local equipped = category == "Collector" and stats.EquippedCollector or stats.EquippedSprinkler
        if not equipped or equipped == "" or equipped == "None" then
            return false
        end
        local new, current = GameModules.price(name, category), GameModules.price(equipped, category)
        return new ~= nil and current ~= nil and current.honey > 0 and current.honey >= new.honey
    end
    return false
end

-- What is worn in the slot `name` would take (accessory) or as the collector.
function AutoProgression.wornIn(name, category)
    local stats = GameModules.stats()
    if type(stats) ~= "table" then
        return nil
    end
    if category == "Accessory" then
        local info = accessoryInfo(name)
        return info and type(info.Slot) == "string" and type(stats.EquippedAccessories) == "table"
            and stats.EquippedAccessories[info.Slot] or nil
    elseif category == "Collector" then
        return stats.EquippedCollector
    end
    return nil
end

-- Materials in `price` the player lacks: { { Type, missing } }.
local function missingMaterials(price)
    local stats = GameModules.stats()
    local eggs = stats and type(stats.Eggs) == "table" and stats.Eggs or {}
    local missing = {}
    for _, material in ipairs(price.materials) do
        local have = tonumber(eggs[material.Type]) or 0
        if have < material.Amount then
            table.insert(missing, { Type = material.Type, Amount = material.Amount - have })
        end
    end
    return missing
end

local WORN = { Accessory = true, Collector = true, Sprinkler = true, Parachute = true } -- put on by the purchase

-- Tries to buy `item`, which can be paid. One that fails MAX_ATTEMPTS times is skipped from then on.
local function purchase(item, name, category)
    local honey = Player.honey()
    -- The game wears whatever is bought at once (ItemPackages Accessory
    -- PurchaseEffect -> Equip); remember what was worn to put it back.
    local wornBefore = AutoProgression.wornIn(name, category)
    Logger.info("Purchasing " .. item)
    local ok, err = Remotes.purchase(name, category, 1)
    task.wait(1.5)
    local owned = AutoProgression.owns(GameModules.stats(), item, category)
    local spent = honey - Player.honey()
    if ok and (owned or (owned == nil and spent > 0)) then
        Logger.success("Auto Progression: bought " .. item)
        setStatus("Bought " .. item)
        progress.attempts[item] = nil
        rememberBought(item)
        saveProgress()
        glanceAt = -math.huge
        if wornBefore and wornBefore ~= "" and not (Config.get("progression.equip") and AutoProgression.isUpgrade(name, category, wornBefore)) then
            task.wait(0.5)
            Remotes.equip(wornBefore, category)
            Logger.info(("Auto Progression: kept %s on (%s is not an upgrade)"):format(wornBefore, item))
        elseif WORN[category] then
            Remotes.noteWorn(name, category)
            Logger.info("Auto Progression: wearing " .. item)
        end
        return
    end

    local attempts = (progress.attempts[item] or 0) + 1
    progress.attempts[item] = attempts
    if attempts >= MAX_ATTEMPTS then
        progress.skipped[item] = true
        Logger.warn(("Auto Progression: skipped %s after %d failed purchases (%s)"):format(item, attempts, tostring(err or "not bought")))
    else
        setStatus(("Purchase of %s failed (%d/%d)"):format(item, attempts, MAX_ATTEMPTS))
    end
    saveProgress()
end

-- The shopping -------------------------------------------------------------------
--[[
    All items of the steps the route has come to are one list, cheapest first: what its materials are there
    for and the honey is, is bought. Honey is saved for the first one that lacks nothing else. Items before it
    lack materials; the first of them that can be got to is the goal instead, because it is cheaper: a 4.4B
    sprinkler is no reason to leave a 75M belt lying for a week. Honey piles up meanwhile and still buys
    whatever it reaches. Only what the honey is there for within JUMP_HOURS goes first after all.
    With progression.cheapest off the route's own order counts, and what only needs honey always goes first.
]]
local JUMP_HOURS = 2
local PACE_SECONDS = 900 -- after so long the honey per hour means something
local PACE_CHANGE = 0.25 -- kept in the progress file when it is off by more than this share

local function amounts(price)
    local materials = {}
    for _, material in ipairs(price.materials) do
        materials[material.Type] = (materials[material.Type] or 0) + material.Amount
    end
    return materials
end

local function cheapestFirst()
    return Config.get("progression.cheapest") ~= false
end

-- true when the route has nothing left to do about `item`: owned, skipped, or no better than what is worn
local function settled(stats, item, category)
    return progress.skipped[item] == true or AutoProgression.owns(stats, item, category) == true
        or (Config.get("progression.skipworse") and AutoProgression.isNoBetter(gameName(item, category), category)) or false
end

-- Honey an hour on this account: this session's, at its start the last one's. nil: not known yet.
local function pace()
    if Stats.uptime() < PACE_SECONDS then
        return progress.pace
    end
    local now, kept = Stats.honeyPerHour(), progress.pace or 0
    if math.abs(now - kept) > PACE_CHANGE * math.max(now, kept) then
        progress.pace = math.floor(now)
        saveProgress()
    end
    return now
end

-- True when the honey `entry` lacks comes in within JUMP_HOURS. Once it is the goal a bit more is allowed,
-- so that it does not go back and forth at the edge.
local function soon(entry)
    local perHour = pace()
    local hours = workingOn and workingOn.item == entry.item and JUMP_HOURS * 1.5 or JUMP_HOURS
    return perHour ~= nil and entry.price.honey - honeyBudget() <= perHour * hours
end

--[[
    Every open item of the route in the order it is gone about:
        { step = index, item, category, name = the game's, price, craft, group, gated, place }
    Items of one group are worked on side by side. The next group starts where a step is to be finished
    before the others (no "Continue"), or is to wait for more bees.
    Also returns groups = { [group] = { last = its last step (nil: the route's), step and bees = where it
    waits and for how many } }, what no shop sells and what is no item at all ({ item, group } each).
]]
local function openItems(route, stats)
    local list, groups, unsold, unknown = {}, { {} }, {}, {}
    local group, bees, seen = 1, Hive.beeCount(), {}
    for index, step in ipairs(route) do
        if step.Type == "Purchase" then
            local open = false
            if (tonumber(step.Bees) or 0) > bees then
                groups[group].last = index - 1
                group += 1
                groups[group] = { step = index, bees = step.Bees }
            end
            for _, item in ipairs(Route.dataList(step.Data)) do
                if not seen[item] then
                    seen[item] = true
                    local category = AutoProgression.category(item)
                    if not category then
                        table.insert(unknown, { item = item, group = group })
                    elseif not settled(stats, item, category) then
                        local name = gameName(item, category)
                        local price = GameModules.price(name, category)
                        if price then
                            open = true
                            table.insert(list, {
                                step = index,
                                item = item,
                                category = category,
                                name = name,
                                price = price,
                                craft = step.Craft == true,
                                group = group,
                                gated = groups[group].bees ~= nil,
                                place = #list + 1,
                            })
                        else
                            table.insert(unsold, { item = item, group = group })
                        end
                    end
                end
            end
            if open and not step.Continue then
                groups[group].last = index
                group += 1
                groups[group] = {}
            end
        end
    end
    local byPrice = cheapestFirst()
    table.sort(list, function(a, b)
        if a.group ~= b.group then
            return a.group < b.group
        elseif byPrice and a.price.honey ~= b.price.honey then
            return a.price.honey < b.price.honey
        end
        return a.place < b.place
    end)
    return list, groups, unsold, unknown
end

--[[
    The shopping as it stands; nothing is bought.
        list      openItems, and its unsold and unknown items
        group     the group that is worked on; gate: the bees it still waits for (then nothing below is set)
        reach     the last step the route has come to (its Field, Bees and Codes steps count up to there)
        short     what lacks materials, up to the item saved for: with missing = { { Type, Amount } } and
                  materials = { Type = amount it costs }
        buy       can be bought now; tickets: what it still lacks and the ticket shops sell, bought right before
        save      lacks only honey (and such tickets)
        goal      what is worked on: an entry of `short`, or `save`
        near      true when all the goal's materials can be got to
]]
local function look(route, stats)
    local list, groups, unsold, unknown = openItems(route, stats)
    local view = { list = list, unsold = unsold, unknown = unknown, short = {}, group = list[1] and list[1].group or 1 }
    local group = list[1] and groups[view.group] or {}
    view.gate, view.reach = group.bees, group.bees and group.step or group.last or #route
    if view.gate then
        return view
    end
    for _, entry in ipairs(list) do
        if entry.group ~= view.group then
            break
        end
        local missing = missingMaterials(entry.price)
        entry.tickets = #missing > 0 and TicketShop.price(missing) and missing or nil -- bought together with it
        if #missing > 0 and not entry.tickets then
            entry.missing, entry.materials = missing, amounts(entry.price)
            table.insert(view.short, entry)
        elseif entry.price.honey <= math.max(honeyBudget(), 0) then
            view.buy = entry
            break
        else
            view.save = entry
            break
        end
    end
    local wanted, reachable = nil, false
    if #view.short > 0 then
        wanted, reachable = Materials.pick(view.short, stats)
    end
    view.goal = view.save
    if wanted and (not view.save or reachable and cheapestFirst() and not soon(view.save)) then
        view.goal, view.near = wanted, reachable
    end
    local first = view.buy or view.save
    if first then -- what comes after it in the route waits for it
        view.reach = math.max(first.step, view.goal and view.goal.step or 0)
    end
    return view
end

local GLANCE_SECONDS = 3
local glanced = nil

-- The same for whoever only shows it: up to GLANCE_SECONDS old. nil when the stats cannot be read.
local function glance()
    if os.clock() - glanceAt >= GLANCE_SECONDS then
        local stats = GameModules.stats()
        glanceAt, glanced = os.clock(), type(stats) == "table" and look(AutoProgression.route(), stats) or nil
    end
    return glanced
end

-- [Atlas] "Craft": true makes the Blender produce what the items lack. One order per pass: for the
-- first item within reach, then the next one from what that leaves, then the others. What the item
-- honey is saved for costs is not crafted away.
-- Returns the item and the material asked for.
local function askBlender(view)
    local stats = GameModules.stats() -- a purchase or a hive slot may have come before
    if type(stats) ~= "table" then
        return nil
    end
    local keep, later = {}, {}
    if view.save then
        Blender.reserve(keep, amounts(view.save.price))
    end
    local function order(entry)
        for _, material in ipairs(entry.craft and entry.missing or {}) do
            local lacking = material.Amount - Blender.making(material.Type)
            if lacking > 0 then
                local ok, reason = Blender.want(material.Type, lacking, keep)
                if ok then
                    return entry.item, material.Type
                end
                logOnce(("Auto Progression: cannot craft %s: %s"):format(material.Type, tostring(reason)))
            end
        end
        return nil
    end
    for _, entry in ipairs(view.short) do
        if Materials.reachable(entry.materials, stats, entry.craft) then
            local item, material = order(entry)
            if item then
                return item, material
            end
            Blender.reserve(keep, entry.materials)
        else
            table.insert(later, entry)
        end
    end
    for _, entry in ipairs(later) do
        local item, material = order(entry)
        if item then
            return item, material
        end
    end
    return nil
end

local function craft(view)
    local item, material = askBlender(view)
    if not item then
        Blender.forget() -- what an earlier pass asked for
    end
    return item, material
end

--[[
    Royal Jelly for the goal's next order at the Blender, or for the goal itself when that is all it lacks
    (Features/Progression/JellyShop: only while the player allows it). `waiting`: the honey a hive slot or an
    egg is being saved for. That goes first when it is less than all the jelly the goal still takes.
]]
local function buyJelly(view, waiting)
    local goal = view.goal
    if not (JellyShop.on() and goal and goal.missing and view.near) then
        return
    end
    local last = #goal.missing == 1 and goal.missing[1].Type == "RoyalJelly" -- the goal takes the jelly itself
    if Blender.busy() and not last then
        return
    end
    if waiting then
        local all = 0
        for _, row in ipairs(Materials.rows(goal.materials, GameModules.stats())) do
            all = row.material == "RoyalJelly" and row.missing or all
        end
        local cost = JellyShop.cost(math.max(all, 1)) or 0
        if waiting < cost then
            JellyShop.say(("the next hive slot or egg comes first: %s honey, the jelly for the %s takes %s"):format(
                Util.formatNumber(waiting), Data.itemLabel(goal.item), Util.formatNumber(cost)))
            return
        end
    end
    local keep = {}
    if view.save then
        Blender.reserve(keep, amounts(view.save.price))
    end
    if last then
        JellyShop.supply(goal.missing[1].Amount, goal.missing[1].Amount)
    elseif goal.craft and not Blender.closed() then
        for _, material in ipairs(goal.missing) do
            local short, per = Blender.jellyShort(material.Type, material.Amount, keep)
            if short then
                if short > 0 then
                    JellyShop.supply(short, per)
                end
                return
            end
        end
    end
end

--[[
    The items the route is short of materials for, in the order they are gone about: { { item, materials =
    { Type = amount the item costs }, step = index } }. Steps that wait for more bees are left out.
]]
function AutoProgression.shortItems()
    local view = glance()
    local list = {}
    for _, entry in ipairs(view and view.list or {}) do
        if not entry.gated and #missingMaterials(entry.price) > 0 then
            table.insert(list, { step = entry.step, item = entry.item, materials = amounts(entry.price), craft = entry.craft })
        end
    end
    return list
end

-- The material that keeps `item` out of reach now ("Stinger"), or nil: nothing that is switched on brings it.
function AutoProgression.outOfReach(item)
    local view = glance()
    local stats = view and GameModules.stats()
    for _, entry in ipairs(stats and view.list or {}) do
        if entry.item == item and entry.missing then
            for _, row in ipairs(Materials.rows(entry.materials, stats)) do
                if not row.reach then
                    return (string.gsub(row.material, "(%l)(%u)", "%1 %2"))
                end
            end
        end
    end
    return nil
end

-- { [item] = its place } of the open items, in the order they are gone about.
function AutoProgression.order()
    local view = glance()
    local places = {}
    for place, entry in ipairs(view and view.list or {}) do
        places[entry.item] = place
    end
    return places
end

-- "owned", "skipped", "better" (something as good is worn) or "open", for the route editor.
function AutoProgression.itemState(item)
    if progress.skipped[item] then
        return "skipped"
    end
    local category = AutoProgression.category(item)
    local stats = category and GameModules.stats()
    if not stats then
        return "open"
    elseif AutoProgression.owns(stats, item, category) then
        return "owned"
    end
    return settled(stats, item, category) and "better" or "open"
end

-- What the shop asks for a route item (GameModules.price), or nil.
function AutoProgression.itemPrice(item)
    local category = AutoProgression.category(item)
    return category and GameModules.price(gameName(item, category), category)
end

-- What it is working on: { step = index, item = name or nil }, nil while it is off or the route is
-- complete. The last whole pass counts: currentStep() runs through the route during one.
function AutoProgression.task()
    return Config.get("progression.enabled") and workingOn or nil
end

-- The same, or what it would start with. nil when the route is complete.
function AutoProgression.goal()
    local task = AutoProgression.task()
    if task then
        return task
    end
    local view = glance()
    local entry = view and (view.buy or view.goal or view.list[1])
    for index, step in ipairs(AutoProgression.route()) do
        if entry and index >= entry.step then
            break
        elseif step.Type == "Codes" and not step.Group and #Route.dataList(step.Data) > 0 and not select(2, AutoProgression.stepState(step)) then
            return { step = index }
        end
    end
    return entry and { step = entry.step, item = entry.item } or nil
end

-- What goal() still costs: { honey, have, rows (Materials.rows), materials = { { Type, Amount } }, craft },
-- nil when it is no item for sale.
function AutoProgression.goalCost(goal)
    local price = goal.item and AutoProgression.itemPrice(goal.item)
    if not price then
        return nil
    end
    local step = AutoProgression.route()[goal.step]
    return {
        honey = price.honey,
        have = Player.honey(),
        rows = Materials.rows(amounts(price), GameModules.stats()),
        materials = price.materials,
        craft = step ~= nil and step.Craft == true,
    }
end

-- The last thing it said about that, without the step: "Saving for Glider (1.2M / 5M honey)".
function AutoProgression.doing()
    return (string.gsub(statusText, "^Auto Progression %((.-)%): ", "%1: "))
end

-- How far a step is: a short text and true when it is done. For the route editor's loop.
function AutoProgression.stepState(step)
    local data = Route.dataList(step.Data)
    if #data == 0 and step.Type ~= "Present" then
        return "empty", false
    elseif step.Type == "Purchase" then
        local done = 0
        for _, item in ipairs(data) do
            done += AutoProgression.itemState(item) ~= "open" and 1 or 0
        end
        return ("%d/%d"):format(done, #data), done == #data
    elseif step.Type == "Bees" then
        local bees, target = Hive.beeCount(), tonumber(step.Data) or 0
        return ("%d/%d"):format(math.min(bees, target), target), bees >= target
    elseif step.Type == "Field" then
        local field = AutoProgression.fieldFor(step, Hive.beeCount())
        return field and (field:gsub(" Field$", "")) or "-", false
    elseif step.Type == "Hive" then
        if Hive.beeCount() < (tonumber(step.Bees) or 0) then
            return ("from %d bees"):format(step.Bees), false
        end
        local cells = Hive.owned() and Hive.cells() or {}
        local owned = HivePlan.evaluate(cells, HivePlan.MODE_COUNTS, {}, {}).owned
        local comp = HiveComps.get(step.Data)
        local bees = type(step.Cells) == "table" and HivePlan.counts(step.Cells) or comp and comp.bees or {}
        local have, need = HiveComps.progress({ bees = bees }, owned)
        return ("%d/%d bees"):format(have, need), need > 0 and have >= need
    elseif step.Type == "Codes" then
        local used = 0
        for _, code in ipairs(data) do
            used += progress.codes[tostring(code)] and 1 or 0
        end
        return ("%d/%d"):format(used, #data), used == #data
    end
    return "not run", false
end

-- Items of the whole route that need nothing more, and all of them.
function AutoProgression.itemProgress()
    local done, total = 0, 0
    for _, step in ipairs(AutoProgression.route()) do
        for _, item in ipairs(step.Type == "Purchase" and Route.dataList(step.Data) or {}) do
            total += 1
            done += AutoProgression.itemState(item) ~= "open" and 1 or 0
        end
    end
    return done, total
end

function AutoProgression.currentStep()
    return Config.get("progression.enabled") and currentIndex or nil
end

local NEEDED_SECONDS = 30
local neededAt, neededSet = -math.huge, nil

-- Materials the rest of the route is short of ({ Type = true }, Blender ingredients included), or
-- nil when it cannot be told. Kept NEEDED_SECONDS: it prices every item of the route.
function AutoProgression.materialsNeeded()
    if os.clock() - neededAt < NEEDED_SECONDS then
        return neededSet
    end
    local stats = GameModules.stats()
    if type(stats) ~= "table" then
        return nil
    end
    local required = {}
    for _, step in ipairs(AutoProgression.route()) do
        if step.Type == "Purchase" then
            for _, item in ipairs(Route.dataList(step.Data)) do
                local category = not progress.skipped[item] and AutoProgression.category(item)
                local name = category and gameName(item, category)
                if name and not AutoProgression.owns(stats, item, category)
                    and not (Config.get("progression.skipworse") and AutoProgression.isNoBetter(name, category)) then
                    local price = GameModules.price(name, category)
                    for _, material in ipairs(price and price.materials or {}) do
                        required[material.Type] = (required[material.Type] or 0) + material.Amount
                    end
                end
            end
        end
    end
    neededAt, neededSet = os.clock(), Blender.shortages(required, stats)
    return neededSet
end

local HATCH_PER_PASS = 12 -- empty cells filled in one pass
local BETTER_EGGS = { "Mythic", "Diamond", "Gold", "Silver" } -- held eggs, used before a Basic egg

local function heldEgg()
    local stats = GameModules.stats()
    local eggs = stats and type(stats.Eggs) == "table" and stats.Eggs or {}
    for _, name in ipairs(BETTER_EGGS) do
        if (tonumber(eggs[name]) or 0) > 0 then
            return name
        end
    end
    return (tonumber(eggs.Basic) or 0) > 0 and "Basic" or nil
end

-- Fills empty cells (better held eggs first, then Basic eggs bought with honey).
-- Returns the number hatched and, when it stopped for honey, the egg's price.
local function fillCells(target)
    local hatched = 0
    while hatched < HATCH_PER_PASS and Hive.beeCount() < target do
        local cell = Hive.emptyCells()[1]
        if not cell then
            break
        end
        local egg = heldEgg()
        if not egg then
            local cost = GameModules.cost("Basic", "Eggs")
            if cost and honeyBudget() < cost then
                return hatched, cost
            end
            Remotes.purchase("Basic", "Eggs", 1)
            task.wait(0.8)
            egg = "Basic"
        end
        Remotes.event("ConstructHiveCellFromEgg", cell.x, cell.y, egg, 1, false)
        local filled = Util.waitFor(function()
            local now = Hive.cellAt(cell.x, cell.y)
            return now ~= nil and not Hive.isEmptyType(now.type)
        end, 3, 0.2)
        if not filled then
            break -- not accepted (no egg after all): try again next pass
        end
        hatched += 1
        Logger.success(("Auto Progression: hatched a %s egg (%d bees)"):format(egg, Hive.beeCount()))
    end
    return hatched
end

-- Returns "done", "busy" or "wait" and the honey it waits for.
local function beesStep(step)
    local target = tonumber(step.Data) or 0
    if Hive.beeCount() >= target then
        return "done"
    end
    if #Hive.emptyCells() > 0 then
        local _, price = fillCells(target)
        if price then
            setStatus(("Saving for a basic egg (%s honey)"):format(Util.formatNumber(price)))
            logOnce("Auto Progression: " .. statusText)
            return "wait", price
        end
        setStatus(("Hatching eggs (%d/%d bees)"):format(Hive.beeCount(), target))
        return "busy"
    end
    local owned = Hive.unlockedCount()
    local cost = GameModules.cost("Hive Slot", "HiveSlot")
    if cost and honeyBudget() < cost then
        setStatus(("Next hive slot: %s honey"):format(Util.formatNumber(cost)))
        logOnce("Auto Progression: " .. statusText)
        return "wait", cost
    end
    Logger.info("Purchasing hive slot")
    Remotes.purchase("Hive Slot", "HiveSlot", 1)
    task.wait(1.5)
    if Hive.unlockedCount() > owned then
        Logger.success("Auto Progression: bought hive slot " .. (owned + 1))
        rememberBought("Hive slot " .. (owned + 1))
        saveProgress()
        return "busy"
    end
    setStatus("Waiting for honey for hive slot " .. (owned + 1))
    return "wait"
end

-- Last field in the step's list that the bee count allows (Atlas walks the
-- list from the end), or nil.
function AutoProgression.fieldFor(step, bees)
    local fields = Route.dataList(step.Data)
    for index = #fields, 1, -1 do
        local info = Data.FieldInfo[fields[index]]
        if info and info.bees <= bees then
            return fields[index]
        end
    end
    return nil
end

-- Event bees ---------------------------------------------------------------------
-- Not a step of the route: always looked after while Auto Progression is on, before the route in
-- every pass, and never holding it up. [Atlas handler 91] a held event egg is hatched; a bee not
-- yet received is claimed at its "<name> Bee Claimer" toy or its egg is bought (tickets).

local eventTries = Backoff.new(60, 1800) -- bee name -> what was tried last did not work
local claimable = nil -- the bee whose claimer is to be visited (the "Event Bee" job, so no other job moves the character)

local function heldEventEgg(stats, name)
    return (tonumber(type(stats.Eggs) == "table" and stats.Eggs[name .. "Bee"]) or 0) > 0
end

local function receivedBee(stats, name)
    local egg = name .. "Bee"
    local purchases = type(stats.Purchases) == "table" and type(stats.Purchases.Eggs) == "table" and stats.Purchases.Eggs
    local received = type(stats.Totals) == "table" and type(stats.Totals.EggsReceived) == "table" and stats.Totals.EggsReceived
    return (purchases and purchases[egg] ~= nil) or (received and received[egg] ~= nil) or false
end

local function gotEventBee(name)
    local stats = GameModules.stats()
    return stats ~= nil and (heldEventEgg(stats, name) or receivedBee(stats, name))
end

local function hatchEventEgg(name)
    local cell = Hive.emptyCells()[1]
    if not cell then
        return nil -- the egg waits for an empty cell
    end
    local before = Hive.beeCount()
    for _, eggName in ipairs({ name, name .. "Bee" }) do
        Remotes.event("ConstructHiveCellFromEgg", cell.x, cell.y, eggName, 1, false)
        task.wait(1.5)
        if Hive.beeCount() > before then
            Logger.success(("Auto Progression: hatched the %s Bee"):format(name))
            return true
        end
    end
    return false
end

-- true: a step further, false: it failed, nil: nothing to do now.
local function getEventBee(name, stats)
    if heldEventEgg(stats, name) then
        return hatchEventEgg(name)
    elseif receivedBee(stats, name) then
        return nil
    end
    local claimer = name .. " Bee Claimer"
    if Toys.exists(claimer) then
        if not claimable and not Toys.blockedReason(claimer) then
            claimable = name
        end
        return nil
    end
    local price = GameModules.price(name .. "Bee", "Eggs")
    if not price or #missingMaterials(price) > 0 or price.honey > math.max(honeyBudget(), 0) then
        return nil -- not sold now, or the tickets are not there yet
    end
    purchase(name .. "Bee", name .. "Bee", "Eggs")
    -- told by the stats, so what the server refuses is not tried again in every pass
    task.wait(1)
    return gotEventBee(name)
end

local function eventResult(name, result)
    if result then
        eventTries:Clear(name)
    elseif result == false then
        local wait = eventTries:Fail(name)
        Logger.warn(("Auto Progression: the %s Bee did not work out, next try in %s"):format(name, Util.formatDuration(wait)))
    end
end

local function claimEventBee(job)
    local name = claimable
    if not name then
        return
    end
    Runner.setStatus("Claiming the " .. name .. " Bee")
    local ok, reason = Toys.activate(name .. " Bee Claimer", function()
        return Runner.shouldContinue(job)
    end)
    if not ok and reason == "cancelled" then
        return -- a job that comes first; this one runs again after it
    end
    task.wait(1)
    eventResult(name, gotEventBee(name))
    claimable = nil
end

local function eventBees()
    for _, name in ipairs(RoutePresets.eventBees(Config.get("progression.preset"))) do
        local stats = GameModules.stats()
        if stats and not eventTries:Waiting(name) then
            eventResult(name, getEventBee(name, stats))
        end
    end
end

-- "1 of 3" and "Cobalt (144 / 250 tickets)" (nil: none left), for the Progression tab's loop.
function AutoProgression.eventStatus()
    local names = RoutePresets.eventBees(Config.get("progression.preset"))
    local stats = GameModules.stats()
    if not stats then
        return "-"
    end
    local done, nextText = 0, nil
    for _, name in ipairs(names) do
        if heldEventEgg(stats, name) then
            nextText = nextText or name .. " (egg waits for an empty cell)"
        elseif receivedBee(stats, name) then
            done += 1
        elseif not nextText then
            local price = GameModules.price(name .. "Bee", "Eggs")
            local ticket = price and price.materials[1]
            nextText = name
            if ticket and ticket.Type == "Ticket" then
                local have = tonumber(type(stats.Eggs) == "table" and stats.Eggs.Ticket) or 0
                nextText = ("%s (%s / %s tickets)"):format(name, Util.formatNumber(have), Util.formatNumber(ticket.Amount))
            end
        end
    end
    return ("%d of %d"):format(done, #names), nextText
end

local BSS_GROUP = 3982592 -- the Bee Swarm Simulator group (Atlas's check for "Group" codes)
local inGroup = nil -- asked once

local function isInBssGroup()
    if inGroup == nil then
        local ok, result = pcall(function()
            return Player.get():IsInGroup(BSS_GROUP)
        end)
        if not ok then
            return false
        end
        inGroup = result == true
    end
    return inGroup
end

local function codesStep(step)
    if game.PlaceId ~= MAIN_PLACE_ID then
        return "done"
    end
    -- [Atlas] a step with "Bees" is passed over until the hive has that many; "Group" codes only work
    -- for members of the game's group. Neither holds up the route, and the codes stay unredeemed.
    if step.Bees and Hive.beeCount() < step.Bees then
        return "done"
    end
    if step.Group and not isInBssGroup() then
        return "done"
    end
    local redeemed = false
    for _, code in ipairs(Route.dataList(step.Data)) do
        code = tostring(code)
        if not progress.codes[code] then
            if not Remotes.connected() then
                return "wait" -- a code sent now would be lost but remembered as redeemed
            end
            local ok, err = Remotes.event("PromoCodeEvent", code)
            progress.codes[code] = true
            saveProgress()
            if ok then
                Logger.info("Auto Progression: redeemed code " .. code)
            else
                Logger.warn("Auto Progression: code " .. code .. " failed: " .. tostring(err))
            end
            redeemed = true
            task.wait(1.5) -- the game answers codes one at a time
        end
    end
    return redeemed and "busy" or "done"
end

-- What the goal lacks, as text: "x50 Enzymes, x25 Oil".
local function missingText(entry)
    local parts = {}
    for _, material in ipairs(entry.missing) do
        table.insert(parts, ("x%d %s"):format(material.Amount, material.Type))
    end
    return table.concat(parts, ", ")
end

-- One pass over the route: the steps beside the shopping as far as it has come, then one purchase or one
-- order at the Blender. The last Field step on that way decides the farm field.
-- Returns the index of the step being worked on.
-- [Atlas] a "Bees" step is a goal worked ALONGSIDE the rest (hive slots and eggs are bought as they
-- can be afforded), not a gate: "Bees to 50" ahead of the shopping list must not stop the shopping.
-- What waits for a bee count says so itself (a step's "Bees").
function AutoProgression.cycle()
    if not Remotes.connected() then
        setStatus("Disconnected from the server")
        return nil
    elseif not Hive.ready() then
        setStatus("Waiting for your hive")
        return nil
    end
    eventBees()
    local stats = GameModules.stats()
    if type(stats) ~= "table" or not GameModules.get("ItemPackages") then
        setStatus("Waiting for the game's data")
        return nil
    end
    local route, bees = AutoProgression.route(), Hive.beeCount()
    local view = look(route, stats)
    for _, entry in ipairs(view.unknown) do
        if entry.group <= view.group then
            Logger.warn("Unknown progression item: " .. tostring(entry.item))
            Config.setLocal("progression.enabled", false) -- Atlas turns the toggle off; here only for this account
            return nil
        end
    end
    for _, entry in ipairs(view.unsold) do
        if entry.group <= view.group then
            progress.skipped[entry.item] = true
            saveProgress()
            Logger.warn(("Auto Progression: %s is not sold in a shop that can be used; skipped"):format(entry.item))
        end
    end

    local entry = view.buy or view.goal or view.gate and view.list[1] or nil
    local field = nil
    local beesIndex, beesStatus, beesPrice = nil, nil, nil -- the bee goal still being worked on
    local function done(index, item)
        currentIndex, workingOn = index, index and { step = index, item = item } or nil
        if field and Config.get("autofarm.field1") ~= field then
            Logger.info("Auto Progression: farming " .. field)
            Config.setLocal("autofarm.field1", field) -- this account's own
        end
        return index
    end
    for index = 1, view.reach do
        local step = route[index]
        if step.Type == "Bees" then
            if not beesIndex then -- one bee goal per pass
                local progressMade, price = beesStep(step)
                if progressMade == "busy" or progressMade == "wait" then
                    beesIndex, beesStatus, beesPrice = index, statusText, price
                end
            end
        elseif step.Type == "Field" then
            field = AutoProgression.fieldFor(step, bees) or field
        elseif step.Type == "Codes" then
            if codesStep(step) ~= "done" then
                return done(index)
            end
        elseif step.Type ~= "Purchase" and step.Type ~= "Hive" and not warnedTypes[step.Type] then -- (the Hive builder does hives)
            warnedTypes[step.Type] = true
            Logger.warn(("Auto Progression: '%s' steps are kept in the route but not run"):format(tostring(step.Type)))
        end
    end

    if view.gate then
        setStatus(("Waiting for %d bees"):format(view.gate))
        return done(view.reach)
    elseif view.buy and entry.price.honey <= math.max(honeyBudget(), 0) then -- a hive slot may have come first
        if entry.tickets and not TicketShop.supply(entry.tickets) then
            return done(entry.step, entry.item) -- the next pass goes on without them
        end
        purchase(entry.item, entry.name, entry.category)
        craft(view)
        return done(entry.step, entry.item)
    elseif entry then
        buyJelly(view, beesPrice)
        local crafting, material = craft(view)
        if entry == view.goal and entry.missing then
            local notes = {}
            for _, lack in ipairs(entry.missing) do
                if Blender.making(lack.Type) > 0 then
                    table.insert(notes, "crafting " .. lack.Type)
                end
            end
            if crafting == entry.item then
                table.insert(notes, material .. " is next at the Blender")
            end
            setStatus(("Auto Progression (%s): Missing %s%s"):format(entry.item, missingText(entry),
                #notes > 0 and (" (%s)"):format(table.concat(notes, ", ")) or ""))
            logOnce(statusText)
        else
            setStatus(("Saving for %s (%s / %s honey)"):format(entry.item, Util.formatNumber(Player.honey()), Util.formatNumber(entry.price.honey)))
            logOnce("Auto Progression: " .. statusText)
        end
        return done(entry.step, entry.item)
    end
    Blender.forget()
    if beesIndex then
        setStatus(beesStatus)
        return done(beesIndex)
    end
    setStatus("Route complete")
    return done(nil)
end

function AutoProgression.status()
    if not Config.get("progression.enabled") then
        return "Off"
    end
    local route = AutoProgression.route()
    local step = currentIndex and route[currentIndex]
    local position = step and ("Step %d of %d: %s"):format(currentIndex, #route, Route.label(step)) or "Route complete"
    local blender = Blender.busy() and ("\nBlender: " .. Blender.status()) or ""
    return position .. "\n" .. statusText .. blender
end

function AutoProgression.init()
    loadProgress()
    Blender.askAgain = function()
        local stats = GameModules.stats()
        if type(stats) == "table" then
            craft(look(AutoProgression.route(), stats))
        end
    end
    JellyShop.init()
    TicketShop.init()
    Runner.register({
        Name = "Event Bee",
        Priority = 81, -- a short trip, above the planters (80)
        StuckWatch = true,
        TripPauseMax = 0, -- eventTries waits
        Ready = function()
            return claimable ~= nil and Config.get("progression.enabled") == true
        end,
        Run = claimEventBee,
    })
    Binder.toggle("progression.enabled", function()
        Logger.info("Auto Progression started")
        setStatus("Starting")
        TaskManager:Loop("progression", function()
            return math.max(Config.get("progression.interval"), 5)
        end, function()
            AutoProgression.cycle()
        end)
    end, function()
        TaskManager:Cancel("progression")
        claimable = nil
        setStatus("Off")
    end)
    Config.onChanged("progression.route", function()
        table.clear(lastLogged)
        stageAt = -math.huge
        currentIndex, workingOn = nil, nil
        neededAt, glanceAt = -math.huge, -math.huge
    end)
    Config.onChanged("progression.cheapest", function()
        workingOn, glanceAt = nil, -math.huge
    end)
end

return AutoProgression
