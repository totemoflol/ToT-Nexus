--[[
    UI/Console.lua
    Log view (Atlas "Atlas Console": timestamped lines, coloured by tag,
    auto-scrolling).

    The view is a Frame named "Console" holding a ScrollingFrame named
    "ScrollingFrame" with one TextLabel per line - the structure the Atlas
    Hive Monitor in this repository searches for, so it works with Atlas X.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Logger = require("Core/Logger")
local Theme = require("UI/Theme")
local Create = require("UI/Create")

local Console = {}

local MAX_LINES = 200

function Console.build(parent, maid)
    local frame = Create("Frame", {
        Name = "Console",
        BackgroundColor3 = Theme.Colors.Section,
        Position = UDim2.fromOffset(6, 36),
        Size = UDim2.new(1, -12, 1, -42),
        Parent = parent,
    }, { Create.corner(6), Create.stroke(Theme.Colors.Stroke, 1, 0.3) })

    local scroll = Create("ScrollingFrame", {
        Name = "ScrollingFrame",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = Theme.Colors.Stroke,
        Parent = frame,
    }, { Create.list(1), Create.padding(6, 8, 6, 8) })

    local lines = {}
    local order = 0

    local function nearBottom()
        local maxScroll = scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y
        return maxScroll <= 0 or scroll.CanvasPosition.Y >= maxScroll - 30
    end

    local function addLine(entry)
        local follow = nearBottom()
        order += 1
        local label = Create.text({
            Name = "Line",
            Text = ("[%s] [%s] %s"):format(entry.time, entry.level, entry.message),
            TextColor3 = Logger.Colors[entry.level] or Theme.Colors.Text,
            TextSize = Theme.Sizes.SmallTextSize + 1,
            TextWrapped = true,
            Font = Enum.Font.Code,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = order,
            Parent = scroll,
        })
        table.insert(lines, label)
        if #lines > MAX_LINES then
            table.remove(lines, 1):Destroy()
        end
        if follow then
            task.defer(function()
                scroll.CanvasPosition = Vector2.new(0, math.max(scroll.AbsoluteCanvasSize.Y, 0))
            end)
        end
    end

    for _, entry in ipairs(Logger.history()) do
        addLine(entry)
    end
    maid:Give(Logger.subscribe(addLine))

    local console = { Frame = frame }

    function console.clear()
        for _, label in ipairs(lines) do
            label:Destroy()
        end
        table.clear(lines)
        Logger.clear()
    end

    function console.text()
        local parts = {}
        for _, entry in ipairs(Logger.history()) do
            table.insert(parts, ("[%s] [%s] %s"):format(entry.time, entry.level, entry.message))
        end
        return table.concat(parts, "\n")
    end

    return console
end

return Console
