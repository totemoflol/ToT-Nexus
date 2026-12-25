--[[
    Features/Misc/Accounts.lua
    The accounts on this device that run ToT Hub (Tabs/Accounts). They have no connection to each other: each
    writes what it is doing into a file the others read, and looks into another one for orders.

        AtlasX/accounts/<player>.json           its report, every REPORT_EVERY seconds
        AtlasX/accounts/<player>.orders.json    what the others want of it: { { id, at, from, what, value }, ... }

        Accounts.list()                     -> the reports, this account's first (Accounts.describe tells the fields)
        Accounts.order(name, "stop", true)  -> id; what can be ordered: ORDERS below, nothing else is ever done
        Accounts.answer(name, id)           -> { ok, text } once it was carried out, nil before

    An order counts for ORDER_SECONDS and only when it was given after that copy started, so a reload is not
    repeated by the copy that comes out of it. The answer stands in the next report, which is written at once.

    Both builds use the same folder. Accounts whose executor has another folder (another device, a phone) cannot
    be seen from here.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Env = require("Core/Env")
local FileSystem = require("Core/FileSystem")
local Logger = require("Core/Logger")
local Services = require("Core/Services")
local TaskManager = require("Core/TaskManager")
local Util = require("Core/Util")
local Runner = require("Features/Runner")
local Autofarm = require("Features/Farming/Autofarm")
local Convert = require("Features/Farming/Convert")
local FarmState = require("Features/Farming/FarmState")
local Stats = require("Features/Home/Stats")
local AutoRejoin = require("Features/Misc/AutoRejoin")
local Data = require("Game/Data")
local Fields = require("Game/Fields")
local Hive = require("Game/Hive")
local Player = require("Game/Player")
local Remotes = require("Game/Remotes")

local Accounts = {}

local FOLDER = Info.MainFolder .. "/accounts"
local REPORT_EVERY, LOOK_EVERY = 5, 2 -- s
local ORDER_SECONDS = 60
local SILENT_SECONDS = 25 -- without a report: closed the hard way, frozen or crashed
local FORGET_SECONDS = 24 * 3600 -- one that has been gone for so long is not listed
local SOURCE, PRIORITY = "accounts", 45 -- a field chosen in the tab goes before sprouts (40), not before the Ant Challenge
Accounts.AS_SET = "As It Is Set" -- the field order that ends that

local startedAt = os.time()
local chosenField = nil
local answer = nil -- { id, ok, text } of the last order carried out
local done = {} -- order id -> true

local function reportPath(name)
    return ("%s/%s.json"):format(FOLDER, name)
end
local function ordersPath(name)
    return ("%s/%s.orders.json"):format(FOLDER, name)
end

local function readTable(path)
    local ok, text = FileSystem.read(path)
    local value = ok and Util.jsonDecode(text) or nil
    return type(value) == "table" and value or nil
end

-- Reports --------------------------------------------------------------------------------------
local function problem()
    if Remotes.connected() then
        return nil
    end
    local ok, message = pcall(function()
        return Services.GuiService:GetErrorMessage()
    end)
    return ok and message ~= "" and message or "The connection to the server is gone"
end

local function report(closed)
    local lost = problem()
    return {
        name = Player.get().Name,
        at = os.time(),
        started = startedAt,
        state = closed and "closed" or lost and "lost" or Runner.isPaused() and "stopped" or Runner.current() and "busy" or "idle",
        status = lost or Autofarm.statusText(),
        field = FarmState.farming() and Autofarm.currentField() or nil,
        chosen = chosenField,
        honey = Player.honey(),
        perHour = Stats.honeyPerHour(),
        bag = Player.pollenPercent(),
        bees = Hive.beeCount(),
        config = Config.currentName(),
        version = Info.Version,
        server = game.JobId,
        place = game.PlaceId,
        answer = answer,
    }
end

local function write(closed)
    local text = Util.jsonEncode(report(closed))
    if text then
        FileSystem.write(reportPath(Player.get().Name), text, false)
    end
end

-- "busy", "idle", "stopped", "lost" (no server any more), "silent" (no report for a while) or "closed"; and the
-- seconds since the last report.
function Accounts.stateOf(entry, now)
    local age = math.max((now or os.time()) - (tonumber(entry.at) or 0), 0)
    if entry.state ~= "closed" and age > SILENT_SECONDS then
        return "silent", age
    end
    return tostring(entry.state), age
end

--[[
    Every account's report with state and age worked out, and
        me     this very account
        here   in the same server as this account
    This account first, then by name.
]]
function Accounts.list()
    local mine = report(false)
    mine.me, mine.age, mine.here = true, 0, true
    local list, now = { mine }, os.time()
    for _, file in ipairs(FileSystem.list(FOLDER, ".json")) do
        local name = string.match(file, "^([%w_]+)%.json$")
        local entry = name and name ~= mine.name and readTable(reportPath(name))
        if entry then
            entry.name = name
            entry.state, entry.age = Accounts.stateOf(entry, now)
            entry.here = entry.server == mine.server and entry.state ~= "closed" and entry.state ~= "silent"
            if entry.age < FORGET_SECONDS then
                table.insert(list, entry)
            end
        end
    end
    table.sort(list, function(a, b)
        if a.me ~= b.me then
            return a.me == true
        end
        return string.lower(a.name) < string.lower(b.name)
    end)
    return list
end

-- True while an account can take orders.
function Accounts.listens(entry)
    return entry.state ~= "closed" and entry.state ~= "silent"
end

-- Takes one that is gone out of the list.
function Accounts.forget(name)
    if string.match(name, "^[%w_]+$") then
        for _, path in ipairs({ reportPath(name), ordersPath(name) }) do
            if FileSystem.exists(path) then
                FileSystem.delete(path)
            end
        end
    end
end

-- Orders ----------------------------------------------------------------------------------------
-- What an account does when it is told to. Each returns whether it can, and a text for whoever asked.
local ORDERS = {}

function ORDERS.stop(value)
    Runner.setPaused(value == true)
    return true, value == true and "Stopped" or "Goes on"
end

function ORDERS.convert()
    local ok, why = Convert.convertNow()
    return ok, ok and "On the way to the hive" or tostring(why)
end

function ORDERS.field(value)
    if value == nil or value == Accounts.AS_SET then
        chosenField = nil
        FarmState.clearOverride(SOURCE)
        return true, "Farms as it is set"
    elseif not Fields.farmable(value) then
        return false, "There is no such field"
    end
    local info, bees = Data.FieldInfo[value], Hive.beeCount()
    if info and info.bees > bees then
        return false, ("%s needs %d bees, it has %d"):format(value, info.bees, bees)
    end
    chosenField = value
    FarmState.setOverride(SOURCE, value, PRIORITY, "chosen under Accounts")
    return true, "Farms the " .. value
end

function ORDERS.config(value)
    local ok, why = Config.load(tostring(value))
    return ok, ok and "Uses " .. tostring(value) or tostring(why)
end

function ORDERS.reload()
    local handle = Env.globals().AtlasX
    if type(handle) ~= "table" or type(handle.Reload) ~= "function" then
        return false, "It cannot be reloaded"
    end
    task.delay(1, handle.Reload) -- the answer is written first
    return true, "Reloads"
end

function ORDERS.rejoin()
    AutoRejoin.now(nil)
    return true, "Joins the game again"
end

-- value = { place, server }
function ORDERS.join(value)
    local place, server = type(value) == "table" and tonumber(value.place), type(value) == "table" and value.server
    if place ~= game.PlaceId or type(server) ~= "string" or not string.match(server, "^[%x%-]+$") then
        return false, "That is no server of this game"
    elseif server == game.JobId and Remotes.connected() then
        return false, "It is there already"
    end
    AutoRejoin.now(server)
    return true, "On the way"
end

local function carryOut(order)
    local run = ORDERS[order.what]
    local ok, good, text = false, false, "It does not know that order"
    if run then
        ok, good, text = pcall(run, order.value)
        if not ok then
            good, text = false, tostring(good)
        end
    end
    answer = { id = order.id, ok = good == true, text = text }
    Logger.info(("Accounts: %s%s asked for \"%s\": %s"):format(tostring(order.from), order.from == Player.get().Name and " (this one)" or "", tostring(order.what), tostring(text)))
    write(false)
    return answer
end

local function look()
    local orders = readTable(ordersPath(Player.get().Name))
    for _, order in ipairs(orders or {}) do
        local at = type(order) == "table" and tonumber(order.at)
        if at and order.id and not done[order.id] then
            done[order.id] = true
            if at >= startedAt and os.time() - at <= ORDER_SECONDS then
                carryOut(order)
            end
        end
    end
end

-- Gives `name` an order. Returns its id (see Accounts.answer), or nil and why not.
function Accounts.order(name, what, value)
    assert(ORDERS[what], "no such order")
    local me, now = Player.get().Name, os.time()
    local order = { id = ("%d-%d"):format(now, math.random(1, 999999)), at = now, from = me, what = what, value = value }
    if name == me then
        done[order.id] = true
        carryOut(order)
        return order.id
    end
    local list = {}
    for _, other in ipairs(readTable(ordersPath(name)) or {}) do
        if type(other) == "table" and now - (tonumber(other.at) or 0) <= ORDER_SECONDS then
            table.insert(list, other)
        end
    end
    table.insert(list, order)
    local ok, why = FileSystem.write(ordersPath(name), Util.jsonEncode(list), false)
    return ok and order.id or nil, why
end

function Accounts.answer(name, id)
    local last = answer
    if name ~= Player.get().Name then
        local entry = readTable(reportPath(name))
        last = entry and entry.answer
    end
    return type(last) == "table" and last.id == id and last or nil
end

function Accounts.init()
    if not FileSystem.available() then
        return
    end
    TaskManager:Loop("accounts.report", REPORT_EVERY, function()
        write(false)
    end)
    TaskManager:Loop("accounts.orders", LOOK_EVERY, function()
        look()
    end)
    TaskManager:Add("accounts.closed", function() -- unloaded
        FarmState.clearOverride(SOURCE)
        write(true)
    end)
end

return Accounts
