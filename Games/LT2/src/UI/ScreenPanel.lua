--[[
    UI/ScreenPanel.lua
    A small panel on the screen, outside the window: a title, a cross, and pages of buttons big enough for a finger. It can be dragged by any part of it and
    stays where it was put (UI/ItemsPanel.lua, UI/WoodPanel.lua).

        local panel = ScreenPanel.new(window, { Name = "ItemsPanel", Place = <setting>, Close = fn })
        panel.Frame, panel.Title, panel.Cross
        local page = panel.Page("Choose")
        local made = panel.Row(page, { { name, text, tapped = fn, kind = "primary" or fn, share = 1, big = false, align }, ... })
            made[name] = { button, label }; without tapped it is only a text
        panel.Show("Choose")        that page, and the panel as high as it needs
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local PAD, GAP, HEAD, HIGH = 8, 6, 24, 36 -- px
local WIDTH = 272
local INNER = WIDTH - PAD * 2

local ScreenPanel = {}

function ScreenPanel.new(window, options)
    local frame = Create("Frame", {
        Name = options.Name,
        Active = true, -- presses on it must not reach the game
        BackgroundColor3 = "@Section",
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0.22, 0),
        Size = UDim2.fromOffset(WIDTH, 100),
        Visible = false,
        ZIndex = 3,
        Parent = window.Hud,
    }, { Create.corner(10) })
    Style.edge(frame, 0.86)
    local place = Config.get(options.Place)
    if type(place.X) == "number" and type(place.Y) == "number" then
        frame.Position = UDim2.fromScale(place.X, place.Y)
    end
    local function dragged()
        local screen, at = window.Hud.AbsoluteSize, frame.Position
        if screen.X > 1 then
            Config.set(options.Place, { X = at.X.Scale + at.X.Offset / screen.X, Y = at.Y.Scale + at.Y.Offset / screen.Y })
        end
    end
    Drag.move(frame, frame, { Moved = dragged })
    local title = Create.text({
        Name = "Title",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 14,
        TextTruncate = Enum.TextTruncate.AtEnd,
        Position = UDim2.fromOffset(PAD + 2, PAD),
        Size = UDim2.new(1, -PAD * 2 - 34, 0, HEAD - 4),
        ZIndex = 4,
        Parent = frame,
    })

    local pages, shown = {}, nil
    local function page(name)
        pages[name] = { frame = Create("Frame", {
            Name = name,
            BackgroundTransparency = 1,
            Position = UDim2.fromOffset(PAD, PAD + HEAD),
            Size = UDim2.new(1, -PAD * 2, 1, -PAD * 2 - HEAD),
            Visible = false,
            ZIndex = 3,
            Parent = frame,
        }), rows = 0 }
        return pages[name]
    end
    -- One row of a page: { { name, text, tapped, kind, share }, ... }
    local function row(on, entries)
        local whole, x, made = 0, 0, {}
        for _, entry in ipairs(entries) do
            whole += entry.share or 1
        end
        local room = INNER - GAP * (#entries - 1)
        for _, entry in ipairs(entries) do
            local width = math.floor(room * (entry.share or 1) / whole)
            local position, size = UDim2.fromOffset(x, on.rows * (HIGH + GAP)), UDim2.fromOffset(width, HIGH)
            if entry.tapped then
                local button = Create("TextButton", { Name = entry.name, Text = "", AutoButtonColor = false, Position = position, Size = size, ZIndex = 4, Parent = on.frame }, { Create.corner(8) })
                local label = Create.text({
                    Name = "Label", Text = entry.text, Font = Theme.Fonts.Bold, TextSize = entry.big and 18 or 13, TextXAlignment = Enum.TextXAlignment.Center,
                    Size = UDim2.fromScale(1, 1), ZIndex = 5, Parent = button,
                })
                Style.button(button, label, entry.kind)
                Drag.move(button, frame, { Moved = dragged, Tapped = entry.tapped })
                made[entry.name] = { button = button, label = label }
            else
                made[entry.name] = { label = Create.text({
                    Name = entry.name, Text = entry.text, Font = Theme.Fonts.Bold, TextSize = 13, TextXAlignment = entry.align or Enum.TextXAlignment.Center,
                    Position = position, Size = size, ZIndex = 4, Parent = on.frame,
                }) }
            end
            x += width + GAP
        end
        on.rows += 1
        return made
    end
    local cross = Create("TextButton", {
        Name = "Close", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -2, 0, 2), Size = UDim2.fromOffset(34, HEAD + 6), ZIndex = 5, Parent = frame,
    })
    for _, angle in ipairs({ 45, -45 }) do
        Create("Frame", {
            Name = "Bar", BorderSizePixel = 0, BackgroundColor3 = "@SubText", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(12, 2), Rotation = angle, ZIndex = 6, Parent = cross,
        }, { Create.corner(1) })
    end
    Drag.move(cross, frame, { Moved = dragged, Tapped = options.Close })

    return {
        Frame = frame,
        Title = title,
        Cross = cross,
        Page = page,
        Row = row,
        Show = function(name)
            if shown ~= name then
                shown = name
                for other, entry in pairs(pages) do
                    entry.frame.Visible = other == name
                end
                frame.Size = UDim2.fromOffset(WIDTH, PAD * 2 + HEAD + pages[name].rows * (HIGH + GAP) - GAP)
            end
        end,
    }
end

return ScreenPanel
