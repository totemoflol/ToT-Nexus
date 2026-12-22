--[[
    UI/LogView.lua
    A scrolling list of log lines, one wrapped TextLabel per line, coloured by level. It follows the
    newest line while the view is at the bottom. The owner pushes the lines in; they are only drawn
    while the view is live, so a closed console costs nothing.

        local view = LogView.new(parent, {
            Name = "ActionLog",
            Position = UDim2.fromOffset(6, 34),
            Size = UDim2.new(1, -12, 1, -40),
            Colors = { Info = Color3 or "Good" ... },     -- level -> text colour or palette key
        })
        view:Add({ time = "12:00:01", level = "Info", message = "..." })
        view:SetLive(true)

    Only the newest MAX_LINES lines are kept.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local LogView = {}

local MAX_LINES = 200
local MAX_MESSAGE = 600 -- characters of one line; a stack trace does not need more

function LogView.new(parent, options)
    local colors = options.Colors or {}
    local frame = Create("Frame", {
        Name = options.Name,
        BorderSizePixel = 0,
        Position = options.Position,
        Size = options.Size,
        Parent = parent,
    }, { Create.corner("CardCorner") })
    Style.surface(frame, "Section", 0.92)
    Theme.glass(frame, "Section")

    local scroll = Create("ScrollingFrame", {
        Name = "ScrollingFrame",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = "@Text",
        ScrollBarImageTransparency = 0.7,
        Parent = frame,
    }, { Create.list(1), Create.padding(6, 8, 6, 9) })

    local view = { Frame = frame, Entries = {}, Live = false }
    local labels = {}
    local order = 0

    local function lineText(entry)
        return ("[%s] [%s] %s"):format(entry.time, entry.level, string.sub(entry.message, 1, MAX_MESSAGE))
    end

    local function toBottom()
        task.defer(function()
            scroll.CanvasPosition = Vector2.new(0, scroll.AbsoluteCanvasSize.Y)
        end)
    end

    local function draw(entry)
        order += 1
        local color = colors[entry.level] or "Text"
        table.insert(labels, Create.text({
            Name = "Line",
            Text = lineText(entry),
            TextColor3 = type(color) == "string" and "@" .. color or color,
            TextSize = 14, -- [Atlas] console lines: Ubuntu 14
            TextWrapped = true,
            Font = Theme.Fonts.Console,
            Size = UDim2.fromScale(1, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = order,
            Parent = scroll,
        }))
    end

    local function wipe()
        for _, label in ipairs(labels) do
            label:Destroy()
        end
        table.clear(labels)
    end

    function view:Add(entry)
        table.insert(view.Entries, entry)
        if #view.Entries > MAX_LINES then
            table.remove(view.Entries, 1)
        end
        if view.Live then
            local below = scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y - scroll.CanvasPosition.Y
            draw(entry)
            if #labels > MAX_LINES then
                table.remove(labels, 1):Destroy()
            end
            if below < 30 then -- was at the bottom
                toBottom()
            end
        end
    end

    -- Draws the lines (the view is open) or drops them (it is closed).
    function view:SetLive(live)
        if live ~= view.Live then
            view.Live = live
            wipe()
            if live then
                for _, entry in ipairs(view.Entries) do
                    draw(entry)
                end
                toBottom()
            end
        end
    end

    -- Replaces every line with `entries`.
    function view:SetEntries(entries)
        local live = view.Live
        view:SetLive(false)
        view.Entries = table.move(entries, math.max(1, #entries - MAX_LINES + 1), #entries, 1, {})
        view:SetLive(live)
    end

    function view:Clear()
        view:SetEntries({})
    end

    function view:Text()
        local parts = {}
        for index, entry in ipairs(view.Entries) do
            parts[index] = lineText(entry)
        end
        return table.concat(parts, "\n")
    end

    return view
end

return LogView
