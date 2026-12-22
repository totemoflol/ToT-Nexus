--[[
    Tabs/Console.lua
    The Console tab: two views of what is going on.

        Actions   what Atlas X does: its own log (every line it writes: tweens, walks,
                  purchases, quests, bosses, warnings, errors) and every change of its status
                  ("Farming Pepper Patch", "Converting honey" ...), newest at the bottom
        Output    the game's console (LogService): prints, warnings and errors of the game and
                  of other scripts; read when the view is open, nothing is recorded while it
                  is closed

    Copy puts the open view's text on the clipboard; Clear empties it (Actions also empties
    the log that the Debug > Show Console window shows; Output only hides what was there).
    Lines are only drawn while their view is open.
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

local OUTPUT_HISTORY = 150 -- lines of the game's log read when the Output view opens
local BAR = 34 -- px above the lines

local function timeText(unix)
    local ok, text = pcall(os.date, "%H:%M:%S", unix)
    return ok and text or "--:--:--"
end

local LEVELS = {
    [Enum.MessageType.MessageError] = "Error",
    [Enum.MessageType.MessageWarning] = "Warn",
    [Enum.MessageType.MessageInfo] = "Info",
}

return function(window)
    local tab = window:AddTab({ Name = "Console", Custom = true })
    local maid = window.Maid

    local function newView(name)
        local view = LogView.new(tab.Frame, { Name = name, Colors = Console.colors() })
        view.Frame.Visible = false
        Theme.layout(view.Frame, function(frame, _, modern)
            frame.Position = UDim2.fromOffset(modern and 1 or 6, BAR)
            frame.Size = UDim2.new(1, modern and -10 or -12, 1, -BAR - (modern and 8 or 6))
        end)
        return view
    end
    local views = { Actions = newView("ActionLog"), Output = newView("OutputLog") }
    local actions, output = views.Actions, views.Output

    -- Actions: Atlas X's log, and every change of its status
    actions:SetEntries(Logger.history())
    maid:Give(Logger.subscribe(function(entry)
        actions:Add(entry)
    end))
    maid:Give(Logger.onClear(function()
        actions:Clear()
    end))
    -- a status that only changes in its numbers (a countdown) or repeats is one line
    local lastShape = nil
    maid:Give(Runner.onStatus(function(text)
        local shape = string.gsub(tostring(text), "%d+", "#")
        if text ~= "" and shape ~= lastShape then
            lastShape = shape
            actions:Add({ time = timeText(os.time()), level = "Action", message = tostring(text) })
        end
    end))

    -- Output: the game's console, read only while this view is open
    local current = "Actions"
    local outputClearedAt = 0
    local outputConnection = nil

    local function outputEntry(message, messageType, timestamp)
        return { time = timeText(timestamp), level = LEVELS[messageType] or "Output", message = tostring(message) }
    end

    local function listen(on)
        if on == (outputConnection ~= nil) then
            return
        end
        if not on then
            outputConnection:Disconnect()
            outputConnection = nil
            return
        end
        local entries = {}
        local ok, history = pcall(function()
            return Services.LogService:GetLogHistory()
        end)
        if ok and type(history) == "table" then
            for index = math.max(1, #history - OUTPUT_HISTORY + 1), #history do
                local item = history[index]
                if item.timestamp >= outputClearedAt then
                    table.insert(entries, outputEntry(item.message, item.messageType, item.timestamp))
                end
            end
        end
        output:SetEntries(entries)
        outputConnection = Services.LogService.MessageOut:Connect(function(message, messageType)
            output:Add(outputEntry(message, messageType, os.time()))
        end)
    end

    local function refresh()
        local open = tab.Frame.Visible and window.Visible
        listen(open and current == "Output")
        for name, view in pairs(views) do
            view.Frame.Visible = name == current
            view:SetLive(open and name == current)
        end
    end
    maid:Give(tab.Frame:GetPropertyChangedSignal("Visible"):Connect(refresh))
    maid:Give(window.Main:GetPropertyChangedSignal("Visible"):Connect(refresh))
    maid:Give(function()
        listen(false)
    end)

    -- the bar --------------------------------------------------------------------------------
    local bar = Create("Frame", { Name = "Bar", BackgroundTransparency = 1, Parent = tab.Frame })
    Theme.layout(bar, function(_, _, modern)
        bar.Position = UDim2.fromOffset(modern and 1 or 6, modern and 0 or 4)
        bar.Size = UDim2.new(1, modern and -10 or -12, 0, 28)
    end)

    local chips = {}
    for index, name in ipairs({ "Actions", "Output" }) do
        local button, label = Console.button(bar, name, { Left = (index - 1) * 72, Width = 66, Plain = true })
        chips[name] = button
        Theme.style(button, function(_, style, colors)
            local on = current == name
            if style == "Modern" and on then
                Style.paintAccent(button, style, colors)
                label.TextColor3 = Style.onAccent(colors)
            else
                Style.plain(button)
                button.BackgroundColor3 = colors.Control
                label.TextColor3 = on and colors.Text or colors.SubText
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
            outputClearedAt = os.time()
            output:Clear()
        end
    end)
    Console.button(bar, "Copy", { Right = 62 }, function()
        Console.copy(window, views[current]:Text())
    end)

    refresh()
    return tab
end
