--[[
    UI/Checklist.lua
    A read-only list of tasks in a panel over the window: done ones green with a tick, the current
    one white, the rest grey. It opens at the current one; what is done is above it.

        local list = Checklist.open(window, "Progress", function() ... closed ... end)
        list:Set({
            { Text = "Backpack", Note = "2h ago", State = "done" },
            { Text = "Glider", Note = "5M honey", State = "now" },
            { Text = "Bubble Mask", State = "next" },
            { Text = "At the same time", State = "head" },      -- a small title
        }, "6 done, 47 to go", "Saving for Glider (1.2M / 5M honey)")

    Set only touches what changed, so it can be called every few seconds.
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Create = require("UI/Create")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local Checklist = {}

local ROW = 22
local TICK = 20 -- px in front of the text
local NOTE = 0.42 -- share of the row for the note
local ABOVE = 3 -- rows left above the current one when it opens
local COLORS = { done = "Good", now = "Text", next = "Disabled", head = "Hint" }

local function makeRow(parent, index)
    local frame = Create("Frame", {
        Name = "Task",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(0, (index - 1) * ROW),
        Size = UDim2.new(1, -8, 0, ROW),
        Parent = parent,
    })
    local function text(name, properties)
        properties.Name = name
        properties.Text = ""
        properties.TextSize = 13
        properties.TextTruncate = Enum.TextTruncate.AtEnd
        properties.Parent = frame
        return Create.text(properties)
    end
    return {
        Frame = frame,
        Tick = text("Tick", { Size = UDim2.new(0, TICK - 4, 1, 0) }),
        Label = text("Label", {}),
        Note = text("Note", {
            TextXAlignment = Enum.TextXAlignment.Right,
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
        }),
    }
end

local function setText(label, text)
    if label.Text ~= text then
        label.Text = text
    end
end

function Checklist.open(window, title, onClose)
    local list = { Rows = {} }
    local counter, status, scroll
    window:OpenOverlay(function(overlay)
        local panel = Create("Frame", {
            Name = "Checklist",
            Active = true, -- a press on it must not close it
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.new(0, 420, 0.88, 0),
            BackgroundColor3 = "@Section",
            BorderSizePixel = 0,
            Parent = overlay,
        }, { Create.corner("CardCorner") })
        Style.edge(panel, 0.88)
        Create.text({
            Name = "Title",
            Text = title,
            Font = Theme.Fonts.Bold,
            TextSize = 15,
            Position = UDim2.fromOffset(14, 10),
            Size = UDim2.new(0.5, -14, 0, 20),
            Parent = panel,
        })
        counter = Create.text({
            Name = "Counter",
            Text = "",
            TextSize = 12,
            TextColor3 = "@Hint",
            TextXAlignment = Enum.TextXAlignment.Right,
            Position = UDim2.new(0.5, 0, 0, 10),
            Size = UDim2.new(0.5, -14, 0, 20),
            Parent = panel,
        })
        status = Create.text({
            Name = "Status",
            Text = "",
            TextSize = 12,
            TextColor3 = "@Hint",
            TextWrapped = true,
            TextTruncate = Enum.TextTruncate.AtEnd,
            TextYAlignment = Enum.TextYAlignment.Top,
            Position = UDim2.fromOffset(14, 32),
            Size = UDim2.new(1, -28, 0, 30),
            Parent = panel,
        })
        scroll = Create("ScrollingFrame", {
            Name = "List",
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            CanvasSize = UDim2.new(),
            ScrollingDirection = Enum.ScrollingDirection.Y,
            ScrollBarThickness = 3,
            ScrollBarImageColor3 = "@Text",
            ScrollBarImageTransparency = 0.7,
            Position = UDim2.fromOffset(14, 68),
            Size = UDim2.new(1, -22, 1, -68 - 46),
            Parent = panel,
        })
        local close = Create("TextButton", {
            Name = "Close",
            Text = "",
            AutoButtonColor = false,
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.new(0, 14, 1, -12),
            Size = UDim2.new(1, -28, 0, 26),
            Parent = panel,
        }, { Create.corner("Corner") })
        Style.button(close, Create.text({
            Name = "Label",
            Text = "Close",
            TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.fromScale(1, 1),
            ZIndex = 2,
            Parent = close,
        }))
        close.MouseButton1Click:Connect(function()
            window:CloseOverlay()
        end)
        return panel
    end, onClose)

    local opened = false
    function list:Set(rows, countText, statusText)
        if not scroll.Parent then
            return
        end
        setText(counter, countText)
        setText(status, statusText)
        for index = #rows + 1, #self.Rows do
            self.Rows[index].Frame:Destroy()
            self.Rows[index] = nil
        end
        local current = nil
        for index, data in ipairs(rows) do
            local row = self.Rows[index]
            if not row then
                row = makeRow(scroll, index)
                self.Rows[index] = row
            end
            setText(row.Label, data.Text)
            setText(row.Note, data.Note or "")
            if row.State ~= data.State then
                row.State = data.State
                local color, now = COLORS[data.State], data.State == "now"
                row.Tick.Text = data.State == "done" and Theme.CheckMark or ""
                row.Label.Font = now and Theme.Fonts.Bold or Theme.Fonts.Regular
                row.Label.TextSize = data.State == "head" and 11 or 13
                Theme.bind(row.Tick, "TextColor3", color)
                Theme.bind(row.Label, "TextColor3", color)
                Theme.bind(row.Note, "TextColor3", now and "Text" or "Disabled")
            end
            local left, share = data.State == "head" and 0 or TICK, (data.Note or "") ~= "" and NOTE or 0
            if row.Left ~= left or row.Share ~= share then
                row.Left, row.Share = left, share
                row.Label.Position = UDim2.fromOffset(left, 0)
                row.Label.Size = UDim2.new(1 - share, -left - 4, 1, 0)
                row.Note.Size = UDim2.fromScale(share, 1)
            end
            current = data.State == "now" and index or current
        end
        scroll.CanvasSize = UDim2.fromOffset(0, #rows * ROW)
        if not opened then
            opened = true
            local top = math.max(0, ((current or #rows + 1) - 1 - ABOVE) * ROW)
            scroll.CanvasPosition = Vector2.new(0, top)
            task.defer(function() -- the canvas has its size only after the next layout
                scroll.CanvasPosition = Vector2.new(0, top)
            end)
        end
    end
    return list
end

return Checklist
