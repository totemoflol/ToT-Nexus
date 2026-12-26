--[[
    UI/ItemsPanel.lua
    The small panel on the screen while things are selected (Items tab): the way of selecting, Deselect, Organise, Load Truck, Teleport; while something is placed its
    width and length, Turn, Done; while a truck is chosen Double Layer; while things are moved Stop. Every button is big enough for a finger, with a keyboard it names its key. It can be dragged
    by any part of it and stays where it was put.

        ItemsPanel.build(window)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local ArrangeView = require("UI/ArrangeView")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Organiser = require("Features/Organiser")
local Selection = require("Features/Selection")
local Style = require("UI/Style")
local TaskManager = require("Core/TaskManager")
local Theme = require("UI/Theme")

local UserInputService = game:GetService("UserInputService")

local ItemsPanel = {}

ItemsPanel.MODES = { "Single", "Group", "Smart", "Drag" }

local PAD, GAP, HEAD, HIGH = 8, 6, 24, 36 -- px
local WIDTH = 272
local INNER = WIDTH - PAD * 2

function ItemsPanel.build(window)
    local frame = Create("Frame", {
        Name = "ItemsPanel",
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
    local place = Config.get("items.panelplace")
    if type(place.X) == "number" and type(place.Y) == "number" then
        frame.Position = UDim2.fromScale(place.X, place.Y)
    end
    local function dragged()
        local screen, at = window.Hud.AbsoluteSize, frame.Position
        if screen.X > 1 then
            Config.set("items.panelplace", { X = at.X.Scale + at.X.Offset / screen.X, Y = at.Y.Scale + at.Y.Offset / screen.Y })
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

    local pages = {}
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
    local function say(ok, why)
        if not ok and why then
            window:Notify("Items", why, 4)
        end
    end

    local choosing = page("Choose")
    local entries = {}
    for _, mode in ipairs(ItemsPanel.MODES) do
        table.insert(entries, {
            name = mode,
            text = mode,
            kind = function()
                return Config.get("items.mode") == mode and "primary" or nil
            end,
            tapped = function()
                Config.set("items.mode", mode)
            end,
        })
    end
    local modes = row(choosing, entries)
    row(choosing, {
        { name = "Organise", text = "Organise", tapped = function()
            say(ArrangeView.grid())
        end },
        { name = "Load", text = "Load Truck", tapped = function()
            say(ArrangeView.truck())
        end },
    })
    row(choosing, { { name = "Teleport", text = "Teleport", kind = "primary", tapped = function()
        say(ArrangeView.teleport())
    end } })
    local deselect = row(choosing, { { name = "Deselect", text = "Deselect All", tapped = Selection.clear } })

    local grid = page("Grid")
    local wide = row(grid, {
        { name = "WideName", text = "Width", align = Enum.TextXAlignment.Left, share = 1.5 },
        { name = "WideLess", text = "-", big = true, tapped = function()
            ArrangeView.wider(-1)
        end },
        { name = "Wide", text = "1", share = 0.8 },
        { name = "WideMore", text = "+", big = true, tapped = function()
            ArrangeView.wider(1)
        end },
    })
    local long = row(grid, {
        { name = "LongName", text = "Length", align = Enum.TextXAlignment.Left, share = 1.5 },
        { name = "LongLess", text = "-", big = true, tapped = function()
            ArrangeView.longer(-1)
        end },
        { name = "Long", text = "1", share = 0.8 },
        { name = "LongMore", text = "+", big = true, tapped = function()
            ArrangeView.longer(1)
        end },
    })
    local last = row(grid, {
        { name = "Turn", text = "Turn", tapped = ArrangeView.turn },
        { name = "Done", text = "Done", kind = "primary", tapped = ArrangeView.place },
        { name = "Cancel", text = "Cancel", tapped = ArrangeView.cancel },
    })
    local heap = row(page("Teleport"), {
        { name = "Turn", text = "Turn", tapped = ArrangeView.turn },
        { name = "Done", text = "Done", kind = "primary", tapped = ArrangeView.place },
        { name = "Cancel", text = "Cancel", tapped = ArrangeView.cancel },
    })
    local truck = page("Truck")
    local layers = row(truck, { {
        name = "Double",
        text = "Double Layer",
        kind = function()
            return Config.get("items.double") and "primary" or nil
        end,
        tapped = function()
            Config.set("items.double", not Config.get("items.double"))
        end,
    } })
    row(truck, { { name = "Cancel", text = "Cancel", tapped = ArrangeView.cancel } })
    row(page("Moving"), { { name = "Stop", text = "Stop", kind = "primary", tapped = Organiser.stop } })

    -- leaves selecting altogether
    local close = Create("TextButton", {
        Name = "Close", Text = "", AutoButtonColor = false, BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -2, 0, 2), Size = UDim2.fromOffset(34, HEAD + 6), ZIndex = 5, Parent = frame,
    })
    for _, angle in ipairs({ 45, -45 }) do
        Create("Frame", {
            Name = "Bar", BorderSizePixel = 0, BackgroundColor3 = "@SubText", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(12, 2), Rotation = angle, ZIndex = 6, Parent = close,
        }, { Create.corner(1) })
    end
    Drag.move(close, frame, { Moved = dragged, Tapped = function()
        ArrangeView.cancel()
        Config.set("items.select", false)
    end })

    local function key(flag)
        local name = Config.get(flag)
        return UserInputService.KeyboardEnabled and name ~= "None" and " (" .. name .. ")" or ""
    end
    local function set(entry, text)
        if entry.label.Text ~= text then
            entry.label.Text = text
        end
    end
    local shown = nil
    local function refresh()
        local now = Organiser.running() and "Moving" or ArrangeView.mode == "grid" and "Grid" or ArrangeView.mode == "teleport" and "Teleport" or ArrangeView.mode == "truck" and "Truck" or "Choose"
        frame.Visible = (Config.get("items.select") or Organiser.running()) and not window.Visible
        if not frame.Visible then
            return
        end
        if shown ~= now then
            shown = now
            for name, entry in pairs(pages) do
                entry.frame.Visible = name == now
            end
            frame.Size = UDim2.fromOffset(WIDTH, PAD * 2 + HEAD + pages[now].rows * (HIGH + GAP) - GAP)
        end
        close.Visible = now == "Choose"
        if now == "Choose" then
            local count = Selection.count()
            title.Text = count == 0 and "Nothing selected" or count .. " selected"
            set(deselect.Deselect, "Deselect All" .. key("items.deselectkey"))
        elseif now == "Grid" then
            local info = ArrangeView.info
            title.Text = ("%d x %d%s, %d items"):format(info.wide, info.long, info.high > 1 and ", " .. info.high .. " high" or "", info.count)
            set(wide.WideName, "Width" .. key("items.widekey"))
            set(long.LongName, "Length" .. key("items.longkey"))
            set(wide.Wide, tostring(info.wide))
            set(long.Long, tostring(info.long))
            set(last.Turn, "Turn" .. key("items.turnkey"))
            set(last.Done, "Done" .. key("items.donekey"))
        elseif now == "Teleport" then
            title.Text = ArrangeView.info.count .. (ArrangeView.info.free and " items: press where to" or " items: no room there")
            set(heap.Turn, "Turn" .. key("items.turnkey"))
            set(heap.Done, "Done" .. key("items.donekey"))
        elseif now == "Truck" then
            title.Text = "Press the truck to fill"
            set(layers.Double, Config.get("items.double") and "Double Layer: On" or "Double Layer: Off")
        else
            title.Text = ("%s  %d / %d"):format(Organiser.state.text, Organiser.state.done, Organiser.state.total)
        end
    end
    local links = { Config.watch("items.mode", function()
        for _, entry in pairs(modes) do
            Theme.restyle(entry.button)
        end
        Selection.showSheet()
    end), Config.watch("items.double", function()
        Theme.restyle(layers.Double.button)
        refresh()
    end), Config.watch("items.select", refresh) }
    window.Maid:Give(function()
        for _, link in ipairs(links) do
            link.Disconnect()
        end
    end)
    Selection.onChanged(refresh)
    ArrangeView.onChanged(refresh)
    TaskManager:Loop("items.panel", 0.15, refresh)
    return frame
end

return ItemsPanel
