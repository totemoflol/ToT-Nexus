--[[
    UI/FlyPanel.lua
    The small fly panel for phones (Player > Fly GUI): speed down, the speed, speed up, and a Fly button. It lies on the game with the
    window open or hidden, can be dragged by any part of it and stays where it was put.

        local panel = FlyPanel.build(window)
        panel.SetShown(true)
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Drag = require("UI/Drag")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local FlyPanel = {}

FlyPanel.MIN, FlyPanel.MAX, FlyPanel.STEP = 10, 300, 10 -- studs a second, also the slider's
local PAD, GAP, BUTTON = 8, 6, 44 -- px; big enough for a thumb
local WIDTH = PAD * 2 + BUTTON * 2 + GAP * 2 + 56

function FlyPanel.build(window)
    local frame = Create("Frame", {
        Name = "FlyPanel",
        Active = true, -- presses on it must not reach the game
        BackgroundColor3 = "@Section",
        BackgroundTransparency = 0.1,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -16, 0.4, 0),
        Size = UDim2.fromOffset(WIDTH, PAD * 2 + BUTTON * 2 + GAP),
        Visible = false,
        ZIndex = 3,
        Parent = window.Hud,
    }, { Create.corner(10) })
    Style.edge(frame, 0.86)
    local place = Config.get("fly.guiplace")
    if type(place.X) == "number" and type(place.Y) == "number" then
        frame.Position = UDim2.fromScale(place.X, place.Y)
    end
    local function dragged()
        local screen = window.Hud.AbsoluteSize
        local at = frame.Position
        if screen.X > 1 then
            Config.set("fly.guiplace", { X = at.X.Scale + at.X.Offset / screen.X, Y = at.Y.Scale + at.Y.Offset / screen.Y })
        end
    end
    Drag.move(frame, frame, { Moved = dragged })

    local function button(name, text, position, size, kind, tapped)
        local made = Create("TextButton", {
            Name = name,
            Text = "",
            AutoButtonColor = false,
            Position = position,
            Size = size,
            ZIndex = 4,
            Parent = frame,
        }, { Create.corner(8) })
        local label = Create.text({
            Name = "Label",
            Text = text,
            Font = Theme.Fonts.Bold,
            TextSize = 16,
            TextXAlignment = Enum.TextXAlignment.Center,
            Size = UDim2.fromScale(1, 1),
            ZIndex = 5,
            Parent = made,
        })
        Style.button(made, label, kind)
        Drag.move(made, frame, { Moved = dragged, Tapped = tapped })
        return made, label
    end
    local function change(by)
        Config.set("fly.speed", math.clamp(Config.get("fly.speed") + by, FlyPanel.MIN, FlyPanel.MAX))
    end
    local square = UDim2.fromOffset(BUTTON, BUTTON)
    button("Slower", "-", UDim2.fromOffset(PAD, PAD), square, nil, function()
        change(-FlyPanel.STEP)
    end)
    button("Faster", "+", UDim2.new(1, -PAD - BUTTON, 0, PAD), square, nil, function()
        change(FlyPanel.STEP)
    end)
    local speed = Create.text({
        Name = "Speed",
        Text = "",
        Font = Theme.Fonts.Bold,
        TextSize = 18,
        TextXAlignment = Enum.TextXAlignment.Center,
        Position = UDim2.fromOffset(PAD + BUTTON + GAP, PAD),
        Size = UDim2.new(1, -(PAD + BUTTON + GAP) * 2, 0, BUTTON),
        ZIndex = 4,
        Parent = frame,
    })
    local fly, word = button("Fly", "", UDim2.fromOffset(PAD, PAD + BUTTON + GAP), UDim2.new(1, -PAD * 2, 0, BUTTON), function()
        return Config.get("fly.enabled") and "primary" or nil
    end, function()
        Config.set("fly.enabled", not Config.get("fly.enabled"))
    end)

    local links = {
        Config.watch("fly.speed", function(value)
            speed.Text = tostring(value)
        end),
        Config.watch("fly.enabled", function(on)
            word.Text = on and "Stop Flying" or "Fly"
            Theme.restyle(fly)
        end),
    }
    window.Maid:Give(function()
        for _, link in ipairs(links) do
            link.Disconnect()
        end
    end)

    local panel = { Frame = frame }
    function panel.SetShown(on)
        frame.Visible = on
    end
    return panel
end

return FlyPanel
