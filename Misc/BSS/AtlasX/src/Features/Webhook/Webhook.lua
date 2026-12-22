--[[
    Features/Webhook/Webhook.lua
    Posts session stats to a Discord webhook on a timer (Atlas "webhook
    honey stats" / "webhook embed formatting").

    Only the URL you enter receives data. Atlas X has no third-party
    telemetry (Atlas also posted to an external dashboard; that was not
    carried over).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Info = require("Configuration/Info")
local Env = require("Core/Env")
local Util = require("Core/Util")
local Logger = require("Core/Logger")
local TaskManager = require("Core/TaskManager")
local Binder = require("Features/Binder")
local Runner = require("Features/Runner")
local Stats = require("Features/Home/Stats")
local Report = require("Features/Webhook/Report")
local Player = require("Game/Player")
local GameModules = require("Game/GameModules")

local Webhook = {}

local EVENT_CHECK = 15 -- seconds between looks at the quests and the event queue
-- Alert texts that mention a sticker but are not a sticker being collected.
local NOT_A_STICKER = { "Sticker Sprout", "Sticker Stacker", "Ticket (from Hidden Sticker)", "Badge", "Oh!", "🖨️" }

local events = {} -- lines waiting to be sent
local questsSeen = nil -- key -> quest name, the quests active at the last look

function Webhook.validUrl(url)
    url = tostring(url or "")
    return string.match(url, "^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
        or string.match(url, "^https://discordapp%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
        or string.match(url, "^https://ptb%.discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
        or string.match(url, "^https://canary%.discord%.com/api/webhooks/%d+/[%w_%-]+$") ~= nil
end

-- The message: the session stats and switched-on sections, or with `text`
-- only that text (events).
function Webhook.buildPayload(title, text)
    local fields = nil
    if not text then
        fields = {}
        for _, line in ipairs(Stats.summary()) do
            table.insert(fields, { name = line[1], value = line[2], inline = true })
        end
        table.insert(fields, { name = "Current task", value = Runner.status(), inline = false })
        for _, field in ipairs(Report.fields()) do
            table.insert(fields, field)
        end
    end

    local content = nil
    local userId = Util.trim(Config.get("webhook.userid") or "")
    if Config.get("webhook.pinguser") and string.match(userId, "^%d+$") then
        content = "<@" .. userId .. ">"
    end

    return {
        content = content,
        embeds = {
            {
                title = title or (Info.Name .. " - " .. Player.get().Name),
                color = 0x5684FF,
                description = text,
                fields = fields,
                footer = { text = Info.Name .. " v" .. Info.Version },
            },
        },
    }
end

-- Sends one message. Returns (ok, errorMessage).
function Webhook.send(title, text)
    local url = Config.get("webhook.url")
    if not Webhook.validUrl(url) then
        return false, "Invalid webhook URL"
    end
    if not Env.request then
        return false, "This executor has no HTTP request function"
    end
    local body = Util.jsonEncode(Webhook.buildPayload(title, text))
    if not body then
        return false, "Could not encode message"
    end
    local ok, response = pcall(Env.request, {
        Url = url,
        Method = "POST",
        Headers = { ["Content-Type"] = "application/json" },
        Body = body,
    })
    if not ok then
        return false, tostring(response)
    end
    local status = type(response) == "table" and tonumber(response.StatusCode) or nil
    if status and (status < 200 or status >= 300) then
        return false, "HTTP " .. status
    end
    return true
end

-- Send Stickers: the game's own alert when a sticker is collected.
local function onAlert(alert)
    task.wait() -- the text is set just after the label is added
    if not Config.get("webhook.stickers") then
        return
    end
    local ok, raw = pcall(function()
        return alert.Text
    end)
    local text: string = ok and type(raw) == "string" and raw or ""
    if not string.find(text, "Sticker", 1, true) then
        return
    end
    for _, other in ipairs(NOT_A_STICKER) do
        if string.find(text, other, 1, true) then
            return
        end
    end
    local clean = text:gsub("%(Sent To Sticker Inbox%)", ""):gsub("%(from Sprout%)", "")
    table.insert(events, ("Collected sticker: %s <t:%d:R>"):format(Util.trim(clean), os.time()))
end

-- Send Quest Done: a quest that has left the active list was turned in.
local function checkQuests()
    if not Config.get("webhook.questdone") then
        questsSeen = nil
        return
    end
    local stats = GameModules.stats()
    local active = stats and type(stats.Quests) == "table" and stats.Quests.Active
    if type(active) ~= "table" then
        return
    end
    local now = {}
    for _, quest in ipairs(active) do
        if type(quest) == "table" and quest.Name then
            now[quest.Name .. "|" .. tostring(Util.jsonEncode(quest.StartValues or {}))] = quest.Name
        end
    end
    for key, name in pairs(questsSeen or {}) do
        if not now[key] then
            table.insert(events, ("Quest done: %s <t:%d:R>"):format(name, os.time()))
        end
    end
    questsSeen = now
end

local function flush()
    checkQuests()
    if #events == 0 then
        return
    end
    local text = table.concat(events, "\n")
    table.clear(events)
    local ok, err = Webhook.send(Info.Name .. " - " .. Player.get().Name, text)
    if not ok then
        Logger.warn("Webhook: " .. tostring(err))
    end
end

function Webhook.init()
    Binder.toggle("webhook.enabled", function()
        TaskManager:Loop("webhook", function()
            return math.max(Config.get("webhook.interval"), 1) * 60
        end, function()
            local ok, err = Webhook.send()
            if not ok then
                Logger.warn("Webhook: " .. tostring(err))
            end
        end)
        questsSeen = nil
        table.clear(events)
        local gui = Player.get():FindFirstChild("PlayerGui")
        local screen = gui and gui:FindFirstChild("ScreenGui")
        local alerts = screen and screen:FindFirstChild("Alerts")
        if alerts then
            TaskManager:Add("webhook.alerts", alerts.ChildAdded:Connect(onAlert))
        end
        TaskManager:Loop("webhook.events", EVENT_CHECK, flush)
    end, function()
        TaskManager:Cancel("webhook")
        TaskManager:Cancel("webhook.alerts")
        TaskManager:Cancel("webhook.events")
    end, { automation = false })
end

return Webhook
