--[[
    Tabs/Accounts.lua
    The accounts on this device that run ToT Hub (Features/Misc/Accounts).

    left   All Accounts   what they make together; stop them all, bring them all here
           the list       press one to look at it
    right  the chosen one: its numbers, and what it can be told to do. Settings are not in here: accounts that use
           the same config are in step anyway (Settings > Configs)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Accounts = require("Features/Misc/Accounts")
local Config = require("Configuration/ConfigManager")
local Fields = require("Game/Fields")
local AccountList = require("UI/AccountList")
local Util = require("Core/Util")
local Widgets = require("UI/Widgets")

local ANSWER_SECONDS = 12 -- without one by then it says so
local STATES = { -- what stands in the list and the colour of it
    busy = { "" },
    idle = { "idle" },
    stopped = { "stopped", "Caution" },
    lost = { "disconnected", "Bad" },
    silent = { "no answer", "Bad" },
    closed = { "closed", "Disabled" },
}

local function ago(seconds)
    local minutes = seconds // 60
    return minutes < 1 and "less than a minute ago" or minutes < 60 and ("%d min ago"):format(minutes) or ("%dh %dm ago"):format(minutes // 60, minutes % 60)
end

return function(window)
    local tab = window:AddTab({ Name = "Accounts", Split = true })
    local accounts, selected = {}, nil
    local waiting = {} -- orders without an answer yet: { id, name, at }
    local refresh -- defined below

    local function say(name, text)
        window:Notify(name, text, 4)
    end
    local function chosen()
        for _, entry in ipairs(accounts) do
            if entry.name == selected then
                return entry
            end
        end
        return accounts[1]
    end
    local function send(entry, what, value)
        if not Accounts.listens(entry) then
            say(entry.name, entry.state == "closed" and "It is closed" or "It does not answer")
            return
        end
        local id, why = Accounts.order(entry.name, what, value)
        if not id then
            say(entry.name, "The order could not be written: " .. tostring(why))
        elseif entry.me then
            say(entry.name, Accounts.answer(entry.name, id).text)
        else
            table.insert(waiting, { id = id, name = entry.name, at = os.clock() })
        end
        refresh()
    end
    local function sendAll(what, value, others)
        for _, entry in ipairs(table.clone(accounts)) do
            if Accounts.listens(entry) and not (others and entry.me) then
                send(entry, what, value)
            end
        end
    end
    local function here()
        return { place = game.PlaceId, server = game.JobId }
    end

    -- Left -------------------------------------------------------------------
    local all = tab:AddCard("All Accounts")
    local tiles = Widgets.tiles(all, { { "Honey / hour", "Honey", "Running" } })
    local everyone = all:AddRow()
    everyone:AddButton({
        Text = "Stop All",
        Tooltip = "Stop Everything on every account. Their settings stay as they are",
        Callback = function()
            sendAll("stop", true)
        end,
    })
    everyone:AddButton({
        Text = "Go On",
        Callback = function()
            sendAll("stop", false)
        end,
    })
    everyone:AddButton({
        Text = "Bring All Here",
        Confirm = "Press again",
        Tooltip = "The other accounts leave their server and join yours, as long as there is room. ToT Hub starts again there when your executor can do that, else from its autoexec folder",
        Callback = function()
            sendAll("join", here(), true)
        end,
    })
    local rows = tab:AddCard("On This Device")
    local list = AccountList.new(rows, function(name)
        selected = name
        refresh()
    end)
    local alone = rows:AddLabel({ Text = "Other accounts show up here when they run ToT Hub and their executor uses the same workspace folder", Sub = true })

    -- Right ------------------------------------------------------------------
    local card = tab:AddCard("Account", true)
    local title = Widgets.headline(card)
    local status = card:AddLabel({ Text = "-", Sub = true })
    local bag = Widgets.meter(card, "Bag")
    local lines = Widgets.lines(card, 7, 175)
    local main = card:AddRow()
    local stop = main:AddButton({
        Text = "Stop",
        Tooltip = "Stop Everything on this account; press again to go on",
        Callback = function()
            local entry = chosen()
            send(entry, "stop", entry.state ~= "stopped")
        end,
    })
    main:AddButton({
        Text = "Convert Now",
        Callback = function()
            send(chosen(), "convert")
        end,
    })
    card:AddDropdown({
        Text = "Farm In",
        Action = true,
        Wide = true,
        Tooltip = "Sends it to this field until you choose As It Is Set or it starts again. It goes before quests, badges and sprouts",
        Options = function()
            local options = { Accounts.AS_SET }
            return table.move(Fields.names(), 1, #Fields.names(), 2, options)
        end,
        Callback = function(field)
            if field then
                send(chosen(), "field", field)
            end
        end,
    })
    card:AddDropdown({
        Text = "Use Config",
        Action = true,
        Wide = true,
        Tooltip = "Loads a config on this account, now and at every start",
        Options = Config.list,
        Callback = function(name)
            if name then
                send(chosen(), "config", name)
            end
        end,
    })
    local more = card:AddRow()
    more:AddButton({
        Text = "Reload",
        Tooltip = "Starts ToT Hub again on this account",
        Callback = function()
            send(chosen(), "reload")
        end,
    })
    more:AddButton({
        Text = "Rejoin",
        Confirm = "Press again",
        Tooltip = "It leaves and joins the game again, in any server",
        Callback = function()
            send(chosen(), "rejoin")
        end,
    })
    local join = more:AddButton({
        Text = "Join Me",
        Tooltip = "It joins the server you are in, if there is room",
        Callback = function()
            send(chosen(), "join", here())
        end,
    })
    local forget = card:AddButton({
        Text = "Take Off The List",
        Tooltip = "It comes back by itself when it runs again",
        Callback = function()
            Accounts.forget(chosen().name)
            selected = nil
            refresh()
        end,
    })

    local function answers()
        for index = #waiting, 1, -1 do
            local order = waiting[index]
            local answer = Accounts.answer(order.name, order.id)
            if answer or os.clock() - order.at > ANSWER_SECONDS then
                table.remove(waiting, index)
                say(order.name, answer and tostring(answer.text) or "It did not answer")
            end
        end
    end

    local function show(entry)
        title:Set(entry.name, "Good", entry.me and "this one" or entry.here and "in your server" or "")
        local gone = entry.state == "closed" or entry.state == "silent"
        status:Set(gone and ("Last seen %s: %s"):format(ago(entry.age), tostring(entry.status)) or tostring(entry.status))
        local percent = tonumber(entry.bag) or 0
        bag:Set(percent / 100, ("%d%%"):format(percent))
        local bees = tonumber(entry.bees)
        lines:Set({
            { "Honey / hour", Util.formatNumber(entry.perHour) },
            { "Honey", Util.formatNumber(entry.honey) },
            { "Field", entry.field and (entry.field .. (entry.chosen == entry.field and " (yours)" or "")) or "-" },
            { "Bees", bees and tostring(bees) or "-" },
            { "Config", tostring(entry.config) },
            { "Running for", gone and "-" or Util.formatDuration(os.time() - (tonumber(entry.started) or os.time())) },
            { "Version", tostring(entry.version) },
        })
        stop:SetText(entry.state == "stopped" and "Go On" or "Stop")
        card:SetShown(forget.Frame, gone)
        card:SetShown(main.Frame, not gone)
        card:SetShown(more.Frame, not gone)
        more:SetShown(join, not entry.here)
    end

    refresh = function()
        accounts = Accounts.list()
        answers()
        local entry = chosen()
        selected = entry.name
        local shown, running, honey, perHour = {}, 0, 0, 0
        for index, one in ipairs(accounts) do
            local state = STATES[one.state] or STATES.idle
            shown[index] = {
                Key = one.name,
                Name = one.name .. (one.me and " (this one)" or ""),
                Text = Accounts.listens(one) and tostring(one.status) or ago(one.age),
                Value = Accounts.listens(one) and one.state ~= "lost" and Util.formatNumber(one.perHour) .. " / h" or "",
                Note = state[1],
                Color = state[2],
            }
            if one.state == "busy" or one.state == "idle" then
                running += 1
                perHour += tonumber(one.perHour) or 0
            end
            honey += tonumber(one.honey) or 0
        end
        list:Set(shown, selected)
        tiles:Set("Honey / hour", Util.formatNumber(perHour))
        tiles:Set("Honey", Util.formatNumber(honey))
        tiles:Set("Running", ("%d of %d"):format(running, #accounts))
        rows:SetShown(alone.Frame, #accounts < 2)
        show(entry)
    end
    tab:Loop("ui.accounts", 3, refresh)

    return tab
end
