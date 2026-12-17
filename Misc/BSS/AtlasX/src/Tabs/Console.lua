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
    This tab is separate from the floating console (Debug > Show Console).
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Env = require("Core/Env")
local Logger = require("Core/Logger")
local Services = require("Core/Services")
local Runner = require("Features/Runner")
local Theme = require("UI/Theme")
local Create = require("UI/Create")
local LogView = require("UI/LogView")

local ACTION_COLOR = Color3.fromRGB(120, 200, 255) -- a change of Atlas X's status
local OUTPUT_INFO_COLOR = Color3.fromRGB(130, 190, 255)
local OUTPUT_HISTORY = 150 -- lines of the game's log read when the Output view opens

local function timeText(unix)
    local ok, text = pcall(os.date, "%H:%M:%S", unix)
    return ok and text or "--:--:--"
end

local function outputLevel(messageType)
    if messageType == Enum.MessageType.MessageError then
        return "Error"
    elseif messageType == Enum.MessageType.MessageWarning then
        return "Warn"
    elseif messageType == Enum.MessageType.MessageInfo then
        return "Info"
    end
    return "Output"
end

return function(window)
    local tab = window:AddTab({ Name = "Console", Custom = true })
    local maid = window.Maid

    local colors = {}
    for level, color in pairs(Logger.Colors) do
        colors[level] = color
    end
    colors.Action = ACTION_COLOR
    colors.Output = Logger.Colors.Info

    -- the two views --------------------------------------------------------------------
    local viewPosition = UDim2.fromOffset(6, 34)
    local viewSize = UDim2.new(1, -12, 1, -40)
    local actions = LogView.new(tab.Frame, { Name = "ActionLog", Position = viewPosition, Size = viewSize, Colors = colors })
    local output = LogView.new(tab.Frame, {
        Name = "OutputLog",
        Position = viewPosition,
        Size = viewSize,
        Colors = {
            Output = Logger.Colors.Info,
            Info = OUTPUT_INFO_COLOR,
            Warn = Logger.Colors.Warn,
            Error = Logger.Colors.Error,
        },
    })
    output.Frame.Visible = false

    -- Actions: Atlas X's log, then every status change after it
    for _, entry in ipairs(Logger.history()) do
        actions:Add(entry)
    end
    maid:Give(Logger.subscribe(function(entry)
        actions:Add(entry)
    end))
    -- a status that only changes in its numbers (a countdown) or repeats is one line
    local lastShape = nil
    maid:Give(Runner.onStatus(function(text)
        local shape = string.gsub(tostring(text), "%d+", "#")
        if text == "" or shape == lastShape then
            return
        end
        lastShape = shape
        actions:Add({ time = timeText(os.time()), level = "Action", message = tostring(text) })
    end))

    -- Output: the game's console, read only while this view is open
    local current = "Actions"
    local outputClearedAt = 0
    local outputConnection = nil

    local function outputEntry(item)
        return {
            time = timeText(item.timestamp),
            level = outputLevel(item.messageType),
            message = tostring(item.message),
        }
    end

    local function stopOutput()
        if outputConnection then
            outputConnection:Disconnect()
            outputConnection = nil
        end
    end

    local function startOutput()
        if outputConnection then
            return
        end
        local entries = {}
        local ok, history = pcall(function()
            return Services.LogService:GetLogHistory()
        end)
        if ok and type(history) == "table" then
            for index = math.max(1, #history - OUTPUT_HISTORY + 1), #history do
                if history[index].timestamp >= outputClearedAt then
                    table.insert(entries, outputEntry(history[index]))
                end
            end
        end
        output:SetEntries(entries)
        outputConnection = Services.LogService.MessageOut:Connect(function(message, messageType)
            output:Add(outputEntry({ message = message, messageType = messageType, timestamp = os.time() }))
        end)
    end

    local function refreshOutput()
        if current == "Output" and tab.Frame.Visible then
            startOutput()
        else
            stopOutput()
        end
    end
    maid:Give(tab.Frame:GetPropertyChangedSignal("Visible"):Connect(refreshOutput))
    maid:Give(function()
        stopOutput()
    end)

    -- the bar -------------------------------------------------------------------------------
    local bar = Create("Frame", {
        Name = "Bar",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(6, 6),
        Size = UDim2.new(1, -12, 0, 22),
        Parent = tab.Frame,
    })

    local function barButton(text, anchorRight, offset, width)
        local button = Create("TextButton", {
            Name = text,
            AnchorPoint = Vector2.new(anchorRight and 1 or 0, 0),
            Position = UDim2.new(anchorRight and 1 or 0, offset, 0, 0),
            Size = UDim2.fromOffset(width or 62, 22),
            BackgroundColor3 = Theme.Colors.Control,
            Font = Theme.Fonts.Bold,
            Text = text,
            TextColor3 = Theme.Colors.SubText,
            TextSize = Theme.Sizes.SmallTextSize + 1,
            AutoButtonColor = false,
            Parent = bar,
        }, { Create.corner(Theme.Sizes.Corner) })
        return button
    end

    local viewButtons = {
        Actions = barButton("Actions", false, 0),
        Output = barButton("Output", false, 68),
    }
    local function select(name)
        current = name
        actions.Frame.Visible = name == "Actions"
        output.Frame.Visible = name == "Output"
        for key, button in pairs(viewButtons) do
            local on = key == name
            button.BackgroundTransparency = on and 0 or 0.55
            button.TextColor3 = on and Theme.Colors.Text or Theme.Colors.SubText
        end
        refreshOutput()
    end
    for key, button in pairs(viewButtons) do
        maid:Give(button.MouseButton1Click:Connect(function()
            select(key)
        end))
    end

    local clearButton = barButton("Clear", true, 0)
    local copyButton = barButton("Copy", true, -68)
    maid:Give(clearButton.MouseButton1Click:Connect(function()
        if current == "Actions" then
            actions:Clear()
            Logger.clear()
        else
            outputClearedAt = os.time()
            output:Clear()
        end
    end))
    maid:Give(copyButton.MouseButton1Click:Connect(function()
        local view = current == "Actions" and actions or output
        if Env.setclipboard then
            Env.setclipboard(view:Text())
            window:Notify("Console", "Copied to the clipboard")
        else
            window:Notify("Console", "Clipboard is not available in this executor")
        end
    end))

    select("Actions")
    return tab
end
