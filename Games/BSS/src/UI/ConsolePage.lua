--[[
    UI/ConsolePage.lua
    What is in the console's mini window (Settings > Console), two views:

        Actions   what ToT Hub does: its own log (flights, purchases, quests, bosses, warnings, errors)
                  and every change of its status ("Farming Pepper Patch", "Converting honey" ...)
        Output    the game's console (LogService): prints, warnings and errors of the game and of other
                  scripts; read while it is on screen only

        ConsolePage.record(window)      at the start: from then on the status changes are kept
        ConsolePage.fill(page, window)  builds it into the page of a mini window (UI/Panel)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Console = require("UI/Console")
local Create = require("UI/Create")
local Logger = require("Core/Logger")
local LogView = require("UI/LogView")
local Runner = require("Features/Runner")
local Services = require("Core/Services")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local ConsolePage = {}

local KEPT = 200 -- lines
local OUTPUT_HISTORY = 150 -- lines of the game's log read when the Output view opens
local HEIGHT, BAR = 254, 30 -- px

local LEVELS = {
    [Enum.MessageType.MessageError] = "Error",
    [Enum.MessageType.MessageWarning] = "Warn",
    [Enum.MessageType.MessageInfo] = "Info",
}

local lines = {} -- of the Actions view
local view = nil -- it, once built

local function timeText(unix)
    local ok, text = pcall(os.date, "%H:%M:%S", unix)
    return ok and text or "--:--:--"
end

local function add(entry)
    table.insert(lines, entry)
    if #lines > KEPT then
        table.remove(lines, 1)
    end
    if view then
        view:Add(entry)
    end
end

function ConsolePage.record(window)
    lines, view = table.clone(Logger.history()), nil
    window.Maid:Give(Logger.subscribe(add))
    window.Maid:Give(Logger.onClear(function()
        table.clear(lines)
        if view then
            view:Clear()
        end
    end))
    -- a status that only changes in its numbers (a countdown) or repeats is one line
    local lastShape = nil
    window.Maid:Give(Runner.onStatus(function(text)
        local shape = string.gsub(tostring(text), "%d+", "#")
        if text ~= "" and shape ~= lastShape then
            lastShape = shape
            add({ time = timeText(os.time()), level = "Action", message = tostring(text) })
        end
    end))
end

function ConsolePage.fill(page, window)
    if page.Recording then
        return
    end
    local frame = Create("Frame", {
        Name = "Console",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, HEIGHT),
        LayoutOrder = Create.nextOrder(),
        Parent = page.Box,
    })
    local function newView(name)
        local made = LogView.new(frame, {
            Name = name,
            Position = UDim2.fromOffset(0, BAR),
            Size = UDim2.new(1, 0, 1, -BAR),
            Colors = Console.colors(),
        })
        made.Frame.Visible = false
        return made
    end
    local views = { Actions = newView("ActionLog"), Output = newView("OutputLog") }
    view = views.Actions
    view:SetEntries(lines)

    local current, shown = "Actions", false
    local clearedAt, connection = 0, nil
    local function outputEntry(message, messageType, timestamp)
        return { time = timeText(timestamp), level = LEVELS[messageType] or "Output", message = tostring(message) }
    end
    local function listen(on)
        if on == (connection ~= nil) then
            return
        elseif not on then
            connection:Disconnect()
            connection = nil
            return
        end
        local entries = {}
        local ok, history = pcall(function()
            return Services.LogService:GetLogHistory()
        end)
        for index = math.max(1, (ok and #history or 0) - OUTPUT_HISTORY + 1), ok and #history or 0 do
            local item = history[index]
            if item.timestamp >= clearedAt then
                table.insert(entries, outputEntry(item.message, item.messageType, item.timestamp))
            end
        end
        views.Output:SetEntries(entries)
        connection = Services.LogService.MessageOut:Connect(function(message, messageType)
            views.Output:Add(outputEntry(message, messageType, os.time()))
        end)
    end
    local function refresh()
        listen(shown and current == "Output")
        for name, one in pairs(views) do
            one.Frame.Visible = name == current
            one:SetLive(shown and name == current)
        end
    end

    local bar = Create("Frame", { Name = "Bar", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, BAR - 6), Parent = frame })
    local chips = {}
    for index, name in ipairs({ "Actions", "Output" }) do
        local button, label = Console.button(bar, name, { Left = (index - 1) * 72, Width = 66, Plain = true })
        chips[name] = button
        Theme.style(button, function(_, style, colors)
            local on = current == name
            if on then
                Style.paintAccent(button, style, colors)
                label.TextColor3 = Style.onAccent(colors)
            else
                Style.plain(button)
                button.BackgroundColor3 = colors.Control
                label.TextColor3 = colors.SubText
            end
            button.BackgroundTransparency = on and 0 or 0.55
        end)
        button.MouseButton1Click:Connect(function()
            current = name
            for _, chip in pairs(chips) do
                Theme.restyle(chip)
            end
            refresh()
        end)
    end
    Console.button(bar, "Clear", { Right = 0 }, function()
        if current == "Actions" then
            Logger.clear()
        else
            clearedAt = os.time()
            views.Output:Clear()
        end
    end)
    Console.button(bar, "Copy", { Right = 62 }, function()
        Console.copy(window, views[current]:Text())
    end)

    page:Loop("ui.console.page", 5, function()
        if not shown then
            shown = true
            refresh()
        end
    end)
    page:OnClose(function()
        shown = false
        refresh()
    end)
    window.Maid:Give(function()
        listen(false)
    end)
end

return ConsolePage
