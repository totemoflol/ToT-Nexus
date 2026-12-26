--[[
    UI/BuyView.lua
    What one sees of Auto Buy while it runs, with the window open or hidden:
      - a progress bar at the top of the screen: what is done right now, how many, the money spent
      - a thought bubble at the round button: where the real character is and what it does there
    The bubble takes the place of the Mini Status meanwhile. Both stay away while they would lie on the open window (phones); its title bar
    tells the count then (App.lua).

        local view = BuyView.build(window)
        view.Update(running, state)      every 0.1 s; state: AutoBuy.state { text, doing, done, total, spent }
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Animate = require("UI/Animate")
local Config = require("Configuration/ConfigManager")
local Create = require("UI/Create")
local Shop = require("Game/Shop")
local Style = require("UI/Style")
local Theme = require("UI/Theme")

local WIDTH, HEIGHT, PAD = 320, 46, 12 -- px
local TOP = 12
local STAY = 2.5 -- s that the result is shown
local BUBBLE, LEAST, MOST = 30, 60, 240
local DOTS = { { 7, 6 }, { 11, 15 } } -- size of the little circles, px above the button

local BuyView = {}

local function overlaps(a, b)
    local p, s, q, t = a.AbsolutePosition, a.AbsoluteSize, b.AbsolutePosition, b.AbsoluteSize
    return p.X < q.X + t.X and q.X < p.X + s.X and p.Y < q.Y + t.Y and q.Y < p.Y + s.Y
end

local function covers(window, frame)
    return window.Visible and window.Main ~= nil and overlaps(frame, window.Main)
end

local function set(label, text)
    if label.Text ~= text then
        label.Text = text
    end
end

function BuyView.build(window)
    local view = {}
    -- the bar
    local card = Create("Frame", {
        Name = "BuyProgress",
        BackgroundColor3 = "@Tooltip",
        BackgroundTransparency = 0.12,
        BorderSizePixel = 0,
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, TOP),
        Size = UDim2.fromOffset(WIDTH, HEIGHT),
        Visible = false,
        ZIndex = 6,
        Parent = window.Hud,
    }, { Create.corner(12) })
    Style.edge(card, 0.86)
    local function line(name, width, align, properties)
        properties.Name = name
        properties.Text = ""
        properties.TextTruncate = Enum.TextTruncate.AtEnd
        properties.TextXAlignment = align
        properties.AnchorPoint = Vector2.new(align == Enum.TextXAlignment.Right and 1 or 0, 0)
        properties.Position = UDim2.new(align == Enum.TextXAlignment.Right and 1 or 0, align == Enum.TextXAlignment.Right and -PAD or PAD, 0, 8)
        properties.Size = UDim2.fromOffset(width, 16)
        properties.ZIndex = 7
        properties.Parent = card
        return Create.text(properties)
    end
    local title = line("Now", WIDTH - PAD * 2 - 128, Enum.TextXAlignment.Left, { Font = Theme.Fonts.Bold, TextSize = 13 })
    local count = line("Count", 122, Enum.TextXAlignment.Right, { TextSize = 12, TextColor3 = "@SubText" })
    local track = Create("Frame", {
        Name = "Track",
        BackgroundColor3 = "@Control",
        BorderSizePixel = 0,
        Position = UDim2.new(0, PAD, 1, -14),
        Size = UDim2.new(1, -PAD * 2, 0, 6),
        ZIndex = 7,
        Parent = card,
    }, { Create.corner(3) })
    local fill = Create("Frame", {
        Name = "Fill",
        BackgroundColor3 = "@Accent",
        BorderSizePixel = 0,
        Size = UDim2.fromScale(0, 1),
        ZIndex = 8,
        Parent = track,
    }, { Create.corner(3) })

    -- the bubble
    local button = window.Toggle.Button
    local bubble = Create("Frame", {
        Name = "BuyThought",
        BackgroundColor3 = "@Tooltip",
        BackgroundTransparency = 0.08,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 5,
        Parent = button,
    }, { Create.corner(BUBBLE / 2) })
    Style.edge(bubble, 0.86)
    local thought = Create.text({
        Name = "Thought",
        Text = "",
        TextSize = 12,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextXAlignment = Enum.TextXAlignment.Center,
        Position = UDim2.fromOffset(13, 0),
        Size = UDim2.new(1, -26, 1, 0),
        ZIndex = 6,
        Parent = bubble,
    })
    local dots = {}
    for index, dot in ipairs(DOTS) do
        dots[index] = Create("Frame", {
            Name = "Dot",
            BackgroundColor3 = "@Tooltip",
            BackgroundTransparency = 0.08,
            BorderSizePixel = 0,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Size = UDim2.fromOffset(dot[1], dot[1]),
            Visible = false,
            ZIndex = 5,
            Parent = button,
        }, { Create.corner(dot[1] / 2) })
        Style.edge(dots[index], 0.86)
    end

    local function think(text)
        local shown = text ~= nil
        if shown then
            set(thought, text)
            local width = math.clamp(math.ceil(Create.textWidth(text, 12, Theme.Fonts.Regular) * 1.04) + 28, LEAST, MOST)
            local at, size = button.AbsolutePosition, button.AbsoluteSize
            local right = at.X + size.X / 2 > window.Hud.AbsoluteSize.X * 0.6 -- the button stands on the right: the bubble grows to the left
            local below = at.Y - window.Hud.AbsolutePosition.Y < BUBBLE + 34 -- no room over it
            local side, up = right and -1 or 1, below and 1 or -1
            for index, dot in ipairs(DOTS) do
                dots[index].Position = UDim2.new(0.5, side * (6 + index * 5), below and 1 or 0, up * dot[2])
            end
            bubble.AnchorPoint = Vector2.new(right and 1 or 0, below and 0 or 1)
            bubble.Position = UDim2.new(right and 1 or 0, 0, below and 1 or 0, up * 24)
            bubble.Size = UDim2.fromOffset(width, BUBBLE)
            shown = not covers(window, bubble)
        end
        bubble.Visible = shown
        for _, dot in ipairs(dots) do
            dot.Visible = shown
        end
    end

    local buying, ended = false, nil
    function view.Update(running, state)
        if running then
            if not buying then
                buying, ended = true, nil
                window.Pill:SetEnabled(false)
                fill.Size = UDim2.fromScale(0, 1)
                card.Position = UDim2.new(0.5, 0, 0, TOP - 14)
                Animate.tween(card, { Position = UDim2.new(0.5, 0, 0, TOP) }, 0.2)
            end
        elseif buying then
            buying, ended = false, os.clock()
            window.Pill:SetEnabled(Config.get("ui.ministatus"))
            think(nil)
        elseif not ended then
            return
        elseif os.clock() - ended > STAY then
            ended, card.Visible = nil, false
            return
        end
        card.Visible = not covers(window, card)
        set(title, state.text)
        set(count, (state.count or ("%d / %d"):format(state.done, state.total)) .. (state.spent and "   $" .. Shop.commas(state.spent) or ""))
        local share = state.share or state.total > 0 and math.clamp(state.done / state.total, 0, 1) or 0
        if view.Share ~= share then
            view.Share = share
            Animate.tween(fill, { Size = UDim2.fromScale(share, 1) }, 0.2)
        end
        if running then
            think(state.doing or state.text)
        end
    end
    return view
end

return BuyView
