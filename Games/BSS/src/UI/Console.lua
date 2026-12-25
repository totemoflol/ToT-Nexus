--[[
    UI/Console.lua
    The floating console (Atlas's "Show Atlas Console", Settings > Console > Show Console): ToT Hub's log in a
    window of its own that can be dragged.

    It holds a Frame named "Console" with a ScrollingFrame named "ScrollingFrame" and one TextLabel
    per line, kept up to date even while it is hidden: the structure the Hive Monitor in this
    repository reads.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Anonymous = require("Features/Misc/Anonymous")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Env = require("Core/Env")
local Logger = require("Core/Logger")
local LogView = require("UI/LogView")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Console = {}

local BAR = 30 -- px

-- The level colours: Atlas's in the Classic style, the theme's softer ones in Modern.
function Console.colors()
    if Theme.isModern() then
        return { Info = "SubText", Success = "Good", Warn = "Caution", Error = "Bad", Debug = "Hint", Action = "Accent2", Output = "SubText" }
    end
    local colors = table.clone(Logger.Colors)
    colors.Action = Color3.fromRGB(120, 200, 255) -- a change of ToT Hub's status
    colors.Output = colors.Info
    return colors
end

-- Puts the lines of a log on the clipboard and says so. In Anonymous Mode as they are shown, without names.
function Console.copy(window, text)
    if Env.setclipboard then
        Env.setclipboard(Anonymous.text(text))
        window:Notify("Console", "Copied to the clipboard")
    else
        window:Notify("Console", "Clipboard is not available in this executor")
    end
end

-- A small button for a console's bar. `right`: px from the right edge, else `left`.
function Console.button(parent, text, place, onClick)
    local button = Create("TextButton", {
        Name = text,
        AnchorPoint = Vector2.new(place.Right and 1 or 0, 0.5),
        Position = UDim2.new(place.Right and 1 or 0, place.Right and -place.Right or place.Left, 0.5, 0),
        Size = UDim2.fromOffset(place.Width or 56, 20),
        Text = "",
        AutoButtonColor = false,
        Parent = parent,
    }, { Create.corner("Corner") })
    local label = Create.text({
        Name = "Label",
        Text = text,
        Font = Theme.Fonts.Bold,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.fromScale(1, 1),
        ZIndex = 2,
        Parent = button,
    })
    if place.Plain then
        return button, label
    end
    Style.button(button, label)
    button.MouseButton1Click:Connect(onClick)
    return button, label
end

function Console.build(window)
    local frame = Create("Frame", {
        Name = "ConsoleWindow",
        Active = true,
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 12, 1, -12),
        Size = UDim2.fromOffset(440, 260),
        BackgroundColor3 = "@Window",
        BorderSizePixel = 0,
        Visible = false,
        Parent = window.Hud,
    }, { Create.corner("CardCorner") })
    Style.edge(frame, 0.85)
    local bar = Create("Frame", {
        Name = "TopBar",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, BAR),
        Parent = frame,
    })
    Create.text({
        Name = "Title",
        Text = "Console",
        Font = Theme.Fonts.Bold,
        TextSize = 13,
        Position = UDim2.fromOffset(12, 0),
        Size = UDim2.new(1, -200, 1, 0),
        Parent = bar,
    })
    Drag.move(bar, frame)

    local view = LogView.new(frame, {
        Name = "Console",
        Position = UDim2.fromOffset(6, BAR),
        Size = UDim2.new(1, -12, 1, -BAR - 6),
        Colors = Console.colors(),
    })
    view:SetEntries(Logger.history())
    view:SetLive(true)
    window.Maid:Give(Logger.subscribe(function(entry)
        view:Add(entry)
    end))
    window.Maid:Give(Logger.onClear(function()
        view:Clear()
    end))

    Console.button(bar, "Close", { Right = 6 }, function()
        Config.set("ui.console", false)
    end)
    Console.button(bar, "Copy", { Right = 66 }, function()
        Console.copy(window, view:Text())
    end)
    Console.button(bar, "Clear", { Right = 126 }, Logger.clear)
    return frame
end

return Console
