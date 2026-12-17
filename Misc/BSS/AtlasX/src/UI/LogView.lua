--[[
    UI/LogView.lua
    A scrolling list of log lines: one wrapped TextLabel per line, coloured by level, following
    the newest line while the view is at the bottom. Used by the Console tab; it has no source
    of its own: the owner pushes entries in (view:Add) or replaces them (view:SetEntries).

        local view = LogView.new(parent, {
            Name = "ActionLog",
            Position = UDim2.fromOffset(6, 34),
            Size = UDim2.new(1, -12, 1, -40),
            Colors = { Info = Color3 ... },     -- level -> text colour
        })
        view:Add({ time = "12:00:01", level = "Info", message = "..." })

    An entry is { time, level, message }. Only the newest MAX_LINES lines are kept.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Theme = require("UI/Theme")
local Create = require("UI/Create")

local LogView = {}

local MAX_LINES = 200
local MAX_MESSAGE = 600 -- characters of one line; a stack trace does not need more

function LogView.new(parent, options)
    options = options or {}
    local colors = options.Colors or {}
    local frame = Create("Frame", {
        Name = options.Name or "LogView",
        BackgroundColor3 = Theme.Colors.Section,
        Position = options.Position or UDim2.fromOffset(6, 6),
        Size = options.Size or UDim2.new(1, -12, 1, -12),
        Parent = parent,
    }, { Create.corner(Theme.Sizes.Corner) })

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

    local view = { Frame = frame, Entries = {} }
    local labels = {}
    local order = 0

    local function nearBottom()
        local maxScroll = scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y
        return maxScroll <= 0 or scroll.CanvasPosition.Y >= maxScroll - 30
    end

    local function lineText(entry)
        return ("[%s] [%s] %s"):format(entry.time, entry.level, string.sub(entry.message, 1, MAX_MESSAGE))
    end

    local function push(entry, follow)
        order += 1
        table.insert(view.Entries, entry)
        local label = Create.text({
            Name = "Line",
            Text = lineText(entry),
            TextColor3 = colors[entry.level] or Theme.Colors.Text,
            TextSize = 14, -- [Atlas] console lines: Ubuntu 14
            TextWrapped = true,
            Font = Theme.Fonts.Console,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = order,
            Parent = scroll,
        })
        table.insert(labels, label)
        if #labels > MAX_LINES then
            table.remove(labels, 1):Destroy()
            table.remove(view.Entries, 1)
        end
        if follow then
            task.defer(function()
                scroll.CanvasPosition = Vector2.new(0, math.max(scroll.AbsoluteCanvasSize.Y, 0))
            end)
        end
    end

    -- Adds one line; the view scrolls along when it was at the bottom.
    function view:Add(entry)
        push(entry, nearBottom())
    end

    function view:Clear()
        for _, label in ipairs(labels) do
            label:Destroy()
        end
        table.clear(labels)
        table.clear(view.Entries)
    end

    -- Replaces every line with `entries` (the newest MAX_LINES) and scrolls to the end.
    function view:SetEntries(entries)
        view:Clear()
        local first = math.max(1, #entries - MAX_LINES + 1)
        for index = first, #entries do
            push(entries[index], false)
        end
        task.defer(function()
            scroll.CanvasPosition = Vector2.new(0, math.max(scroll.AbsoluteCanvasSize.Y, 0))
        end)
    end

    function view:Text()
        local parts = {}
        for _, entry in ipairs(view.Entries) do
            table.insert(parts, lineText(entry))
        end
        return table.concat(parts, "\n")
    end

    return view
end

return LogView
